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

## Terraformの頻出コマンド

### ログイン

```zsh
terraform login
```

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
