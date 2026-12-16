# stalwart-mcp.ncaq.net
#
# ThundermailをJMAPで操作するMCPサーバ。
# 設定はdotfilesの`nixos/host/seminar/stalwart-mcp.nix`にある。
# Claude.aiのカスタムコネクタからAPIキーの方式で使い、
# Claudeが`Authorization: Bearer <JWT>`を毎回送る。
# 防御の本体はstalwart-mcpのJWTの検証で、ここのルールは補助。
locals {
  # Anthropicの出口のアドレス。
  # https://platform.claude.com/docs/en/api/ip-addresses
  # コネクタの送信元は`160.79.104.0/21`か`153.61.216.0/21`で、
  # 後者は`153.61.208.0/20`に含まれる。
  # IPv6の出口は無い。
  # 予告無しには変えないとされているが、予告の期間は書かれていない。
  # 変わるとコネクタが403で止まるので、その時はここを直す。
  # 全ての利用者で共有のアドレスなので、許可しても「Claudeを使う人なら誰でも」になる。
  seminar_stalwart_mcp_anthropic_egress = [
    "153.61.208.0/20",
    "160.79.104.0/21",
  ]

  seminar_stalwart_mcp = {
    # Streamable HTTPは`/mcp`へのPOSTで呼び出し、GETでSSEを開き、DELETEでセッションを閉じる。
    # 他のパスは提供していない。
    # 認証はstalwart-mcpのJWTだけなので、
    # `Bearer eyJ`で始まらない`Authorization`と、`Authorization`の無いリクエストはエッジで落とす。
    # JWTはヘッダが`{"`で始まるのでbase64urlでは`eyJ`で始まる。
    # 検査するのは先頭の`Authorization`だけで、
    # `Authorization`が2つ以上あるリクエストとヘッダが切り詰められたリクエストは、
    # `security.tf`の`suspicious_headers`が先に拒否している。
    firewall_unexpected_request = "not ip.src in {${join(" ", local.seminar_stalwart_mcp_anthropic_egress)}} or not http.request.method in {\"GET\" \"POST\" \"DELETE\"} or not starts_with(http.request.uri.path, \"/mcp\") or not any(lower(http.request.headers.names[*])[*] eq \"authorization\") or not starts_with(http.request.headers[\"authorization\"][0], \"Bearer eyJ\")"
    firewall_custom_rules       = []
    cache_rules                 = []
    rate_limit_rules            = []
  }
}
