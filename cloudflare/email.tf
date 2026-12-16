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
# 正規の送信経路はThundermailだけで、DKIMとSPFを通している。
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

# `spf.thundermail.com`はThundermailからの送信用。
# 中にサポート窓口用のZendeskのincludeも含まれるが、
# 送信IPの変更に追随できることを優先してIPを直接書かずにincludeしている。
resource "cloudflare_dns_record" "txt_spf_root" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "v=spf1 include:spf.thundermail.com -all"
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

# 送信元のサーバがncaq.net宛ての配送でTLSに失敗した時のレポートの宛先(RFC 8460)。
# 値はThundermailが独自ドメインの設定で案内するもの。
resource "cloudflare_dns_record" "txt_tls_rpt" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_smtp._tls.ncaq.net"
  type    = "TXT"
  content = "v=TLSRPTv1; rua=mailto:postmaster@ncaq.net"
  ttl     = 1
}

# MTA-STS(RFC 8461)のポリシーの版。
# ポリシー本体はncaq.netリポジトリの`public/.well-known/mta-sts.txt`にあり、
# `mta-sts.ncaq.net`(pages.tf)から配っている。
# 送信側はidが変わった時だけポリシーを取り直すので、
# ポリシーを変えたらidも必ず変える。
# idは必ずポリシーの後に変える。
# ncaq.netをPagesへデプロイして、
# `https://mta-sts.ncaq.net/.well-known/mta-sts.txt`が新しいポリシーを返すことを確かめてから、
# idを変えてapplyする。
# 先にidを変えると、
# その間に新しいidを見た送信側が古いポリシーを新しいidと結び付けてキャッシュし、
# 次にidが変わるまで取り直さないので、
# 最長で`max_age`の間は古いポリシーが使われ続ける。
# idはポリシーを変えたJSTの日時を`YYYYMMDDTHHMMSS`の形にしたもの。
# 同じ日にポリシーを2回変えてもidが変わるように、時刻まで含めている。
# idに使えるのは英数字だけなので、`-`や`:`の区切りは入れない。
# Thundermailも`_mta-sts`のTXTを案内するが、
# そのidはThundermail自身のポリシーの版なので流用しない。
#
# ポリシーの`mx`はmx_thundermailと手で揃えている。
# ThundermailがMXのホスト名を変えたらポリシーも追随させないと、
# `mode: enforce`の時は受信が止まる。
resource "cloudflare_dns_record" "txt_mta_sts" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_mta-sts.ncaq.net"
  type    = "TXT"
  content = "v=STSv1; id=20261216T130757"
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
