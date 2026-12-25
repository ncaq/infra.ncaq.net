resource "cloudflare_pages_project" "ncaq_net" {
  account_id        = cloudflare_account.ncaq.id
  name              = "ncaq-net"
  production_branch = "master"

  source = {
    type = "github"
    config = {
      owner                          = "ncaq"
      repo_name                      = "ncaq.net"
      production_deployments_enabled = false
      preview_deployment_setting     = "none"
    }
  }
}

resource "cloudflare_pages_domain" "ncaq_net_apex" {
  account_id   = cloudflare_account.ncaq.id
  project_name = cloudflare_pages_project.ncaq_net.name
  name         = "ncaq.net"
}

resource "cloudflare_dns_record" "root" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = cloudflare_pages_domain.ncaq_net_apex.name
  type    = "CNAME"
  content = cloudflare_pages_project.ncaq_net.subdomain
  proxied = true
  ttl     = 1
}

# MTA-STS(RFC 8461)のポリシーを配るホスト。
# ポリシーの取得先は`https://mta-sts.ncaq.net/.well-known/mta-sts.txt`に固定されていて、
# 送信側はリダイレクトを追わないので、apexとは別のホスト名が要る。
# ポリシーはncaq.netリポジトリの`public/.well-known/mta-sts.txt`にあり、
# WKDと同じくこのプロジェクトの`/.well-known/`から配るので、
# 新しいプロジェクトは作らずに同じプロジェクトへドメインを足している。
# `_redirects`は`/.well-known/*`を200で返すので、このホストでもポリシーはそのまま返る。
resource "cloudflare_pages_domain" "ncaq_net_mta_sts" {
  account_id   = cloudflare_account.ncaq.id
  project_name = cloudflare_pages_project.ncaq_net.name
  name         = "mta-sts.ncaq.net"
}

resource "cloudflare_dns_record" "mta_sts" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = cloudflare_pages_domain.ncaq_net_mta_sts.name
  type    = "CNAME"
  content = cloudflare_pages_project.ncaq_net.subdomain
  proxied = true
  ttl     = 1
}

resource "cloudflare_pages_project" "www_ncaq_net" {
  account_id        = cloudflare_account.ncaq.id
  name              = "www-ncaq-net"
  production_branch = "master"
}

resource "cloudflare_pages_domain" "www_ncaq_net_www" {
  account_id   = cloudflare_account.ncaq.id
  project_name = cloudflare_pages_project.www_ncaq_net.name
  name         = "www.ncaq.net"
}

resource "cloudflare_dns_record" "www" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = cloudflare_pages_domain.www_ncaq_net_www.name
  type    = "CNAME"
  content = cloudflare_pages_project.www_ncaq_net.subdomain
  proxied = true
  ttl     = 1
}
