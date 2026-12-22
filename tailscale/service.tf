locals {
  # ServiceがHTTPSに加えてHTTPも受け付けるようにします。
  # 80番はdotfilesの`lib/tailscale-serve.nix`のCaddyへ繋がり、
  # HTTPSへリダイレクトを返すだけで中身は何も出しません。
  # 閉じたままだと`http://`で飛んできた時にTCP接続ごと拒否されて、
  # URL補完から辿り着けません。
  service_ports = ["tcp:80", "tcp:443"]
  # Serviceの裏でCaddyやコンテナが待ち受けているバックエンドのポートです。
  # Serviceはこれらを公開せず、80と443だけを受けるべきです。
  # `service_ports`やgrantの`ip`にバックエンドのポートをうっかり足した時に、
  # testsのdenyで検出するために列挙しています。
  # 値はdotfilesの各ホストの`tailscale-serve.nix`と`niks3.nix`と`stalwart-mcp.nix`に揃えます。
  service_backend_ports = {
    "open-webui"   = 8080
    comfyui        = 8188
    niks3          = 5751
    ollama         = 11434
    "stalwart-mcp" = 3000
  }
  ollama_hosts = toset([
    "bullet",
    "seminar",
  ])
  ollama_tags     = [for host in local.ollama_hosts : "tag:ollama-${host}"]
  ollama_services = [for service in tailscale_service.ollama : service.name]
  # Serviceホストに付与するタグの集合です。
  # タグを付けると端末はautogroup:memberから外れるため、
  # grantのsrcやdstとtestsで、ユーザ端末とは別に列挙する必要があります。
  service_host_tags = concat([
    "tag:server",
    "tag:comfyui",
  ], local.ollama_tags)
  # Serviceホストのタグのうち、grantで自分自身のタグへの到達を許可していないものです。
  # `tag:server`と`tag:comfyui`のgrantはdstに自分のタグを含めていません。
  # Ollamaのタグはsrcとdstの両方に`local.ollama_tags`を使うため、自分自身へも到達できます。
  # testsで自分自身への到達を期待から外す時にこの集合を使います。
  tags_without_self_grant = ["tag:server", "tag:comfyui"]
  # tailnet内の全ての端末を表すsrcの集合です。
  # ユーザ所有の端末に加えて、Serviceホストの各タグを含めます。
  # Serviceや内部アドレスへのgrantは全てこの集合から許可するので、
  # タグを増やした時にgrantごとに書き漏らさないよう1箇所にまとめます。
  tailnet_all_sources = concat(["autogroup:member"], local.service_host_tags)
  # testsのsrcに使う集合です。
  # testsのsrcにはautogroupを書けないため、
  # autogroup:memberの代表としてユーザのメールアドレスを使います。
  tailnet_test_sources = concat([local.email], local.service_host_tags)
  # tailnetに定義している全てのServiceです。
  # testsでServiceが80と443以外を閉じていることを一括で確認するために使います。
  # Terraformは「全てのService」を列挙していることを保証しないので、
  # `tailscale_service`を追加した時はここにも足してください。
  # 漏れるとそのServiceだけtestsの対象から外れ、黙って網羅性が落ちます。
  all_services = concat(
    [
      tailscale_service.comfyui.name,
      tailscale_service.open_webui.name,
      tailscale_service.stalwart_mcp.name,
    ],
    local.ollama_services,
    local.niks3_services,
  )
  # Nixバイナリキャッシュniks3のインスタンスです。
  # dotfilesの`nixos/host/seminar/niks3.nix`の`local.niks3.instances`に揃えます。
  niks3_instances = toset([
    "niks3-private",
    "niks3-public",
  ])
  niks3_services = [for service in tailscale_service.niks3 : service.name]
  # Open WebUIはチャット履歴を1箇所へまとめるため常時起動のseminarだけで動かします。
  open_webui_host = "seminar"
}

# ComfyUIへ安定したMagicDNS名とTailVIPを割り当てます。
resource "tailscale_service" "comfyui" {
  name  = "svc:comfyui"
  ports = local.service_ports
}

# 各ホストのOllamaへ安定したMagicDNS名とTailVIPを割り当てます。
resource "tailscale_service" "ollama" {
  for_each = local.ollama_hosts

  name  = "svc:ollama-${each.key}"
  ports = local.service_ports
}

# Open WebUIへ安定したMagicDNS名とTailVIPを割り当てます。
# 推論はOpen WebUI側でbulletのOllamaへ優先的に振り分けるため、
# UIを公開するホストが変わってもここは1つで足ります。
resource "tailscale_service" "open_webui" {
  name  = "svc:open-webui"
  ports = local.service_ports
}

# Nixバイナリキャッシュniks3の各インスタンスへ、tailnetの端末向けの安定したMagicDNS名とTailVIPを割り当てます。
# GitHub Actions向けに、
# Cloudflare Tunnel経由の`<インスタンス名>.ncaq.net`でインターネットにも公開しています(`cloudflare/seminar_niks3.tf`)。
# tailnetの端末は全権限を持つ静的なAPIトークンを使い、
# このトークンはインターネット側ではWAFで拒否しているので、ここからしか使えません。
# 公開するのは常時起動のseminarだけなのでService名にホスト名は入れません。
resource "tailscale_service" "niks3" {
  for_each = local.niks3_instances

  name  = "svc:${each.key}"
  ports = local.service_ports
}

# 1つだったniks3-privateのリソースを、インスタンスごとのリソースへ移します。
# applyしてstateに反映したら消します。
moved {
  from = tailscale_service.niks3_private
  to   = tailscale_service.niks3["niks3-private"]
}

# ThundermailのメールをAIエージェントから読むstalwart-mcpへ、安定したMagicDNS名とTailVIPを割り当てます。
# 公開するのは常時起動のseminarだけなのでService名にホスト名は入れません。
# 接続にはstalwart-mcp自身が発行するJWTが要ります。
# Claude.aiのコネクタのためにCloudflare Tunnel経由の`stalwart-mcp.ncaq.net`でインターネットにも公開しています(`cloudflare/seminar_stalwart_mcp.tf`)。
resource "tailscale_service" "stalwart_mcp" {
  name  = "svc:stalwart-mcp"
  ports = local.service_ports
}
