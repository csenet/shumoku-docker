# shumoku-docker

[Shumoku Server](https://github.com/konoe-akitoshi/shumoku) を Docker Compose で
動かすためのデプロイ用リポジトリです。[netbox-docker](https://github.com/netbox-community/netbox-docker)
と同じ考え方で、**アプリ本体のソースは持たず**、公開コンテナイメージ
（`ghcr.io/konoe-akitoshi/shumoku`）に対する `compose.yaml` と設定ファイルだけを
管理します。

Shumoku はネットワークトポロジ可視化サーバーです。Zabbix / Prometheus / NetBox
などをデータソースにして、機器とリンクの構成図をブラウザで見られるようにします。

## GitHub SSO

[公開デモ](https://demo.shumoku.dev/)は GitHub アカウントでログインできます。
自分の環境に導入する場合は、[SSO 設定手順](docs/sso.md)を参照してください。
Dex・oauth2-proxy の設定例と、Organization / Team に応じたロール割当を掲載しています。

## 必要なもの

- Docker Engine 24 以降（`docker compose` v2 を含む）
- 空きポート 1 つ（既定は `127.0.0.1:8080`）

Linux / macOS / Windows(WSL2)、amd64 / arm64 どれでも動きます。

Kubernetesへデプロイする場合は、同梱の `helmfile.yaml` と公式OCI Helm Chartを
使用できます。必要条件と初回管理者Secretを含む手順は
[docs/helmfile.md](docs/helmfile.md)を参照してください。

## クイックスタート

```bash
git clone https://github.com/csenet/shumoku-docker.git
cd shumoku-docker

cp .env.example .env          # 任意（既定値のままでも動きます）
make secret                   # 初回管理者パスワードを生成し、一度だけ表示
make up
```

`http://localhost:8080/login` を開き、ユーザー `admin` と表示されたパスワードで
ログインします。

サンプルのネットワークで動作確認したいだけなら、`env/shumoku.env` の
`DEMO_MODE=true` にして `make up` してください（データソース不要でモック
メトリクスが流れます）。

> **初回管理者パスワードは必ず先に作ってください。** 秘密が無い状態では、
> loopback 以外へ bind する新規環境はサーバーが起動を拒否します。

## 設定はどこに書くか

編集するファイルは 2 つだけです。`docker-compose.yml` は触りません。

| ファイル | 用途 | 例 |
|---|---|---|
| `.env` | **Compose 自身**が読む値。イメージタグ、公開ポート、ボリューム名、Secret のパス | `SHUMOKU_VERSION`, `SHUMOKU_PORT` |
| `env/shumoku.env` | **サーバープロセス**に渡る環境変数 | `DEMO_MODE`, `SHUMOKU_SECURE_COOKIES`, `POLL_INTERVAL` |

`.env` に書いた変数はコンテナには入りません（`${}` 展開専用）。逆に
`env/shumoku.env` の値は `docker-compose.yml` の `${}` には使えません。
netbox-docker と同じ分離です。

サービスを増やす・マウントを足すといった**構造の変更**は
`docker-compose.override.yml` で行います:

```bash
cp docker-compose.override.yml.example docker-compose.override.yml
```

全変数の一覧と意味は **[docs/environment-variables.md](docs/environment-variables.md)** を参照。

## よく使う操作

```bash
make up          # 起動
make logs        # ログ追従
make ps          # ステータス / ヘルスチェック
make update      # .env のタグを pull して作り直し
make backup      # データボリュームのコールドバックアップ
make down        # 停止（データは残る）
make help        # 全ターゲット
```

`make` を使わず `docker compose ...` を直接叩いても構いません。

## バージョンの固定

`latest` は**可動タグ**です。`docker compose pull` するたびに中身が変わるので、
本番では `.env` に正確なバージョンを固定してください:

```ini
SHUMOKU_VERSION=0.1.4
```

利用可能なタグ: `X.Y.Z` / `X.Y.Z-beta.N`（正確なバージョン）、`latest`（最新安定版）、
`beta`（最新ベータ）、`edge`（安定・ベータ問わず最新）。
一覧は [Container package](https://github.com/konoe-akitoshi/shumoku/pkgs/container/shumoku)。

イメージには Cosign キーレス署名と SBOM / SLSA provenance が付いています。
検証手順は [docs/security.md](docs/security.md)。

## アップデート

```bash
# .env の SHUMOKU_VERSION を新しいバージョンへ編集してから
make update
```

データは名前付きボリューム（既定 `shumoku-data`）に残り、DB マイグレーションは
起動時に自動適用されます。**スキーマ変更を伴う更新の前にはバックアップを。**

## ドキュメント

- [docs/sso.md](docs/sso.md) — GitHub SSO と Organization / Team による権限設定

- [docs/helmfile.md](docs/helmfile.md) — KubernetesへのHelmfileデプロイ
- [docs/environment-variables.md](docs/environment-variables.md) — 環境変数リファレンス
- [docs/reverse-proxy.md](docs/reverse-proxy.md) — TLS 終端（Caddy / nginx / Traefik）
- [docs/backup-restore.md](docs/backup-restore.md) — バックアップと Litestream
- [docs/configuration.md](docs/configuration.md) — `config.yaml` / プラグイン設定のマウント
- [docs/troubleshooting.md](docs/troubleshooting.md) — よくある詰まりどころ
- [docs/security.md](docs/security.md) — 公開時のチェックリスト、イメージ検証

Shumoku 本体の使い方（トポロジ定義、データソース、API）は
[shumoku.dev/docs](https://shumoku.dev/docs) を参照してください。

## このリポジトリの位置づけ

- upstream の `apps/server/compose.yaml` は「本体リポジトリを clone した人向けの
  最小構成」です。こちらはデプロイ運用向けに、`.env` / `env/` の分離、override、
  リバースプロキシやバックアップの手順を足したものです。
- **アプリのバグや機能要望は本体リポジトリへ**:
  https://github.com/konoe-akitoshi/shumoku/issues
- compose / 環境変数まわりの問題はこのリポジトリ（`csenet/shumoku-docker`）の Issue へどうぞ。

## ライセンス

AGPL-3.0-only（Shumoku 本体と同じ）。詳細は [LICENSE](LICENSE)。
