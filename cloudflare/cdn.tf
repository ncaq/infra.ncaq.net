# cdn.ncaq.net
#
# R2のバケットをカスタムドメインで公開して静的なファイルを配信する。
# Pagesには1ファイル25MiBの制限があるので、Pagesではなく、その制限が無いR2に置いている。
# 以前はseminarからCloudflare Tunnel経由で配信していたが、
# 配信のためだけにセルフホストランナと配信のコンテナを持つのは重いので移した。
#
# 中身はcdn.ncaq.netリポジトリの`public/`で、
# masterへのpushでGitHubのホストランナがS3互換のAPIでこのバケットへ同期する。
# 同期に使うR2のAPIトークンは、このバケットだけに絞ったObject Read & Writeのものを、
# ダッシュボードで作ってcdn.ncaq.netリポジトリのsecretに置く。
# トークンの値はstateに残るので、`terraform_state.tf`のトークンと同じくTerraformでは管理しない。
#
# R2の公開バケットにはディレクトリの一覧もindexのドキュメントも無いので、
# ディレクトリへのリクエストは404になる。
#
# 中身はリポジトリから作り直せるので、`terraform_state.tf`のバケットと違って削除は禁止しない。
# 空でないバケットはR2が削除を拒否する。
resource "cloudflare_r2_bucket" "cdn" {
  account_id = cloudflare_account.ncaq.id
  name       = "cdn-ncaq-net"
  location   = "apac"
}

# カスタムドメインを付けるとCloudflareがDNSのレコードを自動で作る。
# そのレコードはR2が管理するので、`cloudflare_dns_record`では書かない。
resource "cloudflare_r2_custom_domain" "cdn" {
  account_id  = cloudflare_account.ncaq.id
  bucket_name = cloudflare_r2_bucket.cdn.name
  zone_id     = cloudflare_zone.ncaq_net.id
  domain      = "cdn.ncaq.net"
  enabled     = true
  # ゾーンの`min_tls_version`はR2のカスタムドメインには効かず、
  # 書かないと1.0になるので、ゾーンと同じ値を設定する。
  # https://developers.cloudflare.com/ssl/edge-certificates/additional-options/minimum-tls/
  min_tls = local.zone_settings.min_tls_version
}

locals {
  # cdn.ncaq.net宛てのリクエストかどうかの判定。
  # `seminar.tf`の`seminar_tunnel_host_expression`と同じ理由で、小文字にしてから前方一致で判定する。
  cdn_host_expression = "starts_with(lower(http.host), \"${cloudflare_r2_custom_domain.cdn.domain}\")"

  cdn_cache_rules = [
    # 静的なファイルの配信専用なので、
    # 拡張子に関わらず全てのレスポンスをキャッシュ対象にする。
    # TTLはゾーン設定の`edge_cache_ttl`と`browser_cache_ttl`に従う。
    {
      ref         = "cdn_cache_everything"
      description = "cdn.ncaq.netは全てキャッシュする"
      expression  = "(${local.cdn_host_expression})"
      action      = "set_cache_settings"
      action_parameters = {
        cache = true
      }
    },
  ]

  # 過去にcdn.ncaq.netで配っていて、今は別の場所にあるもの。
  # 元のURLを登録したままのクライアントのために転送先を返す。
  # クエリ文字列は転送先で意味を持たないので引き継がない。
  cdn_redirects = {
    "dic-nico-intersection-pixiv.txt" = {
      target_url  = "https://raw.githubusercontent.com/ncaq/dic-nico-intersection-pixiv/master/public/dic-nico-intersection-pixiv-google.txt"
      status_code = 301
    }
    "keymap.txt" = {
      target_url  = "https://raw.githubusercontent.com/ncaq/dotfiles/master/mozc/keymap.txt"
      status_code = 301
    }
    # これだけはseminarのCaddyで配っていた頃から一時的なリダイレクトにしている。
    "nlod.txt" = {
      target_url  = "https://raw.githubusercontent.com/ncaq/dotfiles/master/mozc/nlod.txt"
      status_code = 302
    }
    "uBlacklist.txt" = {
      target_url  = "https://raw.githubusercontent.com/ncaq/uBlacklistRule/master/uBlacklist.txt"
      status_code = 301
    }
    "uBlockOrigin.txt" = {
      target_url  = "https://raw.githubusercontent.com/ncaq/uBlacklistRule/master/uBlockOrigin.txt"
      status_code = 301
    }
  }
}

# ゾーン全体で1つだけ持てるリダイレクトのルールセット。
# Freeプランではルール数10まで。
# https://developers.cloudflare.com/rules/url-forwarding/#availability
# 別のホストのリダイレクトを足す時は、新しいrulesetを作るのではなく、このrulesetへルールを足す。
resource "cloudflare_ruleset" "redirect" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "redirect"
  kind    = "zone"
  phase   = "http_request_dynamic_redirect"

  rules = [
    for path, redirect in local.cdn_redirects : {
      ref         = "cdn_redirect_${replace(lower(path), "/[^a-z0-9]/", "_")}"
      description = "cdn.ncaq.netの/${path}を移転先へリダイレクトする"
      expression  = "(${local.cdn_host_expression} and http.request.uri.path eq \"/${path}\")"
      action      = "redirect"
      action_parameters = {
        from_value = {
          status_code = redirect.status_code
          target_url = {
            value = redirect.target_url
          }
          preserve_query_string = false
        }
      }
    }
  ]

  lifecycle {
    precondition {
      condition     = length(local.cdn_redirects) <= 10
      error_message = "Freeプランではリダイレクトのルールはゾーン全体で10個までです。"
    }
  }
}
