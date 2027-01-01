resource "tailscale_acl" "this" {
  acl = jsonencode({
    # Terraformで使用するOAuthクライアントにはtag:serverが設定されているため、
    # そのクライアントからServiceホスト用タグを付与できるようにします。
    # クライアントの作り方はREADMEを参照してください。
    tagOwners = { for tag in local.service_host_tags : tag => ["autogroup:admin", "tag:server"] },
    # 最初のgrantで、tailnet内の端末同士は方向を問わず全ポートで到達できます。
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
      # Serviceホストのタグも含めたtailnet内の全ての端末から、
      # 全ての端末とインターネットへのIPアクセスを許可します。
      {
        src = local.tailnet_all_sources,
        dst = concat(local.tailnet_all_sources, ["autogroup:internet"]),
        ip  = ["*"],
      },
      # tailnet内の全ての端末からHTTPの全てのServiceへのアクセスを許可します。
      # 許可するポートはServiceが公開するポートに揃えます。
      # HTTPの80番はHTTPSへリダイレクトを返すだけです。
      #
      # 接続元はどのServiceでも絞りません。
      # tailnetの端末はどれも自分の物だからです。
      # museやynspiseのようなAIエージェントが使う端末も、見落としではなく意図して自分の端末に含めています。
      # エージェントの端末からOllamaやComfyUIに届くのも意図通りです。
      #
      # niks3は各ホストのnix-daemonがniks3-privateをsubstituterとして読み、
      # niks3-auto-uploadが書き込みに使うため、全ての種類のホストから到達できる必要があります。
      # 静的なAPIトークンでのpushもここを通ります。
      # stalwart-mcpはメールを読めるServiceですが、
      # 自分が直接操作する端末では元からThunderbirdでメールを読めますし、
      # エージェントの端末も含めて接続にはstalwart-mcpが発行するJWTが要るので、
      # 接続元を絞ってもリスクは減りません。
      {
        src = local.tailnet_all_sources,
        dst = local.http_services,
        ip  = local.service_ports,
      },
      # faster-whisperへも、同じ理由で接続元を絞らずに許可します。
      # Wyomingプロトコルには認証がありませんが、
      # 送った音声を文字にして返すだけで、他の端末が送ったものは読めません。
      {
        src = local.tailnet_all_sources,
        dst = [tailscale_service.faster_whisper.name],
        ip  = tailscale_service.faster_whisper.ports,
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
      # HTTPのServiceは80と443だけ開いているべきで、それ以外のポートは閉じているべきです。
      # 閉じていることの代表として、sshの22番と各Serviceのバックエンドのポートを確認します。
      # Serviceホスト自身の22番は下のsshのテストで別に見るため、
      # ここで確認するのはServiceのTailVIP宛てです。
      [
        for src in local.tailnet_test_sources : {
          src    = src
          proto  = "tcp"
          accept = flatten([for svc in local.http_services : ["${svc}:80", "${svc}:443"]])
          deny = flatten([
            for svc in local.http_services : concat(
              ["${svc}:22"],
              [for port in distinct(values(local.service_backend_ports)) : "${svc}:${port}"],
            )
          ])
        }
      ],
      # faster-whisperはWyomingのポートだけ開いているべきです。
      [
        for src in local.tailnet_test_sources : {
          src    = src
          proto  = "tcp"
          accept = ["${tailscale_service.faster_whisper.name}:${local.faster_whisper_port}"]
          deny   = [for port in [22, 80, 443] : "${tailscale_service.faster_whisper.name}:${port}"]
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
      [
        for src in local.tailnet_test_sources : {
          src    = src
          proto  = "tcp"
          accept = [for dst in local.tailnet_test_sources : "${dst}:22"]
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
          # Ollamaを振り分けるCaddyが動くのもseminarです。
          (tailscale_service.ollama_failover.name) = ["tag:server"],
          # stalwart-mcpを公開するseminarはtag:serverを持ちます。
          (tailscale_service.stalwart_mcp.name) = ["tag:server"],
          # Irodori-TTSとfaster-whisperを公開するのもseminarです。
          (tailscale_service.irodori.name)        = ["tag:server"],
          (tailscale_service.faster_whisper.name) = ["tag:server"],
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
