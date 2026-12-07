# forgejo.ncaq.net
#
# seminarのコンテナで動かしているForgejo。
# 設定はdotfilesの`nixos/host/seminar/forgejo.nix`にある。
# webのUI、gitのsmart HTTP、LFS、API、パッケージレジストリをTunnel経由で公開している。
# アカウントの登録は無効にしている。
locals {
  seminar_forgejo = {
    # gitのsmart HTTP、LFS、API、パッケージレジストリがGETとPOST以外のメソッドも使う。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\" \"POST\" \"PUT\" \"PATCH\" \"DELETE\" \"OPTIONS\"}"
    firewall_custom_rules       = []
    cache_rules                 = []
    rate_limit_rules            = []
  }
}

# ssh接続でcloneやpushを行うためのアクセスポイントです。
# Cloudflare Zero Trust Tunnelは、
# httpsでは一回での通信に転送量制限を厳しく設定していて、
# 無料版ではそれを解除できません。
# よってsshでも接続できるようにしています。
# Tailscale経由でのみアクセス可能です。
# CNAMEで`seminar.border-saurolophus.ts.net`を参照させたかったのですが、
# WindowsとAndroidが現状CNAMEチェーンを追跡しないため、
# IPアドレスを指定しています。
# TailscaleのIPアドレスは公開しても問題ないため`proxied = false`。
resource "cloudflare_dns_record" "forgejo_ssh_v4" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ssh.forgejo.ncaq.net"
  type    = "A"
  content = var.seminar_tailscale_ipv4
  proxied = false
  ttl     = 1
}

resource "cloudflare_dns_record" "forgejo_ssh_v6" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = "ssh.forgejo.ncaq.net"
  type    = "AAAA"
  content = var.seminar_tailscale_ipv6
  proxied = false
  ttl     = 1
}
