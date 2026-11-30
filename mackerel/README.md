# Mackerel

以下の環境変数を設定してください。

- `MACKEREL_APIKEY`

APIキーは、
[Mackerelダッシュボード](https://mackerel.io/my?tab=apikeys)
から作成できます。

Terraformのプロバイダとデバッグ用に使うmkrコマンドの両方がこの変数を読みます。
プロバイダは`MACKEREL_API_KEY`も読みますが、
`MACKEREL_APIKEY`が設定されているとそちらが優先されます。
2つが食い違って混乱しないよう、
`MACKEREL_APIKEY`だけを設定します。

Webhook通知の転送先URLはTerraform変数として管理します。
以下の環境変数を設定してください。

- `TF_VAR_mackerel_slack_url`
