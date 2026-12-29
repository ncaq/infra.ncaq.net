locals {
  notification_email = "ncaq@ncaq.net"
}

resource "cloudflare_notification_policy" "passive_origin_monitoring" {
  account_id  = cloudflare_account.ncaq.id
  name        = "Passive Origin Monitoring"
  description = "Receive an email when your origin becomes unreachable"
  alert_type  = "real_origin_monitoring"
  mechanisms = {
    email = [{ id = local.notification_email }]
  }
}

# Universal SSLの通知(`universal_ssl_event_type`)は使わない。
#
# 検証が終わっていない間は、約1分間隔の確認のたびに検証の失敗として通知される。
# apexとワイルドカードの2つのトークンの検証が終わるまでに何通か届くのが普通で、
# TXTレコードの追加を求める文面でも、CloudflareがDNSを管理しているので対応は要らない。
# 通知の種類を絞り込むフィルタも無いので、本当の失敗と見分けられない。
# https://developers.cloudflare.com/ssl/edge-certificates/changing-dcv-method/validation-backoff-schedule/
#
# 更新が本当に進んでいないことは、配られている証明書の残り日数で検知する。
# dotfilesの`nixos/host/seminar/mackerel.nix`のチェックが、
# この通知の対象ではないPagesとR2とAI Searchのカスタムドメインの証明書も含めて見ている。

# 緩和はCloudflareが自動で行うが、攻撃を受けたこと自体に気づけるようにする。
resource "cloudflare_notification_policy" "dos_attack_l7" {
  account_id  = cloudflare_account.ncaq.id
  name        = "HTTP DDoS Attack"
  description = "HTTP DDoS攻撃を検出して緩和した時にメールで通知する"
  alert_type  = "dos_attack_l7"
  mechanisms = {
    email = [{ id = local.notification_email }]
  }
}
