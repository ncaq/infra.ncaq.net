# Cloudflare

以下の環境変数を設定してください。

- `CLOUDFLARE_API_TOKEN`

トークンは、
[Cloudflareダッシュボード](https://dash.cloudflare.com/profile/api-tokens)
から作成できます。

ゾーンとアカウントのIDは変数で渡さず、
`cloudflare_zone`と`cloudflare_account`のリソースから参照します。

## Tunnelの認証情報の転送

リポジトリのルートで以下を実行して、
seminarのCloudflare Tunnelの認証情報ファイルを出力します。

```zsh
terraform output -raw tunnel_seminar_credentials|tee tunnel-seminar.json
```

適切なサーバに転送してください。
