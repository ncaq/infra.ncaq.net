# cdn.ncaq.net
#
# seminarからCloudflare Tunnel経由で静的なファイルを配信する。
# Pagesには1ファイル25MiBの制限があり配信できないファイルがあるため移行した。
# 配信設定はdotfilesの`nixos/host/seminar/cdn.nix`にあり、
# コンテナの中のCaddyがファイルを返すだけ。
locals {
  seminar_cdn = {
    # 静的なファイルを返すだけなので、読み出し以外は要らない。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\"}"
    firewall_custom_rules       = []
    cache_rules = [
      # 静的なファイルの配信専用なので、
      # 拡張子に関わらず全てのレスポンスをキャッシュ対象にする。
      # TTLはゾーン設定の`edge_cache_ttl`と`browser_cache_ttl`に従う。
      {
        ref         = "cdn_cache_everything"
        description = "cdn.ncaq.netは全てキャッシュする"
        expression  = null
        action      = "set_cache_settings"
        action_parameters = {
          cache = true
        }
        enabled = true
      },
    ]
    rate_limit_rules = []
  }
}
