# Email Routingの有効化。
resource "cloudflare_email_routing_settings" "ncaq_net" {
  zone_id            = cloudflare_zone.ncaq_net.id
  support_subaddress = false
}

# Email Routing宛先アドレス
resource "cloudflare_email_routing_address" "gmail" {
  account_id = cloudflare_account.ncaq.id
  email      = "ncaq.net@gmail.com"
}

# 全メール転送ルール
resource "cloudflare_email_routing_catch_all" "catch_all" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "Catch all"
  enabled = true

  matchers = [
    {
      type = "all"
    }
  ]

  actions = [
    {
      type  = "forward"
      value = [cloudflare_email_routing_address.gmail.email]
    }
  ]
}

# Email Routingが使うMXとDKIMのレコード。
# Cloudflareが所有する読み取り専用のレコードなので、
# 個別のcloudflare_dns_recordとしては持たない。
resource "cloudflare_email_routing_dns" "ncaq_net" {
  zone_id = cloudflare_zone.ncaq_net.id
}

# 認証
# 正規の送信経路はResendだけで、DKIMとSPFを通している。
# ResendはResend ForgeとSESのどちらかから送る。
# Forgeから出るのは送信の一部で、
# 残りとForgeが配信できない時のフォールバックはSESから出る。
# SPFにamazonses.comがあるのはSESから出る分のため。
# DMARCレポート上でそれ以外の送信元は全てなりすましなので、
# quarantineではなくrejectで弾く。
# レポートはCloudflareのDMARC Managementに集約している。
resource "cloudflare_dns_record" "txt_dmarc" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_dmarc.ncaq.net"
  type    = "TXT"
  content = "v=DMARC1; p=reject; rua=mailto:9ebd3e36b8184ac595e59834e3c55330@dmarc-reports.cloudflare.net"
  ttl     = 1
}

resource "cloudflare_dns_record" "txt_dkim_resend" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "resend._domainkey.ncaq.net"
  type    = "TXT"
  content = "p=MIGfMA0GCSqGSIb3DQEBAQUAA4GNADCBiQKBgQDhvirIaSsC/w599eQYBCubrI9d9HoZoc5BlVZ2zlDqUk8QNy49OMZPxLvtA7D9P1e3Mz2m1/un9VYd0z3CG0CPmnrwcwccYNOM9NFB9eKTHxLsvdiRAwhGEp0XQ6bZUmu1VhwVpDqO7cmQ4m/6nS2retFjPQ74IKJ4R1OHOSbfEQIDAQAB"
  ttl     = 1
}

resource "cloudflare_dns_record" "mx_amazonses" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "send.ncaq.net"
  type     = "MX"
  content  = "feedback-smtp.ap-northeast-1.amazonses.com"
  ttl      = 1
  priority = 10
}

# `_spf.mx.cloudflare.net`はCloudflare Email Routingの転送に必要。
# `-all`なので、includeを消すとその経路のメールは全て拒否される。
resource "cloudflare_dns_record" "txt_spf_root" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "v=spf1 include:_spf.mx.cloudflare.net include:amazonses.com -all"
  ttl     = 1
}

resource "cloudflare_dns_record" "txt_spf_send" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "send.ncaq.net"
  type    = "TXT"
  content = "v=spf1 include:amazonses.com -all"
  ttl     = 1
}

# Resend Forge経由で送る時のReturn-Path。
# SPFとバウンス受信用のMXはCNAMEの先でResendが管理している。
# プロキシを有効にするとResend側の検証に失敗する。
# Forgeを有効にしてもSESからの送信は残るので、
# `send`のレコードも残す必要がある。
resource "cloudflare_dns_record" "cname_resend_forge" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "mail.ncaq.net"
  type    = "CNAME"
  content = "send.forge.rmta.net"
  proxied = false
  ttl     = 1
}

# クライアント向けヒント
resource "cloudflare_dns_record" "srv_imap" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "_imap._tls.ncaq.net"
  type     = "SRV"
  priority = 1
  data = {
    priority = 1
    weight   = 1
    port     = 993
    target   = "imap.gmail.com"
  }
  ttl = 1
}

resource "cloudflare_dns_record" "srv_smtp" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "_submission._tcp.ncaq.net"
  type     = "SRV"
  priority = 1
  data = {
    priority = 1
    weight   = 1
    port     = 465
    target   = "smtp.resend.com"
  }
  ttl = 1
}
