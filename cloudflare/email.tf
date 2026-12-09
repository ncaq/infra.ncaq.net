# 受信はThundermail。
# ドメイン、エイリアス、catch-allはThundermailのダッシュボードで手作業で設定している。
# 管理APIが無いのでIaCにはできない。
# Thundermailの独自ドメインの検証は、
# このMXが優先度10で`mail.thundermail.com`を向いていることを必須にしている。
resource "cloudflare_dns_record" "mx_thundermail" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "ncaq.net"
  type     = "MX"
  content  = "mail.thundermail.com"
  priority = 10
  ttl      = 1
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

# `spf.thundermail.com`はThundermailからの送信用。
# 中にサポート窓口用のZendeskのincludeも含まれるが、
# 送信IPの変更に追随できることを優先してIPを直接書かずにincludeしている。
resource "cloudflare_dns_record" "txt_spf_root" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "v=spf1 include:amazonses.com include:spf.thundermail.com -all"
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

# 送信元のサーバがncaq.net宛ての配送でTLSに失敗した時のレポートの宛先(RFC 8460)。
# 値はThundermailが独自ドメインの設定で案内するもの。
resource "cloudflare_dns_record" "txt_tls_rpt" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_smtp._tls.ncaq.net"
  type    = "TXT"
  content = "v=TLSRPTv1; rua=mailto:postmaster@ncaq.net"
  ttl     = 1
}

# クライアント向けヒント(RFC 6186、RFC 6764、RFC 8620)。
# 値はThundermailが独自ドメインの設定で案内するもの。
resource "cloudflare_dns_record" "srv_https" {
  for_each = toset(["_jmap", "_caldavs", "_carddavs"])
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "${each.key}._tcp.ncaq.net"
  type     = "SRV"
  priority = 0
  data = {
    priority = 0
    weight   = 1
    port     = 443
    target   = "mail.thundermail.com"
  }
  ttl = 1
}

resource "cloudflare_dns_record" "srv_imaps" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "_imaps._tcp.ncaq.net"
  type     = "SRV"
  priority = 0
  data = {
    priority = 0
    weight   = 1
    port     = 993
    target   = "mail.thundermail.com"
  }
  ttl = 1
}

resource "cloudflare_dns_record" "srv_smtp" {
  zone_id  = cloudflare_zone.ncaq_net.id
  name     = "_submission._tcp.ncaq.net"
  type     = "SRV"
  priority = 0
  data = {
    priority = 0
    weight   = 1
    port     = 587
    target   = "mail.thundermail.com"
  }
  ttl = 1
}
