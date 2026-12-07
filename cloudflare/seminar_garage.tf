# garage.ncaq.net
#
# seminarのコンテナで動かしているGarageのS3 API。
# 設定はdotfilesの`nixos/host/seminar/garage.nix`にある。
# インターネットから届いてよいのは、
# niks3がクライアントへ渡すpresigned URLへのアップロードだけ。
# niks3のクライアントはNARもnarinfoもマルチパートの各パートもpresigned URLへのPUTで送り、
# マルチパートの完了や中断はniks3のサーバがseminarの中からgarageへ直接行う。
# read proxyを使っているので読み出しのためのpresigned URLは発行しない。
# Forgejoのgarageへの接続もseminarの中で完結している。
locals {
  # presigned URLでアップロードを受けるバケット。
  # バケット名はdotfilesの`nixos/host/seminar/niks3-{public,private}.nix`と揃える。
  seminar_garage_presigned_buckets = ["niks3-public", "niks3-private"]
  # URLの正規化は`zone.tf`の通りルールの評価にだけ効き、
  # オリジンには元のパスが届くので、正規化の前後の両方でバケットを確かめる。
  # 正規化の後だけだと`/forgejo/../niks3-public/`が、
  # 前だけだと`/niks3-public/../forgejo/`が通る。
  seminar_garage_presigned_bucket_expression = join(" and ", [
    for field in ["http.request.uri.path", "raw.http.request.uri.path"] :
    "(${join(" or ", [for bucket in local.seminar_garage_presigned_buckets : "starts_with(${field}, \"/${bucket}/\")"])})"
  ])

  seminar_garage = {
    # presigned URLの署名だけで認可するので、
    # 署名の無いリクエストと、アクセスキーで署名する`Authorization`の付いたリクエストを拒否する。
    # アクセスキーはseminarの中にしか無いので、インターネットから使われていれば漏れている。
    # ヘッダが切り詰められていると`Authorization`の有無を確かめられないが、
    # そのリクエストは`security.tf`の`suspicious_headers`が先に拒否している。
    firewall_unexpected_request = "not (http.request.method eq \"PUT\" and any(http.request.uri.args.names[*] eq \"X-Amz-Signature\") and not any(lower(http.request.headers.names[*])[*] eq \"authorization\") and ${local.seminar_garage_presigned_bucket_expression})"
    firewall_custom_rules       = []
    cache_rules                 = []
    rate_limit_rules            = []
  }
}
