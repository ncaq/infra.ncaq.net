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
    rate_limit_rules = []
  }
}
