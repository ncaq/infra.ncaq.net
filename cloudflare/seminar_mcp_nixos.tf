# mcp-nixos.ncaq.net
#
# 認証無しで公開している読み取り専用のMCPサーバ。
# 設定はdotfilesの`nixos/host/seminar/mcp-nixos.nix`にある。
# 裏側はメモリ640MBのmicroVM1台で、
# 前段のCaddyが`/mcp`をmcp-nixosへ転送し、他のパスではfaviconとトップページを返す。
locals {
  seminar_mcp_nixos = {
    # MCPのStreamable HTTPは`/mcp`へのPOSTで呼び出し、
    # GETでSSEを開き、DELETEでセッションを閉じる。
    # 他のパスはfaviconとトップページを返す静的なファイルだけ。
    # ブラウザで動くMCPクライアントのCORSのpreflightのためにOPTIONSも通す。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\" \"POST\" \"DELETE\" \"OPTIONS\"} or (http.request.method in {\"POST\" \"DELETE\"} and not starts_with(http.request.uri.path, \"/mcp\"))"
    cache_rules                 = []
    # 裏側が小さいので大量のリクエストで詰まるが、
    # Freeプランで1つだけのルールは`seminar_home_assistant.tf`のログインの保護に使う。
    # ここが詰まっても失うのは読み取り専用のサーバの応答だけで、
    # microVMの資源の上限と帯域制限で他のサービスへの影響は抑えられる。
    rate_limit_rules = []
  }
}
