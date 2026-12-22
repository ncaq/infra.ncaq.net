# niks3-public.ncaq.netとniks3-private.ncaq.net
#
# Nixのバイナリキャッシュのniks3の各インスタンス。
# 設定はdotfilesの`nixos/host/seminar/niks3.nix`にあり、
# どちらも同じ定義から作っている。
# ここでもインスタンスの間で分けるのは権限に関わるものだけにする。
#
# - niks3-public: publicリポジトリの成果物を置く。読み出しは匿名
# - niks3-private: privateリポジトリの成果物を置く。読み出しにも認証が要る
#
# どちらもインターネットからの書き込みは、
# GitHub ActionsのOIDCのJWTだけを通す。
# 全権限を持つ静的なAPIトークンは、
# 漏れてもtailnetの中からしか使えないようにここで拒否する。
# tailnetの端末はTailscale Service経由の別の入口を使う(`tailscale/service.tf`)。
locals {
  seminar_niks3_has_authorization = "any(lower(http.request.headers.names[*])[*] eq \"authorization\")"

  # どのインスタンスでも正規の利用では送られてこないリクエスト。
  # niks3はNixの読み出しにGETとHEADを、pushのAPIにPOSTを使う。
  # DELETEのAPIと`/api/gc/`は管理用で、
  # GCはseminarのコンテナの中からlocalhostへ繋いで行うのでインターネットからは要らない。
  # `/metrics`は認証無しで内部の状態を返すので出さない。
  #
  # `Authorization`は以下の2つの形だけを通す許可リストにして、
  # 静的なAPIトークンを拒否する。
  # 大文字小文字や空白を変えた形も通さない。
  # JWTはヘッダが`{"`で始まるのでbase64urlでは`eyJ`で始まる。
  # - `Bearer eyJ`: niks3のクライアントのpush
  # - `Basic bml4OmV5S`: Nixがnetrcから送るBasic認証で、`nix:eyJ`をbase64にした先頭。
  #   niks3-privateを読む`ncaq/nix-composite-action`の`oidc-netrc`が使う。
  #   netrcの`login`を`nix`にすることを前提にしている。
  #   9文字目の`S`はパスワードの3文字目の上位6bitしか表さないので、
  #   実際には`nix:ey[H-K]`を通す。
  #   JWTの4文字目は発行元で変わるので、接頭辞はこれ以上伸ばさない。
  # 静的トークンが`ey`で始まるとすり抜けるので、
  # 作り直す時は先頭が`ey`でないことを確かめる。
  # 検査するのは先頭の`Authorization`だけで、
  # `Authorization`が2つ以上あるリクエストとヘッダが切り詰められたリクエストは、
  # `security.tf`の`suspicious_headers`が先に拒否している。
  seminar_niks3_unexpected_request = join(" or ", [
    "not http.request.method in {\"GET\" \"HEAD\" \"POST\"}",
    "http.request.uri.path eq \"/metrics\"",
    "starts_with(http.request.uri.path, \"/api/gc/\")",
    "(${local.seminar_niks3_has_authorization} and not starts_with(http.request.headers[\"authorization\"][0], \"Bearer eyJ\") and not starts_with(http.request.headers[\"authorization\"][0], \"Basic bml4OmV5S\"))",
  ])

  # niks3-privateで`Authorization`無しで通すパス。
  # - `/api/cache-config`: `Mic92/niks3-action`と、
  #   `ncaq/nix-composite-action`の`oidc-netrc`と`oidc-token-file`が、
  #   OIDCのaudienceとsubstituterのURLを認証無しで取得する。
  # - `/nix-cache-info`: `oidc-netrc`が既定の`mode: auto`で、
  #   認証無しで読んで401が返った時だけnetrcを書く。
  #   WAFで拒否すると403になり、netrcを書かずにキャッシュを読まないまま進んでしまう。
  #   niks3は認証の無い読み出しに401を返すので、通しても中身は読まれない。
  # - `/api/cache-stats`, `/health`, `/healthz`, `/readyz`:
  #   今の利用者は使っていないが、niks3が認証無しで答えているものなので塞がない。
  # niks3のGoの`ServeMux`はGETのパターンにHEADも割り当てるので、HEADも通す。
  seminar_niks3_private_anonymous_paths = [
    "/api/cache-config",
    "/api/cache-stats",
    "/health",
    "/healthz",
    "/nix-cache-info",
    "/readyz",
  ]

  seminar_niks3_public = {
    # POSTのAPIは全て書き込みの権限が要るので、`Authorization`の無いPOSTは正規の利用では来ない。
    firewall_unexpected_request = "${local.seminar_niks3_unexpected_request} or (http.request.method eq \"POST\" and not ${local.seminar_niks3_has_authorization})"
    firewall_custom_rules       = []
    cache_rules = [
      # NARは、
      # 匿名で読めてファイルハッシュが名前なので内容が変わらない。
      # `.nar.zst`の`zst`は既定でキャッシュ対象の拡張子だが、
      # niks3が`Cache-Control`を付けないので既定では2時間しかエッジに残らない。
      # 成功した応答だけを長く残して、自宅の回線の上りを使う回数を減らす。
      # 404などは既定の短いTTLに任せる。
      # 512MBを超えるNARはプランの上限でキャッシュされずオリジンに届く。
      # narinfoなどの他のパスは内容が変わりうるので対象にしない。
      {
        ref         = "niks3_public_nar_cache"
        description = "niks3-public.ncaq.netのNARを長くキャッシュする"
        expression  = "starts_with(http.request.uri.path, \"/nar/\")"
        action      = "set_cache_settings"
        action_parameters = {
          cache = true
          edge_ttl = {
            mode = "respect_origin"
            status_code_ttl = [
              {
                status_code_range = {
                  from = 200
                  to   = 299
                }
                value = 31536000
              },
            ]
          }
        }
        enabled = true
      },
    ]
    rate_limit_rules = []
  }

  seminar_niks3_private = {
    # 読み出しにも認証が要るので、
    # `Authorization`の無いリクエストは公開の情報を読むGETとHEADだけを通す。
    # 書き込みのPOSTもこれで`Authorization`を要求する。
    firewall_unexpected_request = "${local.seminar_niks3_unexpected_request} or (not ${local.seminar_niks3_has_authorization} and not (http.request.method in {\"GET\" \"HEAD\"} and http.request.uri.path in {${join(" ", [for path in local.seminar_niks3_private_anonymous_paths : "\"${path}\""])}}))"
    firewall_custom_rules       = []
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
