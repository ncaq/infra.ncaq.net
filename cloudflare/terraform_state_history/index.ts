// Terraformのstateが書き換わるたびに、その版を履歴のキーへ写すWorker。
// R2はS3のバージョニングに対応していないので、
// HCP Terraformが残していたstateの過去の版を、これで代わりに残す。
//
// `../terraform_state_history.tf`のイベント通知がstateの書き込みをQueueに送り、
// このWorkerがQueueのコンシューマとして受け取る。
// 写した版は`history/<stateのキー>/<書き込まれた時刻>.tfstate`に置き、
// 新しいものから`HISTORY_LIMIT`個だけを残して古いものは消す。

// バインディングは`../terraform_state_history.tf`の`cloudflare_worker_version`で与える。
interface Env {
  STATE_BUCKET: R2Bucket;
  HISTORY_LIMIT: string;
}

// R2のイベント通知がQueueに送るメッセージのうち、使う部分。
// ランタイムの型定義には含まれていない。
// 通知はオブジェクトの作成だけに絞っているので、削除の通知の形は書かない。
// https://developers.cloudflare.com/r2/buckets/event-notifications/
interface R2ObjectCreateNotification {
  action: "PutObject" | "CopyObject" | "CompleteMultipartUpload";
  object: {
    key: string;
    eTag: string;
  };
}

export default {
  async queue(batch, env) {
    // 設定の誤りはメッセージごとの失敗ではないので、
    // 例外でバッチ全体を再送に回して気付けるようにする。
    const limit = parseHistoryLimit(env.HISTORY_LIMIT);
    for (const message of batch.messages) {
      try {
        await archive(env.STATE_BUCKET, message.body, limit);
        message.ack();
      } catch (error) {
        console.error("stateの版を履歴に写せませんでした", {
          body: message.body,
          attempts: message.attempts,
          error: String(error),
        });
        message.retry();
      }
    }
  },
} satisfies ExportedHandler<Env, R2ObjectCreateNotification>;

function parseHistoryLimit(value: string): number {
  const limit = Number(value);
  if (!Number.isSafeInteger(limit) || limit < 1) {
    throw new Error(`HISTORY_LIMITが1以上の整数ではありません: ${value}`);
  }
  return limit;
}

async function archive(
  bucket: R2Bucket,
  notification: R2ObjectCreateNotification,
  limit: number,
): Promise<void> {
  const { key, eTag } = notification.object;
  // 通知が届くまでの間にstateがさらに書き換わっていたら、
  // 今の中身は後から届く通知の版なので、この通知では写さない。
  // 消されていた時も写すものが無い。
  const object = await bucket.get(key, { onlyIf: { etagMatches: eTag } });
  if (object === null || !hasBody(object)) {
    return;
  }
  const content = await object.text();
  const prefix = historyPrefix(key);
  // 同じ通知が再送されても同じキーに同じ中身を書くだけになる。
  await bucket.put(`${prefix}${object.uploaded.toISOString()}.tfstate`, content, {
    httpMetadata: { contentType: "application/json" },
    customMetadata: {
      sourceEtag: eTag,
      ...stateIdentity(content),
    },
  });
  await prune(bucket, prefix, limit);
}

// 条件付きの`get`は、条件に合わなかった時に中身の無い`R2Object`を返す。
function hasBody(object: R2Object | R2ObjectBody): object is R2ObjectBody {
  return "body" in object;
}

function historyPrefix(key: string): string {
  return `history/${key}/`;
}

// 戻す版を選ぶ時の目安になるように、stateのserialとlineageをメタデータに残す。
// 壊れたstateも戻す時の手掛かりになるので、読めなくても履歴には写す。
function stateIdentity(content: string): Record<string, string> {
  try {
    const state: unknown = JSON.parse(content);
    if (typeof state === "object" && state !== null && "serial" in state && "lineage" in state) {
      return { serial: String(state.serial), lineage: String(state.lineage) };
    }
  } catch {
    // JSONとして読めないstateは、メタデータを付けずに写す。
  }
  return {};
}

async function prune(bucket: R2Bucket, prefix: string, limit: number): Promise<void> {
  const keys: string[] = [];
  let cursor: string | undefined;
  do {
    const page = await bucket.list({ prefix, cursor });
    keys.push(...page.objects.map((object) => object.key));
    cursor = page.truncated ? page.cursor : undefined;
  } while (cursor !== undefined);
  // キーの末尾はISO 8601のUTCの時刻なので、文字列の順が書き込まれた順になる。
  keys.sort();
  const expired = keys.slice(0, Math.max(keys.length - limit, 0));
  // 一度に消せるのは1000個まで。
  for (let i = 0; i < expired.length; i += 1000) {
    await bucket.delete(expired.slice(i, i + 1000));
  }
}
