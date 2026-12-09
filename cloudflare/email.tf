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
# 正規の送信経路はResendとThundermailで、どちらもDKIMとSPFを通している。
# ResendからThundermailへの移行中で、移行後はThundermailだけになる。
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

# DKIMとSESのReturn-Path用のMXは、Resendのドメインが返す値をそのまま使う。
resource "cloudflare_dns_record" "txt_dkim_resend" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "${var.resend_dkim_record.name}.ncaq.net"
  type    = "TXT"
  content = var.resend_dkim_record.value
  ttl     = 1
}

resource "cloudflare_dns_record" "mx_amazonses" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "${var.resend_spf_mx_record.name}.ncaq.net"
  type     = "MX"
  content  = var.resend_spf_mx_record.value
  ttl      = 1
  priority = tonumber(var.resend_spf_mx_record.priority)
}

# `_spf.mx.cloudflare.net`はCloudflare Email Routingの転送に必要。
# `-all`なので、includeを消すとその経路のメールは全て拒否される。
# `spf.thundermail.com`はThundermailからの送信用。
# 中にサポート窓口用のZendeskのincludeも含まれるが、
# 送信IPの変更に追随できることを優先してIPを直接書かずにincludeしている。
resource "cloudflare_dns_record" "txt_spf_root" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "v=spf1 include:_spf.mx.cloudflare.net include:amazonses.com include:spf.thundermail.com -all"
  ttl     = 1
}

# ThundermailのDKIM。
# 鍵はThundermail側のゾーンに置かれてローテーションされるので、
# こちらはセレクタごとのCNAMEを置くだけ。
# セレクタはThundermailのアカウント管理が独自ドメインの検証で要求する`tm1`から`tm3`。
resource "cloudflare_dns_record" "cname_dkim_thundermail" {
  for_each = toset(["tm1", "tm2", "tm3"])
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "${each.key}._domainkey.ncaq.net"
  type     = "CNAME"
  content  = "${each.key}.ncaq.net.dkim.thunderhosted.com"
  proxied  = false
  ttl      = 1
}

# Resendのドメインはこのレコードの値として`~all`を返すが、
# 上に書いた通り正規の送信経路以外は拒否するので`-all`にしていて、Resendの値は参照しない。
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
