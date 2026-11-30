# アカウントそのもの。
# destroyするとプロバイダはアカウントの削除APIを呼ぶので、Terraformからの削除を禁止する。
resource "cloudflare_account" "ncaq" {
  name = "ncaq@ncaq.net"

  settings = {
    # メンバーは自分1人だが、ダッシュボードの操作で外されても気づけるよう明示する。
    enforce_twofactor   = true
    abuse_contact_email = local.notification_email
  }

  lifecycle {
    prevent_destroy = true

    # 他のリソースはvar.account_idを参照するので、取り違えると別のアカウントに適用されてしまう。
    postcondition {
      condition     = self.id == var.account_id
      error_message = "var.account_idがこのアカウントのIDと一致しません。"
    }
  }
}
