# `terraform_state.tf`のバケットに置いたstateの過去の版を残す仕組み。
#
# HCP Terraformはstateの版を全て残していたが、
# R2はS3のバージョニングに対応していないので、移した時にこの機能が失われた。
# R2のライフサイクルルールも条件は経過日数か日付だけで、世代の数では消せない。
# https://developers.cloudflare.com/r2/api/s3/api/
# https://developers.cloudflare.com/r2/buckets/object-lifecycles/
#
# そこでstateの書き込みをR2のイベント通知でQueueに送り、
# コンシューマのWorkerが書き込まれた版を`history/<stateのキー>/`の下に写して、
# 新しいものから`local.terraform_state_history_limit`個だけを残す。
# Workerのソースは`terraform_state_history/`のTypeScript。
# backendが書くキーには手を加えないので、
# この仕組みが止まってもstateの読み書きとロックには影響しない。
#
# Queueのメッセージは無料プランでは24時間で消え、
# 再送を使い切ったメッセージも消えるので、その版は履歴に残らない。
# 失敗はWorkerのログに出る。

locals {
  # 残すstateの版の数。
  # applyが長いとTerraformは20秒ごとに途中のstateも書くので、
  # その分も1つの版として数える。
  terraform_state_history_limit = 10

  # Workerの型定義を作る`wrangler types`と同じ日付をデプロイにも使う。
  terraform_state_history_compatibility_date = jsondecode(
    file("${path.module}/terraform_state_history/wrangler.json")
  ).compatibility_date
}

# WorkersはTypeScriptをそのまま受け付けないので、
# `pkgs/terraform-state-history-worker.nix`で型を検査してJavaScriptにしたものを受け取る。
# planのたびにNixがビルドするので、デプロイするものはいつも今のソースから作られ、
# 型の誤りがあればplanが止まる。
# flakeはgitが追跡していないファイルを読まないので、ソースのファイルを足したら`git add`する。
data "external" "terraform_state_history_worker" {
  program     = ["nix", "run", "--accept-flake-config", ".#terraform-state-history-worker-external"]
  working_dir = path.root
}

resource "cloudflare_queue" "terraform_state_history" {
  account_id = cloudflare_account.ncaq.id
  queue_name = "terraform-state-history"
}

# stateの本体が書かれた時だけ通知する。
# prefixでbackendの`key`の置き場所に絞り、
# suffixでロックの`.tflock`を外す。
# 履歴は`history/`の下に置くのでこのprefixに当たらず、
# Workerの書き込みがまた通知を生むことは無い。
resource "cloudflare_r2_bucket_event_notification" "terraform_state_history" {
  account_id  = cloudflare_account.ncaq.id
  bucket_name = cloudflare_r2_bucket.terraform_state.name
  queue_id    = cloudflare_queue.terraform_state_history.queue_id
  rules = [
    {
      description = "Terraformのstateの版を履歴に写す"
      actions     = ["PutObject", "CopyObject", "CompleteMultipartUpload"]
      prefix      = "infra-ncaq-net/"
      suffix      = ".tfstate"
    },
  ]

  # 通知先のQueueにはコンシューマが要る。
  depends_on = [cloudflare_queue_consumer.terraform_state_history]
}

# Queueから呼ばれるだけなので、workers.devのURLは要らない。
resource "cloudflare_worker" "terraform_state_history" {
  account_id = cloudflare_account.ncaq.id
  name       = "terraform-state-history"

  subdomain = {
    enabled          = false
    previews_enabled = false
  }

  # 履歴に写せなかったことに気付けるようにログを残す。
  observability = {
    enabled = true
  }
}

# ビルドしたJavaScriptが変わると`content_sha256`が変わり、新しい版に置き換わる。
# 中身で比べるので、nixpkgsの更新でビルドの結果の置き場所だけが変わっても差分は出ない。
resource "cloudflare_worker_version" "terraform_state_history" {
  account_id         = cloudflare_account.ncaq.id
  worker_id          = cloudflare_worker.terraform_state_history.id
  compatibility_date = local.terraform_state_history_compatibility_date
  main_module        = "index.js"
  modules = [
    {
      name           = "index.js"
      content_type   = "application/javascript+module"
      content_base64 = base64encode(data.external.terraform_state_history_worker.result.content)
    },
  ]
  bindings = [
    {
      name        = "STATE_BUCKET"
      type        = "r2_bucket"
      bucket_name = cloudflare_r2_bucket.terraform_state.name
    },
    {
      name = "HISTORY_LIMIT"
      type = "plain_text"
      text = tostring(local.terraform_state_history_limit)
    },
  ]
}

resource "cloudflare_workers_deployment" "terraform_state_history" {
  account_id  = cloudflare_account.ncaq.id
  script_name = cloudflare_worker.terraform_state_history.name
  strategy    = "percentage"
  versions = [
    {
      version_id = cloudflare_worker_version.terraform_state_history.id
      percentage = 100
    },
  ]
}

resource "cloudflare_queue_consumer" "terraform_state_history" {
  account_id  = cloudflare_account.ncaq.id
  queue_id    = cloudflare_queue.terraform_state_history.queue_id
  type        = "worker"
  script_name = cloudflare_worker.terraform_state_history.name

  # コンシューマにするWorkerはデプロイされている必要がある。
  depends_on = [cloudflare_workers_deployment.terraform_state_history]
}
