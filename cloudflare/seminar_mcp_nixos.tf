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
    firewall_custom_rules       = []
    cache_rules                 = []
    rate_limit_rules = [
      # 裏側が小さいので、雑な大量リクエストで簡単に詰まる。
      # MCPクライアントは1セッションでもinitializeとtools/listと複数のtool呼び出しを連続で送り、
      # 同じNATの裏で複数のエージェントが並行して使うこともあるため、閾値は緩めにしてある。
      # 正規の利用で10秒に100回を超えることはまず無い一方、floodはこれで十分に止まる。
      {
        ref         = "mcp_nixos"
        description = "mcp-nixos.ncaq.net flood protection"
        expression  = null
        action      = "block"
        enabled     = true
        ratelimit = {
          # Freeプランで指定可能な特性はこの組み合わせのみ。
          # cf.colo.idはデータセンター毎にカウンタを持つためのもので、expressionには使わない。
          characteristics     = ["cf.colo.id", "ip.src"]
          period              = 10
          requests_per_period = 100
          mitigation_timeout  = 10
        }
      },
    ]
  }
}
