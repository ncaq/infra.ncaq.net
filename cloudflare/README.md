# Cloudflare

以下の環境変数を設定してください。

- `CLOUDFLARE_API_TOKEN`

トークンは、
[Cloudflareダッシュボード](https://dash.cloudflare.com/profile/api-tokens)
から作成できます。

Terraform変数はプレフィックス`TF_VAR_`を付けた環境変数で渡します。
以下の環境変数を設定してください。

- `TF_VAR_zone_id`
- `TF_VAR_account_id`

これらは、
[Cloudflareダッシュボード](https://dash.cloudflare.com/)
のドメイン概要ページから確認できます。

## 必要な権限

読み取り権限は全てです。

書き込み権限は以下です。

- Account:Access: Organizations, Identity Providers, and Groups
- Account:AI Search
- Account:Cloudflare Pages
- Account:Cloudflare Tunnel
- Account:Email Routing Address
- Account:Notifications
- Zone:Bot Management
- Zone:Cache Rules
- Zone:DNS
- Zone:Dynamic Redirect
- Zone:Email Routing
- Zone:Firewall Services
- Zone:SSL and Certificates
- Zone:Transform Rules
- Zone:Zone
- Zone:Zone WAF
- Zone:zone_settings

## Tunnelの認証情報の転送

リポジトリのルートで以下を実行して、
seminarのCloudflare Tunnelの認証情報ファイルを出力します。

```zsh
terraform output -raw tunnel_seminar_credentials|tee tunnel-seminar.json
```

適切なサーバに転送してください。
