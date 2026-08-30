# セキュリティ

## 公開前チェックリスト

- [ ] TLS を終端するリバースプロキシの背後にある（[reverse-proxy.md](reverse-proxy.md)）
- [ ] `SHUMOKU_SECURE_COOKIES=true`
- [ ] `SHUMOKU_TRUST_PROXY` はプロキシが `X-Forwarded-For` を**置換**する場合のみ `true`
- [ ] `SHUMOKU_ALLOW_WEB_SETUP` は未設定（ブラウザ初期設定は無効）
- [ ] `SHUMOKU_BIND` が `0.0.0.0` のまま素通しになっていない
- [ ] 初回管理者パスワードは Docker secret（ファイル）で渡している
- [ ] `.shumoku/` と `configuration/config.yaml` をコミットしていない
- [ ] `DEMO_MODE=false`
- [ ] `SHUMOKU_VERSION` を正確なバージョンに固定している
- [ ] バックアップの経路がある（[backup-restore.md](backup-restore.md)）

## 管理者パスワードの扱い

`config.yaml`、ConfigMap、コンテナイメージ、Git に保存しないでください。
Docker secret、Kubernetes Secret volume、または所有者だけが読めるファイルから
渡します。同梱の `make secret` は `.shumoku/admin-password` を mode 600 で作り、
compose がそれを secret としてマウントします。

`SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD`（平文の環境変数）はファイル方式が使えない
環境向けの逃げ道です。プロセス環境と `docker inspect` の出力に残るため、
可能な限り使わないでください。

## DEMO_MODE はアクセス制御を変えない

`DEMO_MODE=true` はサンプルデータを投入するだけで、認証は通常どおり必要です。
「公開デモ」を作る場合は、訪問者ごとに使い捨てコンテナを払い出し、インスタンス
固有の管理者秘密を注入して通常のログインフローを使う構成にしてください。
未認証リクエストをアプリケーション role に変換して公開してはいけません。

## コンテナのハードニング

`docker-compose.yml` は既定で以下を有効にしています:

- `no-new-privileges:true`
- `cap_drop: ALL`（イメージは非 root uid 1000 で動作）
- ログローテーション（10MB × 3）

## イメージの検証（署名・SBOM）

公開イメージには GitHub Actions の OIDC を用いた Cosign キーレス署名が付き、
SBOM と SLSA provenance が OCI アテステーションとして添付されています。

```bash
cosign verify \
  --certificate-identity-regexp '^https://github.com/konoe-akitoshi/shumoku/' \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  ghcr.io/konoe-akitoshi/shumoku:latest
```

```bash
# SBOM（含まれるパッケージ一覧）
cosign download sbom ghcr.io/konoe-akitoshi/shumoku:latest

# provenance（どのビルドで作られたか）
docker buildx imagetools inspect ghcr.io/konoe-akitoshi/shumoku:latest \
  --format '{{ json .Provenance }}'
```

イメージは linux/amd64 と linux/arm64 のマルチアーキで公開されます。

## 脆弱性の報告

Shumoku 本体の脆弱性は本体リポジトリの SECURITY.md に従って報告してください:
https://github.com/konoe-akitoshi/shumoku/security

このリポジトリの compose / スクリプトに問題がある場合も、公開 Issue ではなく
同じ窓口へお願いします。
