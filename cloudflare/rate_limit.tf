# ゾーン全体で1つだけ持てるレート制限ルールセット。
# Freeプランではルール数1、期間10秒、ブロック継続10秒、特性はIPのみに制限される。
# https://developers.cloudflare.com/waf/rate-limiting-rules/#availability
# 別のホストにもレート制限を掛けたくなった時は、
# 新しいrulesetを作るのではなく、このrulesetへルールを足す。
# Tunnelで公開しているサービスなら、
# `seminar_<サービス名>.tf`の`rate_limit_rules`に書けば、
# `seminar.tf`が集めてここへ渡す。
# Pagesのような他のホストなら、
# `cache_rules.tf`のように`rules`を`concat`にして並べる。
resource "cloudflare_ruleset" "rate_limit" {
  zone_id     = cloudflare_zone.ncaq_net.id
  name        = "rate limit"
  description = "Zone-level rate limiting rules"
  kind        = "zone"
  phase       = "http_ratelimit"
  rules       = local.seminar_tunnel_rate_limit_rules

  lifecycle {
    precondition {
      condition     = length(local.seminar_tunnel_rate_limit_rules) <= 1
      error_message = "Freeプランではレート制限ルールはゾーン全体で1つまでです。"
    }
  }
}
