# Tunnelで公開しているサービスのルールは、
# `seminar_<サービス名>.tf`に書いたものを`seminar.tf`で集めている。
resource "cloudflare_ruleset" "cache_settings" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "cache settings"
  kind    = "zone"
  phase   = "http_request_cache_settings"

  rules = concat(
    local.seminar_tunnel_cache_rules,
    local.cdn_cache_rules,
  )
}
