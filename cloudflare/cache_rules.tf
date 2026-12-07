resource "cloudflare_ruleset" "cache_settings" {
  zone_id = cloudflare_zone.ncaq_net.id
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
      expression  = "(http.host eq \"${cloudflare_dns_record.seminar_tunnel["cdn"].name}\")"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
      }
      enabled = true
    },
    # niks3-public.ncaq.netのNARは、
    # 匿名で読めてファイルハッシュが名前なので内容が変わらない。
    # `.nar.zst`の`zst`は既定でキャッシュ対象の拡張子だが、
    # niks3が`Cache-Control`を付けないので既定では2時間しかエッジに残らない。
    # 成功した応答だけを長く残して、自宅の回線の上りを使う回数を減らす。
    # 404などは既定の短いTTLに任せる。
    # 512MBを超えるNARはプランの上限でキャッシュされずオリジンに届く。
    # narinfoなどの他のパスは内容が変わりうるので対象にしない。
    {
      ref         = "niks3_public_nar_cache"
      description = "niks3-public.ncaq.netのNARを長くキャッシュする"
      expression  = "(http.host eq \"${cloudflare_dns_record.seminar_tunnel["niks3-public"].name}\" and starts_with(http.request.uri.path, \"/nar/\"))"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
        edge_ttl = {
          mode = "respect_origin"
          status_code_ttl = [
            {
              status_code_range = {
                from = 200
                to   = 299
              }
              value = 31536000
            },
          ]
        }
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
      expression  = "(${local.niks3_private_host_expression})"
      action      = "set_cache_settings"
      action_parameters = {
        cache = false
      }
      enabled = true
    },
  ]
}
