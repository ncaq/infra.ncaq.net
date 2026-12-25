# Cloudflare

以下の環境変数を設定してください。

- `CLOUDFLARE_API_TOKEN`

トークンは、
[Cloudflareダッシュボード](https://dash.cloudflare.com/profile/api-tokens)
から作成できます。

ゾーンとアカウントのIDは変数で渡さず、
`cloudflare_zone`と`cloudflare_account`のリソースから参照します。

## Tunnelの認証情報

seminarのcloudflaredは、
Tunnelの認証情報を[dotfiles](https://github.com/ncaq/dotfiles)の`secrets/cloudflare.yaml`の`tunnel_credentials`キーから、
sops-nixで読み込みます。
設定は[nixos/host/seminar/cloudflare-tunnel.nix](https://github.com/ncaq/dotfiles/blob/master/nixos/host/seminar/cloudflare-tunnel.nix)にあります。

Tunnelを作り直した時は、
リポジトリのルートで以下を実行して認証情報を出力します。
平文のファイルには書き出しません。

```zsh
terraform output -raw tunnel_seminar_credentials
```

dotfilesで`sops secrets/cloudflare.yaml`を開き、
出力を`tunnel_credentials`キーの値に入れます。

## stateの履歴を残すWorker

`terraform_state_history.tf`のWorkerは、
`terraform_state_history/index.ts`にTypeScriptで書いています。
WorkersはTypeScriptをそのまま受け付けないので、
`terraform plan`のたびに`external`データソースがNixでビルドしたJavaScriptを受け取ります。
型の誤りがあればplanが止まり、
CIの`nix-fast-build`でも型を検査します。

エディタで型を見るには、
リポジトリのルートで以下を実行して、
ランタイムの型定義の`worker-configuration.d.ts`を作ってください。
`wrangler.json`の`compatibility_date`を変えた時も作り直します。

```zsh
cd cloudflare/terraform_state_history && wrangler types --include-env=false
```

手元で型の検査だけをするには、
リポジトリのルートで以下を実行します。

```zsh
tsc --project cloudflare/terraform_state_history
```
