# niks3-public.ncaq.net
#
# publicリポジトリの成果物を置くNixのバイナリキャッシュ。
# 設定はdotfilesの`nixos/host/seminar/niks3-public.nix`にある。
# 読み出しは匿名で、書き込みはGitHub ActionsのOIDCのJWTか静的なAPIトークンで行う。
# 静的なAPIトークンは手元の端末からpushする`niks3-push-ncaq-public`が、
# インターネット経由で使っている。
locals {
  seminar_niks3_public = {
    # niks3はNixの読み出しにGETとHEADを、pushのAPIにPOSTを使う。
    # DELETEのAPIと`/api/gc/`は管理用で、
    # GCはseminarのコンテナの中からlocalhostへ繋いで行うのでインターネットからは要らない。
    # `/metrics`は認証無しで内部の状態を返すので出さない。
    # POSTのAPIは全て書き込みの権限が要るので、`Authorization`の無いPOSTは正規の利用では来ない。
    firewall_unexpected_request = "not http.request.method in {\"GET\" \"HEAD\" \"POST\"} or http.request.uri.path eq \"/metrics\" or starts_with(http.request.uri.path, \"/api/gc/\") or (http.request.method eq \"POST\" and not any(lower(http.request.headers.names[*])[*] eq \"authorization\"))"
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
}
