# 環境変数リファレンス

Shumoku の設定には**2つの層**があります。混ざりやすいので最初に整理します。

| 層 | ファイル | 誰が読むか | コンテナに入るか |
|---|---|---|---|
| Compose 層 | `.env` | `docker compose` 自身（`${VAR}` 展開） | **入らない** |
| アプリ層 | `env/shumoku.env` | Shumoku サーバープロセス | 入る |

`.env` に `DEMO_MODE=true` と書いてもサーバーには届きません。逆に
`env/shumoku.env` に `SHUMOKU_PORT` を書いてもポートマッピングは変わりません。

優先順位は **環境変数 > `config.yaml` > 既定値** です。

---

## Compose 層（`.env`）

| 変数 | 説明 | 既定 |
|---|---|---|
| `SHUMOKU_VERSION` | 起動するイメージタグ。本番では正確なバージョンを固定 | `latest` |
| `SHUMOKU_BIND` | 公開する host 側インターフェース。直接外部公開するなら `0.0.0.0` | `127.0.0.1` |
| `SHUMOKU_PORT` | 公開する host 側ポート（コンテナ内は常に 8080） | `8080` |
| `SHUMOKU_CONTAINER_NAME` | コンテナ名 | `shumoku` |
| `SHUMOKU_DATA_VOLUME` | データボリューム名 | `shumoku-data` |
| `SHUMOKU_ADMIN_PASSWORD_FILE` | Docker secret として渡すパスワードファイルのパス | `./.shumoku/admin-password` |

override で Litestream を使う場合は `S3_ACCESS_KEY` / `S3_SECRET_KEY` もここに置きます。

---

## アプリ層（`env/shumoku.env`）

### compose 側で固定済み（書かない）

`docker-compose.yml` が設定しており、compose のレイアウト（ポート・ボリューム・
secret マウント）と対になっています。上書きするなら compose 側も直す必要があります。

| 変数 | 値 | 意味 |
|---|---|---|
| `PORT` | `8080` | コンテナ内の待ち受けポート |
| `HOST` | `0.0.0.0` | コンテナ内の bind アドレス |
| `DATA_DIR` | `/data` | SQLite DB と実行時データの置き場 |
| `SHUMOKU_DEPLOYMENT` | `docker-compose` | 起動形態のラベル（UI 表示用） |
| `SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD_FILE` | `/run/secrets/...` | 初回管理者パスワードの読み出し元 |

### 認証・公開

| 変数 | 説明 | 既定 |
|---|---|---|
| `SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD_FILE` | 初回管理者パスワードを読む**ファイル**（推奨）。compose が secret 経由で設定済み | — |
| `SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD` | 同じものを平文で直接指定。secret が使えない環境向け。`docker inspect` やプロセス環境に残るので非推奨。`_FILE` との併用はエラー | — |
| `SHUMOKU_ALLOW_WEB_SETUP` | ブラウザからの初期設定を許可。ネットワークから到達できるサーバーでは有効にしない | `false` |
| `SHUMOKU_SECURE_COOKIES` | 管理者 Cookie に常に `Secure` を付ける。TLS 終端プロキシ配下では `true` | `false` |
| `SHUMOKU_TRUST_PROXY` | ログイン制限で `X-Forwarded-For` を信頼する。プロキシが同ヘッダを**置換**する構成でのみ `true` | `false` |

パスワードは初回起動時に Argon2id でハッシュ化され DB に保存されます。DB に管理者が
存在する場合、再起動しても env の値で**上書きされません**（パスワード変更は UI から）。

### 動作モード

| 変数 | 説明 | 既定 |
|---|---|---|
| `DEMO_MODE` | 空の DB にサンプルネットワークを投入し、モックメトリクスを流す。**アクセス制御は変更しない** | `false` |
| `SHUMOKU_DISCOVERY_SCHEDULER` | `off` で定期ディスカバリ/同期スケジューラを停止 | 有効 |

### ポーリング

| 変数 | 説明 | 既定 |
|---|---|---|
| `POLL_INTERVAL` | メトリクス取得間隔（ミリ秒） | `5000` |
| `BACKGROUND_POLL_INTERVAL` | 非表示ダッシュボードのバックグラウンド取得間隔（ミリ秒） | — |
| `POLL_CONCURRENCY_LIMIT` | データソース同時ポーリング数の上限 | — |

多数のデータソースを登録して upstream に負荷がかかる場合は、`POLL_INTERVAL` を
延ばすか `POLL_CONCURRENCY_LIMIT` を絞ります。

### 設定ファイルのパス

| 変数 | 説明 | 既定 |
|---|---|---|
| `SHUMOKU_CONFIG` | `config.yaml` のパス | `./config.yaml` |
| `SHUMOKU_PLUGINS_CONFIG` | 外部プラグイン定義 `plugins.yaml` のパス | `$DATA_DIR/plugins.yaml` |

使い方は [configuration.md](configuration.md)。

### アップデート確認

| 変数 | 説明 | 既定 |
|---|---|---|
| `SHUMOKU_UPDATE_CHECK` | `off` で新バージョン確認の外向き通信を停止（閉域環境向け） | 有効 |
| `SHUMOKU_GITHUB_TOKEN` | リリース確認の GitHub API レート制限を緩和するトークン | — |
| `SHUMOKU_RELEASES_API_URL` | リリース情報の取得先を差し替える | GitHub |

### イメージが持つビルド情報（変更しない）

`SHUMOKU_VERSION` / `SHUMOKU_COMMIT` / `SHUMOKU_BUILD_DATE` / `SHUMOKU_CHANNEL` は
イメージビルド時に焼き込まれ、UI のバージョン表示に使われます。実行時に上書きすると
表示が実体とずれます（`.env` の `SHUMOKU_VERSION` は**タグの選択**であって別物です）。

---

## 秘密情報の渡し方

データソースのトークンなどを環境変数から渡したい場合、`config.yaml` の値の中で
`${VAR}` が展開されます:

```yaml
# configuration/config.yaml
# token: ${ZABBIX_TOKEN}     ← env/shumoku.env の ZABBIX_TOKEN が入る
```

平文を避けたい場合は Docker secret でファイルとして渡し、そのパスを設定に書く方を
選んでください。管理者パスワードは既定でこの方式です。
