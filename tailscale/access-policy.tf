resource "tailscale_acl" "this" {
  acl = jsonencode({
    tagOwners = merge({
      # Terraformで使用するOAuthクライアントにはtag:serverが設定されているため、
      # そのクライアントからServiceホスト用タグを付与できるようにします。
      # クライアントの作り方はREADMEを参照してください。
      "tag:server"  = ["autogroup:admin", "tag:server"],
      "tag:comfyui" = ["autogroup:admin", "tag:server"],
      },
      { for tag in local.ollama_tags : tag => ["autogroup:admin", "tag:server"] }
    ),
    # 以下の4つのgrantで、tailnet内の端末同士は方向を問わず全ポートで到達できます。
    # 例外は`tag:server`と`tag:comfyui`から自分自身のタグへの到達で、
    # これだけはdstに含めていません。
    # これを意図的に絞っていません。
    #
    # 各ホストはNixOS側のファイアウォールで待ち受けポートを既に絞っていて、
    # tailscale経由で受けているのはsshと認証付きのサービスだけです。
    # ACLでさらにポートを絞っても二重になるだけで、
    # 他のホストとの連携が崩れた時にどのホストからでもsshで入って直す運用を妨げます。
    # sshはGPG由来の鍵で認証しているため、到達できること自体は問題にしていません。
    #
    # 代わりに下のtestsで、Serviceと内部アドレスが必要なポート以外を閉じていることと、
    # ユーザ端末とServiceホストの間でsshが双方向に通ることを固定して、
    # 意図しない変更をplanの時点で検出します。
    grants = [
      # タグを付与すると端末はautogroup:memberから外れるため、
      # タグ付与前のautogroup:memberと同じIPアクセスを維持します。
      {
        src = ["autogroup:member"],
        dst = concat([
          "autogroup:member",
          "autogroup:internet",
          "tag:server",
          "tag:comfyui",
        ], local.ollama_tags),
        ip = ["*"],
      },
      {
        src = ["tag:server"],
        dst = concat([
          "autogroup:member",
          "tag:comfyui",
        ], local.ollama_tags),
        ip = ["*"],
      },
      {
        src = ["tag:comfyui"],
        dst = concat(
          ["autogroup:member", "autogroup:internet", "tag:server"],
          local.ollama_tags
        ),
        ip = ["*"],
      },
      # Ollamaタグを付与した端末にもタグ付与前と同等のIPアクセスを維持します。
      {
        src = local.ollama_tags,
        dst = concat([
          "autogroup:member",
          "autogroup:internet",
          "tag:server",
          "tag:comfyui",
        ], local.ollama_tags),
        ip = ["*"],
      },
      # tailnetのユーザー所有端末とServiceホスト自身から、
      # ComfyUIのendpointだけへアクセスを許可します。
      # 許可するポートはServiceが公開するポートに揃えます。
      # HTTPの80番はHTTPSへリダイレクトを返すだけです。
      {
        src = local.tailnet_all_sources,
        dst = [tailscale_service.comfyui.name],
        ip  = local.service_ports,
      },
      # tailnet内の端末からOpen WebUIのendpointへアクセスを許可します。
      {
        src = local.tailnet_all_sources,
        dst = [tailscale_service.open_webui.name],
        ip  = local.service_ports,
      },
      # tailnet内の端末から各ホストのOllama endpointへアクセスを許可します。
      {
        src = local.tailnet_all_sources,
        dst = local.ollama_services,
        ip  = local.service_ports,
      },
      # tailnet内の端末からniks3のバイナリキャッシュの各インスタンスへアクセスを許可します。
      # 各ホストのnix-daemonがniks3-privateをsubstituterとして読み、
      # niks3-auto-uploadが書き込みに使うため、全ての種類のホストから到達できる必要があります。
      # 静的なAPIトークンでのpushもここを通ります。
      {
        src = local.tailnet_all_sources,
        dst = local.niks3_services,
        ip  = local.service_ports,
      },
      # tailnet内の端末からstalwart-mcpのendpointへアクセスを許可します。
      # メールを読めるServiceですが、
      # tailnetの端末はどれも自分の物で元からThunderbirdでメールを読めるので、
      # 接続元を絞ってもリスクは減りません。
      {
        src = local.tailnet_all_sources,
        dst = [tailscale_service.stalwart_mcp.name],
        ip  = local.service_ports,
      },
      # seminarをexit nodeにしている端末から、
      # seminar上のCaddyがgarageを受けている内部アドレスへの接続を許可します。
      #
      # exit nodeを使う端末のDNSクエリはseminarのtailscaledが代理で解決し、
      # その答えにはseminarの`/etc/hosts`の内容が混ざります。
      # seminarは`garage.ncaq.net`をホスト内で完結させるため、
      # `/etc/hosts`でコンテナのvethのホスト側アドレスへ向けているので、
      # exit node経由の端末にもその内部アドレスが返ります。
      # `autogroup:internet`にはプライベートアドレスが含まれないため、
      # 別途許可しないとseminarのパケットフィルタで捨てられてgarageに繋がりません。
      #
      # 許可だけでは足りず、seminarがこのアドレスをサブネットルートとして広告する必要があります。
      # 広告はdotfilesの`nixos/host/seminar/tailscale-exit-node.nix`で、承認は`subnet-route.tf`です。
      # アドレスは承認と同じ`local.seminar_caddy_internal_routes`から取ります。
      {
        src = local.tailnet_all_sources,
        dst = values(local.seminar_caddy_internal_routes),
        ip  = ["tcp:443"],
      },
    ],
    # Tailscale側で評価されるテストです。
    # プロバイダはplanの時にポリシーを検証APIへ送り、そこでテストも評価されるので、
    # grantのリグレッションは`terraform plan`の時点でエラーとして検出できます。
    #
    # srcにはautogroupを書けないので、
    # autogroup:memberの代表としてユーザのメールアドレスを使い、
    # タグ付きのServiceホストはタグをそのまま使います。
    # 宛先にCIDRは書けないため、`cidrhost`でアドレスだけを取り出します。
    # 宛先は`host:port`の形で、IPv6アドレスは`[1:2:3::4]:80`のように角括弧で囲みます。
    # https://tailscale.com/kb/1337/policy-syntax
    tests = concat(
      # Serviceは80と443だけ開いているべきで、それ以外のポートは閉じているべきです。
      # 閉じていることの代表として、sshの22番と各Serviceのバックエンドのポートを確認します。
      # Serviceホスト自身の22番は下のsshのテストで別に見るため、
      # ここで確認するのはServiceのTailVIP宛てです。
      [
        for src in local.tailnet_test_sources : {
          src    = src
          proto  = "tcp"
          accept = flatten([for svc in local.all_services : ["${svc}:80", "${svc}:443"]])
          deny = flatten([
            for svc in local.all_services : concat(
              ["${svc}:22"],
              [for port in values(local.service_backend_ports) : "${svc}:${port}"],
            )
          ])
        }
      ],
      # seminarのCaddyの内部アドレスは443だけ開いているべきで、
      # それ以外のポートは閉じているべきです。
      # srcの集合やipを後から変えた時に、
      # 意図しない開放や閉塞を検出するために両方を固定します。
      [
        for src in local.tailnet_test_sources : {
          src    = src
          proto  = "tcp"
          accept = [for route in values(local.seminar_caddy_internal_routes) : "[${cidrhost(route, 0)}]:443"]
          deny = flatten([
            for route in values(local.seminar_caddy_internal_routes) : [
              "[${cidrhost(route, 0)}]:22",
              "[${cidrhost(route, 0)}]:80",
            ]
          ])
        }
      ],
      # sshはユーザ端末からもServiceホストからも、
      # 全てのServiceホストとユーザ端末へ到達できるべきです。
      # 他のホストとの連携が崩れた時にどこからでも入って直せる経路を固定します。
      # `local.tags_without_self_grant`のタグは自分自身への到達をgrantで許可していないため、
      # そのタグがsrcの時だけ自分自身を宛先から外します。
      [
        for src in local.tailnet_test_sources : {
          src   = src
          proto = "tcp"
          accept = concat(
            ["${local.email}:22"],
            [
              for tag in local.service_host_tags : "${tag}:22"
              if !(tag == src && contains(local.tags_without_self_grant, tag))
            ],
          )
        }
      ],
    ),
    # 指定されたタグ付きのデバイスもexit nodeとしては自動承認します。
    autoApprovers = {
      exitNode = ["tag:server"],
      # 対応するホストタグを持つ端末からのService広告を自動承認します。
      services = merge(
        {
          (tailscale_service.comfyui.name)    = ["tag:comfyui"],
          (tailscale_service.open_webui.name) = ["tag:ollama-${local.open_webui_host}"],
          # stalwart-mcpを公開するseminarはtag:serverを持ちます。
          (tailscale_service.stalwart_mcp.name) = ["tag:server"],
        },
        { for host, service in tailscale_service.ollama : service.name => ["tag:ollama-${host}"] },
        # niks3を公開するseminarもtag:serverを持ちます。
        { for service in local.niks3_services : service => ["tag:server"] },
      )
    },
    # MagicDNSが他の端末の名前にもIPv6のアドレス(AAAA)を返すようにします。
    # MagicDNSは既定では、相手の端末がIPv4も持っているとAAAAを省くので、
    # 端末の名前で繋ぐsshやCIFSのマウントがtailnetのIPv4でしか繋がりません。
    # https://github.com/tailscale/tailscale/issues/1152
    #
    # この属性はKBには載っておらず、
    # Tailscaleのソースの`tailcfg/nodecap/nodecap.go`の`MagicDNSPeerAAAA`が定義しています。
    # 名前を引く側の端末の属性として読まれるので、全ての端末へ付けます。
    nodeAttrs = [
      {
        target = ["*"],
        attr   = ["magicdns-aaaa"],
      },
    ],
  })
}
