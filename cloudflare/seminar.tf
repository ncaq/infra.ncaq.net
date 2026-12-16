resource "cloudflare_zero_trust_tunnel_cloudflared" "seminar" {
  account_id    = cloudflare_account.ncaq.id
  name          = "seminar"
  config_src    = "local"
  tunnel_secret = base64encode(random_password.seminar.result)
}

resource "random_password" "seminar" {
  length  = 63
  special = false
}

locals {
  # seminarがCloudflare Tunnel経由で公開しているサービス。
  # `<キー>.ncaq.net`がTunnelを向くCNAMEになる。
  # Tunnelからどこへ転送するかは、
  # dotfilesの`nixos/host/seminar/cloudflare-tunnel.nix`のingressにある。
  #
  # サービスごとの説明とルールは`seminar_<サービス名>.tf`に書く。
  # DNSレコードもここから作るので、
  # ルールを書かずにホストだけを公開することはできない。
  #
  # 値は以下の属性を全て持つ。
  # 無いものも空にして書き、書き忘れをplanの時点でエラーにする。
  # ルールの式には、そのホスト宛てのリクエストかどうかの判定を書かない。
  # 判定は下の`seminar_tunnel_*_rules`がまとめて付ける。
  #
  # - `firewall_unexpected_request`:
  #   正規の利用では送られてこないリクエストの条件。
  #   当てはまるものを`security.tf`のWAFのカスタムルールで拒否する。
  #   オリジンが自分で拒否するものでも、
  #   オリジンの実装の不備や設定の変更に頼らずにエッジで落とす多層防御として書く。
  # - `firewall_custom_rules`:
  #   `firewall_unexpected_request`に収まらない、そのサービス専用のWAFのカスタムルール。
  # - `cache_rules`: `cache_rules.tf`のCache Rule。
  # - `rate_limit_rules`: `rate_limit.tf`のレート制限ルール。
  #
  # ルールの`expression`は、そのホスト宛てのリクエストのうち対象にするものの条件。
  # そのホスト宛ての全てのリクエストを対象にする時は`null`にする。
  seminar_tunnel_services = {
    cdn           = local.seminar_cdn
    forgejo       = local.seminar_forgejo
    garage        = local.seminar_garage
    mcp-nixos     = local.seminar_mcp_nixos
    niks3-private = local.seminar_niks3_private
    niks3-public  = local.seminar_niks3_public
    stalwart-mcp  = local.seminar_stalwart_mcp
  }

  # そのホスト宛てのリクエストかどうかの判定。
  # `Host`には大文字やポートや末尾のドットが付きうるが、
  # エッジがそれを正規化するかは確かめられないので、
  # 小文字にしてから前方一致で判定する。
  # 前方一致で余分に当たる`niks3-private.ncaq.net.example`のようなホストは、
  # このゾーンには来ないかTunnelで404になるので、
  # 余分に拒否やキャッシュの除外をしても安全側に倒れる。
  seminar_tunnel_host_expression = {
    for name, record in cloudflare_dns_record.seminar_tunnel :
    name => "starts_with(lower(http.host), \"${record.name}\")"
  }

  # 各サービスのルールの式に、そのホスト宛てかどうかの判定を付けたもの。
  seminar_tunnel_firewall_custom_rules = flatten([
    for name, service in local.seminar_tunnel_services : [
      for rule in service.firewall_custom_rules : merge(rule, {
        expression = rule.expression == null ? "(${local.seminar_tunnel_host_expression[name]})" : "(${local.seminar_tunnel_host_expression[name]} and (${rule.expression}))"
      })
    ]
  ])
  # Freeプランではカスタムルールがゾーン全体で5つまでなので、
  # ホストごとにルールを分けずに1つのルールの式へまとめる。
  seminar_tunnel_firewall_unexpected_request_expression = join(" or ", [
    for name, service in local.seminar_tunnel_services :
    "(${local.seminar_tunnel_host_expression[name]} and (${service.firewall_unexpected_request}))"
  ])
  seminar_tunnel_cache_rules = flatten([
    for name, service in local.seminar_tunnel_services : [
      for rule in service.cache_rules : merge(rule, {
        expression = rule.expression == null ? "(${local.seminar_tunnel_host_expression[name]})" : "(${local.seminar_tunnel_host_expression[name]} and (${rule.expression}))"
      })
    ]
  ])
  # レート制限ルールはFreeプランでは式に使えるものが他のルールより限られていて、
  # `lower`や`starts_with`を使えるかは確かめていないので、
  # ホストの判定は完全一致にする。
  seminar_tunnel_rate_limit_rules = flatten([
    for name, service in local.seminar_tunnel_services : [
      for rule in service.rate_limit_rules : merge(rule, {
        expression = rule.expression == null ? "(http.host eq \"${cloudflare_dns_record.seminar_tunnel[name].name}\")" : "(http.host eq \"${cloudflare_dns_record.seminar_tunnel[name].name}\" and (${rule.expression}))"
      })
    ]
  ])
}

resource "cloudflare_dns_record" "seminar_tunnel" {
  for_each = toset(keys(local.seminar_tunnel_services))

  zone_id = cloudflare_zone.ncaq_net.id
  name    = "${each.key}.ncaq.net"
  type    = "CNAME"
  content = "${cloudflare_zero_trust_tunnel_cloudflared.seminar.id}.cfargotunnel.com"
  proxied = true
  ttl     = 1
}
