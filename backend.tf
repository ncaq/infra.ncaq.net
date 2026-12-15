# stateはCloudflare R2の`cloudflare/terraform_state.tf`のバケットに置く。
# 認証には、このバケットだけに絞ったObject Read & WriteのR2トークンを、
# `.sops.env`の`AWS_ACCESS_KEY_ID`と`AWS_SECRET_ACCESS_KEY`から渡す。
#
# R2はAWSのS3ではないので、
# AWSのリージョンやアカウントやメタデータを確かめる処理を飛ばす。
# ロックはR2が対応している条件付き書き込みを使う`use_lockfile`で取る。
terraform {
  backend "s3" {
    bucket = "infra-ncaq-net-terraform-state"
    key    = "infra-ncaq-net/terraform.tfstate"
    region = "auto"
    endpoints = {
      s3 = "https://4b2c1dc7f7d5003cd6376ee9aed1285d.r2.cloudflarestorage.com"
    }
    use_path_style              = true
    use_lockfile                = true
    skip_credentials_validation = true
    skip_region_validation      = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_s3_checksum            = true
  }
}
