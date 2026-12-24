# `cloudflare/terraform_state_history/`のTypeScriptのWorkerを、
# Workersにアップロードできる1つのESモジュールのJavaScriptにする。
# WorkersはTypeScriptをそのまま受け付けないので、
# `wrangler types`で作ったランタイムの型定義で型を検査してから、tscで型を取り除く。
{
  lib,
  stdenvNoCC,
  cacert,
  typescript,
  wrangler,
}:
let
  root = ../cloudflare/terraform_state_history;
in
stdenvNoCC.mkDerivation {
  name = "terraform-state-history-worker";
  # 手元で`wrangler types`が作る型定義やキャッシュを混ぜないように、ソースだけを渡す。
  src = lib.fileset.toSource {
    inherit root;
    fileset = lib.fileset.unions [
      (root + "/index.ts")
      (root + "/tsconfig.json")
      (root + "/wrangler.json")
    ];
  };
  nativeBuildInputs = [
    typescript
    wrangler
  ];
  env = {
    # `wrangler types`は型定義を作るためにworkerdを起動し、
    # workerdは起動の時にCA証明書を読むので、サンドボックスの中にも渡す。
    SSL_CERT_FILE = "${cacert}/etc/ssl/certs/ca-bundle.crt";
    WRANGLER_SEND_METRICS = "false";
  };
  buildPhase = ''
    runHook preBuild
    export HOME="$TMPDIR"
    wrangler types --include-env=false
    tsc --project . --noEmit false --outDir "$out"
    runHook postBuild
  '';
  dontInstall = true;
}
