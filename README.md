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
`cloudflare/terraform_state_history.tf`の仕組みでstateの過去の版を残しています。
stateが書き換わるたびにWorkerがその版を同じバケットの`history/`の下に写し、
新しいものから10個だけを残します。

### 過去の版に戻す

残っている版を一覧します。
キーの末尾はstateが書き込まれた時刻(UTC)です。

```zsh
aws s3 ls --endpoint-url https://4b2c1dc7f7d5003cd6376ee9aed1285d.r2.cloudflarestorage.com --region auto s3://infra-ncaq-net-terraform-state/history/infra-ncaq-net/terraform.tfstate/
```

戻したい版を取り出します。
stateにはシークレットが平文で入っているので、
`.gitignore`で除外される拡張子`.tfstate`で保存します。

```zsh
aws s3 cp --endpoint-url https://4b2c1dc7f7d5003cd6376ee9aed1285d.r2.cloudflarestorage.com --region auto s3://infra-ncaq-net-terraform-state/history/infra-ncaq-net/terraform.tfstate/<時刻>.tfstate restore.tfstate
```

`terraform state push`は今のstateより`serial`が小さいstateを拒否するので、
今の`serial`より大きくしてから書き戻します。

```zsh
jq --argjson serial "$(terraform state pull|jq .serial)" '.serial = $serial + 1' restore.tfstate > restore-push.tfstate
terraform state push restore-push.tfstate
terraform plan
```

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
