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

locals {
  # niks3-private.ncaq.net向けのリクエストかどうかの判定。
  # WAFのルールと`cache_rules.tf`のCache Ruleで同じものを使い、片方だけ外れないようにする。
  # `Host`には大文字やポートや末尾のドットが付きうるが、
  # エッジがそれを正規化するかは確かめられないので、
  # 小文字にしてから前方一致で判定する。
  # 前方一致で余分に当たる`niks3-private.ncaq.net.example`のようなホストは、
  # このゾーンには来ないかTunnelで404になるので、
  # 余分に拒否やキャッシュの除外をしても安全側に倒れる。
  niks3_private_host_expression = "starts_with(lower(http.host), \"${cloudflare_dns_record.seminar_tunnel["niks3-private"].name}\")"
}

resource "cloudflare_ruleset" "firewall_custom" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "firewall custom"
  kind    = "zone"
  phase   = "http_request_firewall_custom"

  rules = [
    {
      ref         = "leaked_password"
      description = "漏洩済みのパスワードでの認証にはチャレンジを出す"
      expression  = "(cf.waf.credential_check.password_leaked)"
      action      = "managed_challenge"
      enabled     = true
    },
    # niks3-private.ncaq.netはprivateリポジトリのGitHub ActionsがOIDCのJWTで読み書きするための入口。
    # niks3の静的なAPIトークンは全権限を持ち、
    # tailnetの全ての端末に置いているので、
    # 漏れてもtailnetの中からしか使えないようにここで拒否する。
    # JWTはヘッダが`{"`で始まるのでbase64urlでは`eyJ`で始まる。
    # 以下の2つの形だけを通す許可リストにして、
    # 大文字小文字や空白を変えた形も通さない。
    # - `Bearer eyJ`: niks3のクライアントのpush
    # - `Basic bml4OmV5S`: Nixがnetrcから送るBasic認証で、`nix:eyJ`をbase64にした先頭。
    #   netrcの`login`を`nix`にすることを前提にしている。
    #   9文字目の`S`はパスワードの3文字目の上位6bitしか表さないので、
    #   実際には`nix:ey[H-K]`を通す。
    #   JWTの4文字目は発行元で変わるので、接頭辞はこれ以上伸ばさない。
    # 静的トークンが`ey`で始まるとすり抜けるので、
    # 作り直す時は先頭が`ey`でないことを確かめる。
    # `Authorization`の無いリクエストは通し、
    # 認証の要るものはniks3が401を返す。
    # ヘッダが多すぎると`http.request.headers`に全ては入らず、
    # 後ろに置いた`Authorization`が検査から外れうるので、
    # 切り詰められたリクエストは拒否する。
    # CIのリクエストのヘッダは数個なので切り詰められることは無い。
    # 検査するのは先頭の`Authorization`だけなので、
    # 2つ以上あるリクエストも拒否して、
    # 下流が2つ目以降の値を使うかどうかに頼らない。
    {
      ref         = "niks3_private_jwt_only"
      description = "niks3-private.ncaq.netへはJWTの認証情報だけを通す"
      expression  = "(${local.niks3_private_host_expression} and (http.request.headers.truncated or len(http.request.headers[\"authorization\"]) > 1 or (any(lower(http.request.headers.names[*])[*] eq \"authorization\") and not starts_with(http.request.headers[\"authorization\"][0], \"Bearer eyJ\") and not starts_with(http.request.headers[\"authorization\"][0], \"Basic bml4OmV5S\"))))"
      action      = "block"
      enabled     = true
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
