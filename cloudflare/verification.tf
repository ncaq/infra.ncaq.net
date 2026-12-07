# 外部サービスにドメインの所有を証明するためのレコード。

resource "cloudflare_dns_record" "txt_atproto" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_atproto.ncaq.net"
  type    = "TXT"
  content = "did=did:plc:2ivzjhpzepddchdol2xn2nba"
  comment = "bsky.app"
  ttl     = 300
}

resource "cloudflare_dns_record" "txt_discord" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "_discord.ncaq.net"
  type    = "TXT"
  content = "dh=08cb031d3313b647d5cb1de68a32bcbd39ea629d"
  ttl     = 300
}

resource "cloudflare_dns_record" "txt_openai" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "openai-domain-verification=dv-UOhZhkLVDPgiNIvpnIqd7WQa"
  ttl     = 300
}

resource "cloudflare_dns_record" "txt_google_verification" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ncaq.net"
  type    = "TXT"
  content = "google-site-verification=F2w0ad_9TYxlSSYJnKjdCt8oco11oOfYHYMuCsvfLYw"
  ttl     = 300
}
