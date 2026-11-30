# オーガニゼーションに1つだけある組み込みのデフォルト通知グループ。
# 監視ルールやサービスを指定しなくても全てのアラートを受け取るので、
# 実際にアラートを届けているのはこのグループ。
# Mackerelは新しく作ったチャンネルを自動的にここへ入れるが、
# プロバイダのv0.10.0以降は`mackerel_channel`で作ったチャンネルを入れなくなったので、
# 含めるチャンネルはここで明示する。
# https://mackerel.io/ja/docs/entry/howto/alerts
# https://github.com/mackerelio-labs/terraform-provider-mackerel/pull/359
#
# Mackerel側が作るグループなので、
# プロバイダはcreateで既存のグループを更新し、destroyでは何もしない。
resource "mackerel_default_notification_group" "default" {
  notification_level           = "all"
  child_notification_group_ids = []
  child_channel_ids            = [mackerel_channel.slack.id]
}
