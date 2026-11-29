# Mackerel

以下の環境変数を設定してください。

- `MACKEREL_API_KEY`

APIキーは、
[Mackerelダッシュボード](https://mackerel.io/my?tab=apikeys)
から作成できます。

デバッグ用に使うmkrコマンドが利用する環境変数名は以下の名前になります。

- `MACKEREL_APIKEY`

アンダースコアの有無が異なります。
同じ値で大丈夫です。

Webhook通知の転送先URLはTerraform変数として管理します。
以下の環境変数を設定してください。

- `TF_VAR_mackerel_slack_url`
