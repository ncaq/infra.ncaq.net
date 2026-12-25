# Search for Agentsのための設定。
# https://developers.cloudflare.com/ai-search/how-to/search-for-agents/
#
# 機能自体のオンオフは`zone_settings.tf`の`search_for_agents`で管理する。
# オンにすると`search-for-agents-<ZONE_ID>`というインスタンスが自動作成され、
# ゾーンの各ホストの`/.well-known/search`はそのインスタンスが受ける。

# アカウントの既定のAI Gateway。
# 下のAI Searchのインスタンスが`ai_gateway_id`でこれを参照している。
resource "cloudflare_ai_gateway" "default" {
  account_id = cloudflare_account.ncaq.id
  id         = "default"

  # Gatewayへのリクエストに認証を要求する。
  authentication = true

  cache_invalidate_on_update = false
  cache_ttl                  = 0
  collect_logs               = true

  # レート制限は無効で、APIは両方ともnullを返す。
  # providerはこの2つを必須としていてnullを書けないので、
  # 仮の値を書いて差分を無視する。
  rate_limiting_interval = 0
  rate_limiting_limit    = 0
  lifecycle {
    ignore_changes = [rate_limiting_interval, rate_limiting_limit]
  }
}

# Search for Agentsはdefaultのnamespaceを要求する。
#
# namespace単位の公開エンドポイントで、
# アカウントのAI Searchのインスタンスをまとめて1つのURLから検索できるようにする。
# https://developers.cloudflare.com/ai-search/configuration/retrieval/public-endpoint/namespace/
#
# 既定のホスト名は`<public_endpoint_id>.search.ai.cloudflare.com`で、
# `custom_domains`に書いたホスト名でも応答する。
# 認証は無いので、URLを知っていれば誰でもインデックスの中身を検索できる。
resource "cloudflare_ai_search_namespace" "default" {
  account_id = cloudflare_account.ncaq.id
  name       = "default"

  # APIはこのオブジェクトを更新のたびに丸ごと置き換え、送らなかった項目は既定値に戻す。
  public_endpoint_params = {
    enabled = true

    # 検索の対象にするインスタンスの許可リストで、上限は10個。
    # 空だと全てのリクエストが404になる。
    # インスタンスを足した時はここにも足す。
    instances_allowed = [cloudflare_ai_search_instance.search_for_agents.id]

    # 1つのnamespaceに付けられるカスタムドメインは1つだけ。
    # 省略するとAPI側に残っている値を消す差分が出る。
    custom_domains = ["search-for-agents.${cloudflare_zone.ncaq_net.name}"]

    # `/chat/completions`の回答の生成はAI Searchの料金に含まれず、
    # アカウントやAI Gatewayでの利用として別に扱われる。
    # https://developers.cloudflare.com/changelog/post/2026-10-01-ai-search-generally-available/
    # 認証の無い公開エンドポイントでその利用を他人にさせないように無効にする。
    # `/search`と`/mcp`は既定のまま有効。
    chat_completions_endpoint = {
      disabled = true
    }

    # MCPの`search`ツールの説明で、エージェントがこのツールを使うかどうかの判断材料になる。
    # 今のインデックスは`www.ncaq.net`だけだが、
    # 今後サブドメインを足しても書き直さずに済むように、ncaq.net全体の説明にしておく。
    mcp = {
      description = join(" ", [
        "Search ncaq's personal websites on ncaq.net and its subdomains.",
        "Content is mostly in Japanese and covers a wide range of ncaq's interests, not only technology.",
        "Returns matching excerpts with each page's URL and title.",
      ])
    }

    # このnamespaceで有効な全てのエンドポイントの合計に掛かる。
    # 省略するとAPI側に残っている値を消す差分が出る。
    rate_limit = {
      requests  = 100
      period_ms = 60000
      technique = "sliding"
    }
  }
}

# namespaceの公開エンドポイントのカスタムドメイン。
# AI Searchは要求されたホスト名で振り分けるので、CNAMEは既定のホスト名へ向ける。
# proxiedにしておくと、このゾーンのWAFなどを手前に挟める。
# https://developers.cloudflare.com/ai-search/configuration/retrieval/public-endpoint/custom-domains/
resource "cloudflare_dns_record" "ai_search_public_endpoint" {
  zone_id = cloudflare_zone.ncaq_net.id
  name    = one(cloudflare_ai_search_namespace.default.public_endpoint_params.custom_domains)
  type    = "CNAME"
  content = "${cloudflare_ai_search_namespace.default.public_endpoint_id}.search.ai.cloudflare.com"
  proxied = true
  ttl     = 1
}

# Search for Agentsをオンにした時に自動作成されたインスタンス。
# データソースはncaq.netだが、リンクを辿ってwww.ncaq.netのページをクロールする。
#
# ゾーンとの紐付けはAPI上の`metadata.search_for_agents`に入っている。
# プロバイダの`metadata`にはこの項目が無いので、ここには書けない。
#
# このリソースに変更をapplyすると、空の`metadata`が送られて紐付けが消える。
# 消えると`/.well-known/search`が503の`Search is being configured`を返すようになる。
# その時はAPIでインスタンスの現在の設定を取得し、以下を足してPUTで書き戻す。
#
#   "metadata": {
#     "search_for_agents": {
#       "zone_id": "<ZONE_ID>",
#       "zone_name": "ncaq.net",
#       "hostname": "ncaq.net"
#     }
#   }
#
# PATCHはnamespaceの移動専用なので使えない。
# 書き戻した後は、以下でインスタンスが引けることを確かめる。
# GET /accounts/<ACCOUNT_ID>/ai-search/namespaces/default/instances?hostname=ncaq.net
resource "cloudflare_ai_search_instance" "search_for_agents" {
  account_id = cloudflare_account.ncaq.id
  # namespaceの`instances_allowed`がこのインスタンスを参照するので、
  # こちらからnamespaceを参照すると循環参照になる。
  # インスタンスを作ってから許可リストに入れる順序を守るために、こちらは名前を直接書く。
  namespace = "default"
  id        = "search-for-agents-${cloudflare_zone.ncaq_net.id}"

  source = "https://ncaq.net"

  # 既定のGatewayを指しているだけだが、依存関係をTerraformに教えるために参照する。
  # Gatewayのブロックを消すとplanがエラーになり、
  # Gatewayの`id`を変えるとこのインスタンスの更新もplanに出る。
  ai_gateway_id = cloudflare_ai_gateway.default.id

  # プロバイダの既定値と同じ属性は書かない。
  # `source_params`と`indexing_options`の中には、
  # Search for Agentsがインスタンスを作った時の値のうち、プロバイダの既定値と違うものがある。
  # 省略すると更新がplanに出て、applyすると紐付けが消えるので書いている。
  source_params = {
    web_crawler = {
      parse_type = "discover"
      parse_options = {
        include_images        = true
        use_browser_rendering = false
      }
    }
  }

  indexing_options = {
    use_ocr = true
  }

  reranking = true

  # 省略するとnullが送られて、APIに`expected object, received null`で拒否される。
  # 空で送ることになるので、上に書いた通り紐付けが消える。
  metadata = {}
}
