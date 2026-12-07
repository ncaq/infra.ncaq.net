# niks3-private.ncaq.net
#
# privateリポジトリの成果物を置くNixのバイナリキャッシュ。
# 設定はdotfilesの`nixos/host/seminar/niks3-private.nix`にある。
# Tunnel経由の入口は、privateリポジトリのGitHub ActionsがOIDCのJWTで読み書きするためのもの。
# tailnetの端末はTailscale経由の別の入口を使う。
# 読み出しにも書き込みにも認証が要る。
locals {
  # `Authorization`無しで通すパス。
  # - `/api/cache-config`: `Mic92/niks3-action`と、
  #   `ncaq/nix-composite-action`の`oidc-netrc`と`oidc-token-file`が、
  #   OIDCのaudienceとsubstituterのURLを認証無しで取得する。
  # - `/nix-cache-info`: `oidc-netrc`が既定の`mode: auto`で、
  #   認証無しで読んで401が返った時だけnetrcを書く。
  #   WAFで拒否すると403になり、netrcを書かずにキャッシュを読まないまま進んでしまう。
  #   niks3は認証の無い読み出しに401を返すので、通しても中身は読まれない。
  # - `/api/cache-stats`, `/health`, `/healthz`, `/readyz`:
  #   今の利用者は使っていないが、niks3が認証無しで答えているものなので塞がない。
  #   `/metrics`も認証無しで答えるが、`firewall_unexpected_request`で拒否している。
  # niks3のGoの`ServeMux`はGETのパターンにHEADも割り当てるので、HEADも通す。
  seminar_niks3_private_anonymous_paths = [
    "/api/cache-config",
    "/api/cache-stats",
    "/health",
    "/healthz",
    "/nix-cache-info",
    "/readyz",
  ]

  seminar_niks3_private = {
    # niks3はNixの読み出しにGETとHEADを、pushのAPIにPOSTを使う。
    # DELETEのAPIと`/api/gc/`は管理用で、
    # GCはseminarのコンテナの中からlocalhostへ繋いで行うのでインターネットからは要らない。
    # `/metrics`は認証無しで内部の状態を返すので出さない。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\" \"POST\"} or http.request.uri.path eq \"/metrics\" or starts_with(http.request.uri.path, \"/api/gc/\")"
    firewall_custom_rules = [
      # niks3の静的なAPIトークンは全権限を持ち、
      # tailnetの全ての端末に置いているので、
      # 漏れてもtailnetの中からしか使えないようにここで拒否する。
      # JWTはヘッダが`{"`で始まるのでbase64urlでは`eyJ`で始まる。
      # 以下の2つの形だけを通す許可リストにして、
      # 大文字小文字や空白を変えた形も通さない。
      # - `Bearer eyJ`: niks3のクライアントのpush
      # - `Basic bml4OmV5S`: Nixがnetrcから送るBasic認証で、`nix:eyJ`をbase64にした先頭。
      #   netrcの`login`を`nix`にすることを前提にしている。
      #   9文字目の`S`はパスワードの3文字目の上位6bitしか表さないので、
      #   実際には`nix:ey[H-K]`を通す。
      #   JWTの4文字目は発行元で変わるので、接頭辞はこれ以上伸ばさない。
      # 静的トークンが`ey`で始まるとすり抜けるので、
      # 作り直す時は先頭が`ey`でないことを確かめる。
      # `Authorization`の無いリクエストは、
      # 上の`seminar_niks3_private_anonymous_paths`へのGETとHEADだけを通す。
      # 検査するのは先頭の`Authorization`だけで、
      # `Authorization`が2つ以上あるリクエストとヘッダが切り詰められたリクエストは、
      # `security.tf`の`suspicious_headers`が先に拒否している。
      {
        ref         = "niks3_private_jwt_only"
        description = "niks3-private.ncaq.netへはJWTの認証情報だけを通し、認証無しでは公開の情報だけを読ませる"
        expression  = "(any(lower(http.request.headers.names[*])[*] eq \"authorization\") and not starts_with(http.request.headers[\"authorization\"][0], \"Bearer eyJ\") and not starts_with(http.request.headers[\"authorization\"][0], \"Basic bml4OmV5S\")) or (not any(lower(http.request.headers.names[*])[*] eq \"authorization\") and not (http.request.method in {\"GET\" \"HEAD\"} and http.request.uri.path in {${join(" ", [for path in local.seminar_niks3_private_anonymous_paths : "\"${path}\""])}}))"
        action      = "block"
        enabled     = true
      },
    ]
    cache_rules = [
      # privateリポジトリの成果物を認証付きで配るので、
      # エッジのキャッシュに載せない。
      # キャッシュキーはリクエストの認証を区別しないので、
      # 一度保存されると認証の無いGETにもエッジから返ってしまう。
      # 今はniks3が`Cache-Control`を付けず、
      # Cloudflareも`Authorization`の付いたリクエストへの応答を保存しないので載らないが、
      # オリジンの実装やCloudflareの既定に頼らずに防ぐ。
      {
        ref         = "niks3_private_bypass_cache"
        description = "niks3-private.ncaq.netはキャッシュしない"
        expression  = null
        action      = "set_cache_settings"
        action_parameters = {
          cache = false
        }
        enabled = true
      },
    ]
    rate_limit_rules = []
  }
}
