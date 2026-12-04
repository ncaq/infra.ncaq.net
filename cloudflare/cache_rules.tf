resource "cloudflare_ruleset" "cache_settings" {
  zone_id = var.zone_id
  name    = "cache settings"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = [
    # cdn.ncaq.netは静的ファイルの配信専用なので、
    # 拡張子に関わらず全てのレスポンスをキャッシュ対象にする。
    # TTLはゾーン設定の`edge_cache_ttl`と`browser_cache_ttl`に従う。
    {
      ref         = "cdn_cache_everything"
      description = "cdn.ncaq.netは全てキャッシュする"
      expression  = "(http.host eq \"cdn.ncaq.net\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
      }
      enabled = true
    },
    # niks3-private.ncaq.netはprivateリポジトリの成果物を認証付きで配るので、
    # エッジのキャッシュに載せない。
    # キャッシュキーはリクエストの認証を区別しないので、
    # 一度保存されると認証の無いGETにもエッジから返ってしまう。
    # 今はniks3が`Cache-Control`を付けず、
    # Cloudflareも`Authorization`の付いたリクエストへの応答を保存しないので載らないが、
    # オリジンの実装やCloudflareの既定に頼らずに防ぐ。
    {
      ref         = "niks3_private_bypass_cache"
      description = "niks3-private.ncaq.netはキャッシュしない"
      expression  = "(lower(http.host) eq \"niks3-private.ncaq.net\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache = false
      }
      enabled = true
    },
  ]
}
