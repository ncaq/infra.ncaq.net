resource "cloudflare_bot_management" "ncaq_net" {
  zone_id                 = cloudflare_zone.ncaq_net.id
  ai_bots_protection      = "disabled"
  ai_training             = "disabled"
  ai_user                 = "disabled"
  aisearch                = "disabled"
  content_bots_protection = "disabled"
  crawler_protection      = "disabled"
  enable_js               = false
  fight_mode              = false
  is_robots_txt_managed   = false
}

# Forgejoにログインフォームがあるので、
# 漏洩済みの資格情報でのログイン試行を検出する。
# 検出だけでは何も起きないため、下のカスタムルールでチャレンジを出す。
resource "cloudflare_leaked_credential_check" "ncaq_net" {
  zone_id = cloudflare_zone.ncaq_net.id
  enabled = true
}

# Freeプランではカスタムルールがゾーン全体で5つまで。
# https://developers.cloudflare.com/waf/custom-rules/#availability
# Tunnelで公開しているサービスのルールは、
# `seminar_<サービス名>.tf`に書いたものを`seminar.tf`で集めている。
resource "cloudflare_ruleset" "firewall_custom" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "firewall custom"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = concat(
    [
      # `Authorization`はHTTPの仕様で1つしか送れないヘッダなので、2つ以上あれば不審。
      # ヘッダが多すぎると`http.request.headers`に全ては入らず、
      # 後ろに置いたヘッダが他のルールの検査から外れうる。
      # 正規のクライアントはどちらも送ってこないので、ゾーン全体で拒否する。
      # 2026-12-07に試した時点では、どちらもこのルールに届かなかった。
      # `Authorization`が2つあるリクエストは、
      # HTTP/2でもHTTP/1.1でもゾーンの処理に入る前にエッジが400を返していた。
      # 名前の違うダミーのヘッダを2000個付けても`http.request.headers.truncated`は真にならなかった。
      # よってこのルールは、Cloudflareの今の挙動に頼らないための保険として置いている。
      # 他のルールはこれが先に拒否していることを前提に、
      # 先頭の`Authorization`だけを検査し、切り詰めを気にせずにヘッダの有無を見るので、
      # 先に評価されるように先頭に置く。
      {
        ref         = "suspicious_headers"
        description = "Authorizationが2つ以上あるリクエストとヘッダが切り詰められたリクエストを拒否する"
        expression  = "(http.request.headers.truncated or len(http.request.headers[\"authorization\"]) > 1)"
        action      = "block"
        enabled     = true
      },
      {
        ref         = "leaked_password"
        description = "漏洩済みのパスワードでの認証にはチャレンジを出す"
        expression  = "(cf.waf.credential_check.password_leaked)"
        action      = "managed_challenge"
        enabled     = true
      },
    ],
    local.seminar_tunnel_firewall_custom_rules,
    [
      {
        ref         = "tunnel_unexpected_request"
        description = "Tunnelで公開しているサービスへの正規の利用では送られてこないリクエストを拒否する"
        expression  = local.seminar_tunnel_firewall_unexpected_request_expression
        action      = "block"
        enabled     = true
      },
    ],
  )

  lifecycle {
    precondition {
      condition     = length(local.seminar_tunnel_firewall_unexpected_request_expression) <= 4096
      error_message = "tunnel_unexpected_requestの式がCloudflareの上限の4096文字を超えています。"
    }
  }
}

# Freeプランで使えるCloudflareの管理ルールセット。
# Log4ShellやShellshockのような影響が大きく広く悪用される脆弱性への攻撃を拒否する。
# Freeプランでは既定でデプロイされるとされているが、
# このゾーンには`http_request_firewall_managed`のエントリポイントが無く実行されていなかったので、
# 明示的にデプロイする。
# Tunnelの先のサービスだけでなくPagesも守れるのでゾーン全体に掛ける。
resource "cloudflare_ruleset" "firewall_managed" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "firewall managed"
  kind    = "zone"
  phase   = "http_request_firewall_managed"

  rules = [
    {
      ref         = "cloudflare_managed_free"
      description = "Cloudflare Managed Free Rulesetを実行する"
      expression  = "true"
      action      = "execute"
      action_parameters = {
        id = "77454fe2d30c4220b5701f6fdfb893ba"
      }
      enabled = true
    },
  ]
}

resource "cloudflare_managed_transforms" "ncaq_net" {
  zone_id = cloudflare_zone.ncaq_net.id
  managed_request_headers = [
    { id = "add_client_certificate_headers", enabled = false },
    { id = "add_visitor_location_headers", enabled = false },
    { id = "remove_visitor_ip_headers", enabled = false },
    { id = "add_waf_credential_check_status_header", enabled = false },
  ]
  managed_response_headers = [
    { id = "remove_x-powered-by_header", enabled = false },
    { id = "add_security_headers", enabled = false },
  ]
}
