# このリポジトリのTerraformのstateを置くバケット。
# backendからの読み書きには、このバケットだけに絞ったObject Read & WriteのR2トークンを使う。
# トークンの値はstateに残るので、トークンはTerraformで管理せずダッシュボードで作り、sopsに入れる。
#
# R2は空でないバケットの削除を拒否するが、
# 作り直しになる変更をplanの時点で止めるためにTerraformからの削除も禁止する。
# `force_destroy`は中身を消してから削除させるので有効にしない。
resource "cloudflare_r2_bucket" "terraform_state" {
  account_id    = cloudflare_account.ncaq.id
  name          = "infra-ncaq-net-terraform-state"
  location      = "apac"
  storage_class = "Standard"

  lifecycle {
    prevent_destroy = true
  }
}
