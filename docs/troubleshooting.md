# トラブルシューティング

## 起動しない・すぐ落ちる

まずログを見ます:

```bash
make logs
docker compose ps          # ヘルスチェックの状態も出る
```

### `Administrator authentication is not configured.`

初回管理者パスワードが渡っていません。loopback 以外へ bind する新規環境は、
秘密が無いと起動を拒否します。

```bash
make secret
make up
```

`.shumoku/admin-password` が存在するか、`docker compose config` で secret のパスが
正しいかを確認してください。

### `Set only one of SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD_FILE or SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD`

両方指定しています。compose が `_FILE` の方を設定済みなので、
`env/shumoku.env` から平文の `SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD` を消してください。

### `env file ... not found`

`env/shumoku.env` が無い状態です。リポジトリには含まれているはずなので、
消してしまった場合は git から復元してください:

```bash
git checkout -- env/shumoku.env
```

## ログインできない

- ユーザー名は `admin` です。
- **`.shumoku/admin-password` を後から変えても反映されません。** 初回起動時に
  Argon2id でハッシュ化されて DB に入り、以後はそちらが正です。パスワードを
  変えるなら Web UI から行ってください。
- パスワードを完全に失った場合、データを捨ててやり直すしかありません
  （`make destroy` はボリュームごと消えます。実行前にバックアップを）。

## HTTPS 配下でログインが弾かれる / セッションが続かない

リバースプロキシで TLS 終端しているなら `env/shumoku.env` で:

```ini
SHUMOKU_SECURE_COOKIES=true
```

逆に、**HTTP でアクセスしているのに** `SHUMOKU_SECURE_COOKIES=true` だと Cookie が
保存されずログインが通りません。

## ブラウザから繋がらない

既定では `127.0.0.1:8080` にしか publish していません（リバースプロキシ前提）。
別ホストから直接叩くなら `.env` で:

```ini
SHUMOKU_BIND=0.0.0.0
```

TLS 無しで外部公開しないでください。

## 同期が途中で切れる（504 / タイムアウト）

SNMP スキャンを伴う同期は数分無応答になります。リバースプロキシの読み取り
タイムアウトを 300 秒程度まで延ばしてください（[reverse-proxy.md](reverse-proxy.md)）。

## リアルタイム更新が来ない

`/ws` の WebSocket がプロキシで落ちています。`Upgrade` / `Connection` ヘッダの
透過設定を確認してください。

## 監視対象が多くて upstream に負荷がかかる

`env/shumoku.env` でポーリングを緩めます:

```ini
POLL_INTERVAL=15000
POLL_CONCURRENCY_LIMIT=3
```

## 閉域環境で起動が遅い / 外向き通信を止めたい

新バージョン確認を切ります:

```ini
SHUMOKU_UPDATE_CHECK=off
```

トポロジのアイコンは CDN から取得される場合があります。完全な閉域で表示が
崩れる場合は本体リポジトリの Issue で相談してください。

## 設定が効いているか分からない

compose のマージ結果を確認します:

```bash
make config                     # docker compose config
docker compose exec shumoku env # コンテナに実際に入っている環境変数
```

`.env` の値はコンテナに入りません（Compose 層です）。詳細は
[environment-variables.md](environment-variables.md)。

## それでも解決しない

- アプリの挙動そのもの: https://github.com/konoe-akitoshi/shumoku/issues
- compose / 環境変数まわり: このリポジトリの Issue へ

`docker compose config`（秘密情報は伏せて）と `make logs` の出力を添えてください。
