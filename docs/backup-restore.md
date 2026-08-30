# バックアップとリストア

全データはデータボリューム（既定 `shumoku-data`、コンテナ内 `/data`）の SQLite DB
`shumoku.db` に入っています。

> **`shumoku.db` 単体をコピーしないでください。** WAL モードで動作するため直近の
> 書き込みは `shumoku.db-wal` 側に残ります。反映タイミングは SQLite の自動
> チェックポイント任せで、停止しても強制されません。単体コピーはほぼ空になる
> ことすらあります。

正しいやり方は 2 つ。**ボリュームごと固める**か、**`shumoku.db*` の 3 ファイルを
揃えて取る**かです。

## コールドバックアップ（同梱スクリプト）

```bash
make backup                       # backups/shumoku-YYYYmmdd-HHMMSS.tgz
./scripts/backup.sh out.tgz       # 出力先を指定
```

やっていることは、停止 → ボリュームを tar → 起動、です:

```bash
docker compose stop
docker run --rm -v shumoku-data:/data -v "$PWD":/backup alpine \
  tar czf /backup/shumoku-backup.tgz -C /data .
docker compose start
```

## リストア

```bash
docker compose stop
docker run --rm -v shumoku-data:/data -v "$PWD":/backup alpine \
  sh -c 'rm -rf /data/* && tar xzf /backup/shumoku-backup.tgz -C /data'
docker compose start
```

リストア先のイメージバージョンは、**バックアップを取った時と同じかそれ以降**に
してください。新しいスキーマの DB を古いバージョンで開くことはできません。

## 継続バックアップ（本番推奨）

上のコールドバックアップは「時々・手元に」取る最小構成です。本番では
[Litestream](https://litestream.io/) の併用を推奨します。WAL を購読して S3 / MinIO /
Azure Blob へ near-real-time にレプリケートし、任意時点への復元ができます。生の
ファイルコピーではなく SQLite の仕組みを使うため、**アプリを止めずに**動きます。

`docker-compose.override.yml` の `litestream` ブロックを有効化し、`litestream.yml`
を置きます:

```yaml
# litestream.yml
dbs:
  - path: /data/shumoku.db
    replica:
      url: s3://my-backups/shumoku
      # MinIO など非 AWS の場合のみ:
      # endpoint: https://minio.example.com
```

認証情報は `.env` に:

```ini
S3_ACCESS_KEY=...
S3_SECRET_KEY=...
```

復元は別コンテナで:

```bash
docker run --rm \
  -v shumoku-data:/data \
  -v "$PWD/litestream.yml":/etc/litestream.yml:ro \
  -e LITESTREAM_ACCESS_KEY_ID=... -e LITESTREAM_SECRET_ACCESS_KEY=... \
  litestream/litestream:0.5.9 restore /data/shumoku.db
```

## バックアップに含まれないもの

- `.env` / `env/shumoku.env` / `docker-compose.override.yml` — このリポジトリ側の
  設定。別途 git 管理するなり控えを取るなりしてください
- `.shumoku/admin-password` — 初回起動後は DB 側のハッシュが正なので、この
  ファイルを失っても既存の管理者パスワードは変わりません（逆にファイルだけ
  差し替えてもパスワードは変わりません）

## アップデート前には必ず

スキーマ変更を含む更新の前にバックアップを取ってください。マイグレーションは
起動時に自動適用され、ダウングレードの経路はありません。
