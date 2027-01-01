locals {
  # ServiceがHTTPSに加えてHTTPも受け付けるようにします。
  # 80番はdotfilesの`nixos/core/tailscale-serve.nix`のCaddyへ繋がり、
  # HTTPSへリダイレクトを返すだけで中身は何も出しません。
  # 閉じたままだと`http://`で飛んできた時にTCP接続ごと拒否されて、
  # URL補完から辿り着けません。
  service_ports = ["tcp:80", "tcp:443"]
  # Serviceの裏でCaddyやコンテナが待ち受けているバックエンドのポートです。
  # Serviceはこれらを公開せず、80と443だけを受けるべきです。
  # `service_ports`やgrantの`ip`にバックエンドのポートをうっかり足した時に、
  # testsのdenyで検出するために列挙しています。
  # 値はdotfilesの各ホストの`tailscale-serve.nix`と`irodori.nix`と`niks3.nix`と`ollama-failover.nix`と`stalwart-mcp.nix`に揃えます。
  service_backend_ports = {
    "open-webui" = 8080
    irodori      = 8080
    comfyui      = 8188
    niks3        = 5751
    ollama       = 11434
    # bulletとseminarのOllamaへ振り分けるCaddyです。
    "ollama-failover" = 11435
    "stalwart-mcp"    = 3000
  }
  # Wyomingプロトコルの音声認識を受けるポートです。
  # HTTPではないので`service_ports`を使わず、Serviceがこのポートをそのまま受けます。
  # 値はdotfilesの`nixos/host/seminar/faster-whisper.nix`の`local.fasterWhisper.port`に揃えます。
  faster_whisper_port = 10300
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
  # tailnet内の全ての端末を表す集合です。
  # ユーザ所有の端末に加えて、Serviceホストの各タグを含めます。
  # grantは全てこの集合から許可し、端末同士のIPアクセスのdstにも使うので、
  # タグを増やした時にgrantごとに書き漏らさないよう1箇所にまとめます。
  tailnet_all_sources = concat(["autogroup:member"], local.service_host_tags)
  # testsのsrcと、sshのtestsの宛先に使う集合です。
  # testsのsrcにはautogroupを書けないため、
  # autogroup:memberの代表としてユーザのメールアドレスを使います。
  tailnet_test_sources = concat([local.email], local.service_host_tags)
  # `service_ports`で公開している全てのServiceです。
  # Serviceへのgrantと、Serviceが80と443以外を閉じていることを確かめるtestsに使います。
  # Terraformは全てを列挙していることを保証しないので、
  # `service_ports`を使う`tailscale_service`を追加した時はここにも足してください。
  # 漏れるとそのServiceへのgrantが無くなり、繋がらないことで気付けます。
  # HTTPではないfaster-whisperは公開するポートが違うので含めず、grantとtestsを別に書いています。
  http_services = concat(
    [
      tailscale_service.comfyui.name,
      tailscale_service.irodori.name,
      tailscale_service.ollama_failover.name,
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

# bulletを優先して、繋がらなければseminarへ回すOllamaへ、安定したMagicDNS名とTailVIPを割り当てます。
# 広告するのはseminarだけで、振り分けは裏のCaddyが行います。
# bulletとseminarの両方から同じServiceを広告する形にしない理由は、
# dotfilesの`nixos/host/seminar/ollama-failover.nix`に書いています。
resource "tailscale_service" "ollama_failover" {
  name  = "svc:ollama"
  ports = local.service_ports
}

# Open WebUIへ安定したMagicDNS名とTailVIPを割り当てます。
# 推論は`svc:ollama`と同じCaddyがbulletのOllamaへ優先的に振り分けるため、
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

# ThundermailのメールをAIエージェントから読むstalwart-mcpへ、安定したMagicDNS名とTailVIPを割り当てます。
# 公開するのは常時起動のseminarだけなのでService名にホスト名は入れません。
# 接続にはstalwart-mcp自身が発行するJWTが要ります。
# Claude.aiのコネクタのためにCloudflare Tunnel経由の`stalwart-mcp.ncaq.net`でインターネットにも公開しています(`cloudflare/seminar_stalwart_mcp.tf`)。
resource "tailscale_service" "stalwart_mcp" {
  name  = "svc:stalwart-mcp"
  ports = local.service_ports
}

# 文章を日本語の音声にするIrodori-TTSへ、安定したMagicDNS名とTailVIPを割り当てます。
# 公開するのは常時起動のseminarだけなのでService名にホスト名は入れません。
resource "tailscale_service" "irodori" {
  name  = "svc:irodori"
  ports = local.service_ports
}

# 音声を文字に起こすfaster-whisperへ、安定したMagicDNS名とTailVIPを割り当てます。
# 公開するのは常時起動のseminarだけなのでService名にホスト名は入れません。
resource "tailscale_service" "faster_whisper" {
  name  = "svc:faster-whisper"
  ports = ["tcp:${local.faster_whisper_port}"]
}
