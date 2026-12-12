# Tailscale

以下の環境変数を設定してください。

- `TAILSCALE_OAUTH_CLIENT_ID`
- `TAILSCALE_OAUTH_CLIENT_SECRET`

これらは、
[Trust credentials - Tailscale](https://login.tailscale.com/admin/settings/trust-credentials)
の画面でOAuthクライアントを作成して取得できます。

## OAuthクライアントをTerraformで管理しない理由

Tailscaleプロバイダには`tailscale_oauth_client`リソースがあり、
OAuthクライアント自体をTerraformで作ることもできますが、
このリポジトリではあえて手作業で作成します。

- Terraformが認証に使う資格情報をTerraform自身に管理させると、
  作り直すたびにapplyの途中で`.sops.env`を手で差し替える工程が挟まり、
  結局IaCだけでは完結しません
- クライアントシークレットが`key`属性としてstateに平文で書かれます。
  stateはTerraform Cloudに置いているため、
  sopsで管理しているシークレットの置き場が1つ増えてしまいます

Terraform Cloudのワークスペースは実行モードがlocalで、
stateの保管だけに使っています。
Terraformの実行もシークレットの読み込みも手元で行うため、
OAuthクライアントを作り直した時に差し替えるのは`.sops.env`だけです。

## タグ

`devices:core`スコープを付与するOAuthクライアントにはタグが必須です。
タグ付きのクライアントは、
自分のタグが`tagOwners`で所有しているタグしか端末に付与できません。

このクライアントには`tag:server`を付与します。
`tailscale/access-policy.tf`の`tagOwners`では、
`tag:server`が自分自身とServiceホスト用の各タグを所有するように書いてあり、
これによってTerraformから`tailscale_device_tags`で各タグを付与できます。

## 端末の追加

tailnet設定で端末承認を有効にしているため、
新しい端末はログインしただけではtailnetに参加できません。
`tailscale/device.tf`の`local.device`にMagicDNS名を追加してapplyすると、
`tailscale_device_authorization`によって承認されます。
