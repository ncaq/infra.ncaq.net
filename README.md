# ncaq Infrastructure as Code

このリポジトリはncaqが管理するインフラストラクチャをTerraformで管理するための設定です。

## 環境変数の定義

`.sops.env`に暗号化してコミットしてあります。
direnvによって自動的に読み込まれるようになっています。

編集コマンドは以下の通りです。

```zsh
sops .sops.env
```

暗号化に使う鍵は`.sops.yaml`で指定しています。

## stateの置き場所

stateはCloudflare R2のバケット`infra-ncaq-net-terraform-state`に置いています。
バケットは`cloudflare/terraform_state.tf`で管理しています。

backendの認証には、
このバケットだけに絞ったObject Read & WriteのR2トークンを使います。
`.sops.env`の`AWS_ACCESS_KEY_ID`と`AWS_SECRET_ACCESS_KEY`がそれです。
トークンの値はstateに残るので、
トークンはTerraformで管理せずダッシュボードで作っています。

R2はS3のバージョニングに対応していないので、
stateの過去の版は残りません。
大きな変更の前には`terraform state pull`で手元にバックアップを取ってください。

## Terraformの頻出コマンド

### セットアップ

プロバイダーの更新などの必要に応じてinitします。

```zsh
terraform init
```

### 変更の確認

```zsh
terraform plan
```

### 変更の適用

```zsh
terraform apply
```

### 状態の確認

```zsh
terraform state list
terraform state show <resource_name>
```
