# home-assistant.ncaq.net
#
# 自宅の機器を操作するHome Assistant。
# 設定はdotfilesの`nixos/host/seminar/home-assistant`にある。
# 端末のブラウザとアプリに加えて、
# Claude.aiのコネクタが`/api/mcp`へ、連携先のクラウドのサービスがwebhookへ繋いでくる。
# 接続元のアドレスでは絞れないので、
# 防御の本体はHome Assistantのパスワードとワンタイムパスワードでの認証になる。
# Claude.aiのコネクタもOAuthで同じ認証を通る。
locals {
  seminar_home_assistant = {
    # Home AssistantのAPIはPATCHを使わない。
    # PUTはwebhookが受け付ける。
    #
    # 初期設定のAPIは、利用者が居ない間は認証無しで最初の管理者を作れる。
    # Home Assistantの側でも閉じているが、状態を作り直した時に備えてここでも拒否する。
    # 初期設定が済んでいるかを読むだけのGETは、画面とアプリが使うので通す。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\" \"POST\" \"PUT\" \"DELETE\" \"OPTIONS\"} or (starts_with(http.request.uri.path, \"/api/onboarding\") and not http.request.method in {\"GET\" \"HEAD\"})"
    cache_rules = [
      # 録画や音声のような認証の要るファイルを、
      # クエリに期限付きの署名を入れたURLで`Authorization`無しに配り、`Cache-Control`は付けない。
      # 既定では拡張子で判断してエッジのキャッシュに載り、
      # 署名の期限が切れた後も同じURLでエッジから読めてしまう。
      {
        ref         = "home_assistant_bypass_cache"
        description = "home-assistant.ncaq.netはキャッシュしない"
        expression  = null
        action      = "set_cache_settings"
        action_parameters = {
          cache = false
        }
      },
    ]
    rate_limit_rules = [
      # パスワードとワンタイムパスワードの総当たりを抑える。
      # Home Assistantが数える失敗の回数はログインのフローごとで、
      # 新しいフローを作ればいくらでもやり直せる。
      # 普段のログインは、フローを作る要求も含めて3回ほどで終わるので、
      # 何度か打ち間違えても届かない回数にする。
      #
      # Home Assistantの側でIPアドレスを拒否する機能は使わない。
      # トークンの無い要求も失敗に数えるので、
      # Claude.aiの全ての利用者で共有しているアドレスが、他人のせいで拒否されうる。
      # Claude.aiのサーバはここに繋いでこないので、この制限には巻き込まれない。
      {
        ref         = "home_assistant_login"
        description = "home-assistant.ncaq.netのログインの総当たりを抑える"
        expression  = "http.request.uri.path contains \"/auth/login_flow\""
        action      = "block"
        ratelimit = {
          # Freeプランで指定可能な特性はこの組み合わせのみ。
          # `cf.colo.id`はデータセンター毎にカウンタを持つためのもので、`expression`には使わない。
          characteristics     = ["cf.colo.id", "ip.src"]
          period              = 10
          requests_per_period = 8
          mitigation_timeout  = 10
        }
      },
    ]
  }
}
