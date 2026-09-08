# GitHub SSO（Dex + oauth2-proxy）

[公開デモ](https://demo.shumoku.dev/)では GitHub アカウントでログインできます。
全員を viewer、`yazaki-lab` Organization のメンバーを admin にする構成です。
ここでは、その構成を自分のサーバーに導入する手順を説明します。

Shumoku が受け取るのは認証済みプロキシのヘッダーです。GitHub OAuth は Dex が、
ブラウザのセッション管理は oauth2-proxy が担当します。

```text
Browser → Caddy（HTTPS・偽装ヘッダー除去）→ oauth2-proxy
                                            ↓
                         identity-headers（viewer グループ追加）
                                            ↓
                                         Shumoku
Browser → /dex/* → Dex ↔ GitHub
```

サンプルは全 GitHub ユーザーのログインを許可し、最初は全員 viewer です。
Organization に応じた admin の割当は後述の手順で有効にします。

## 1. 前提と対応イメージ

- 自分のサーバーを向く DNS 名（以下では `shumoku.example.com`）
- Caddy が使える TCP 80/443。既存のプロキシが使っている場合は、そのプロキシへ設定を統合
- Docker Compose 2.24.4 以降と Python 3
- プロキシ認証に対応する Shumoku イメージ

**`0.1.4` や `0.1.6-beta.4` には、この SSO 機能は含まれません。**
公開デモでは [#711](https://github.com/konoe-akitoshi/shumoku/pull/711) を含む
コミット `af46765921ce067a929cf74335bbb8dbcb67afc5` をビルドしています。
同じものを使う場合は、デプロイするホスト上で以下を実行します。

```sh
git clone https://github.com/konoe-akitoshi/shumoku.git /tmp/shumoku-sso-source
git -C /tmp/shumoku-sso-source checkout --detach af46765921ce067a929cf74335bbb8dbcb67afc5
docker build -f /tmp/shumoku-sso-source/apps/server/Dockerfile \
  --build-arg SHUMOKU_COMMIT=af46765921ce067a929cf74335bbb8dbcb67afc5 \
  -t shumoku-sso:af467659 /tmp/shumoku-sso-source
```

SSO 対応が確認できた公開イメージを使う場合は、このビルドを省略して
後述の `SHUMOKU_SSO_IMAGE` にそのイメージ名・固定タグを指定できます。

## 2. GitHub OAuth App を作成

GitHub の [Register a new OAuth application](https://github.com/settings/applications/new)
で、**自分の環境専用の OAuth App** を作成します。

| 項目 | 値の例 |
| --- | --- |
| Application name | Shumoku SSO |
| Homepage URL | `https://shumoku.example.com/` |
| Redirect URI / Authorization callback URL | `https://shumoku.example.com/dex/callback` |

Client ID を控え、Client secret を生成します。シークレットは Git に入れません。
この手順は GitHub App のインストール認証ではなく、Dex の GitHub OAuth connector
を使うものです。GitHub 側の登録と本人確認にはブラウザを使います。

コールバックは **GitHub → Dex が `/dex/callback`**、
**Dex → oauth2-proxy が `/oauth2/callback`** です。取り違えないでください。

## 3. サンプル設定と秘密情報を配置

このリポジトリのルートで実行します。

```sh
cp -R examples/sso configuration/sso
cp configuration/sso/compose.yaml docker-compose.override.yml
```

既に同名のディレクトリや override がある場合は、上書きせず内容を統合してください。
サンプル中の `shumoku.example.com` を、Caddyfile・dex.yaml・override の
**3 ファイルすべて**で自分の DNS 名へ置換します。

`.env` に以下を設定します（既存の内容は維持してください）。

```ini
SHUMOKU_SSO_IMAGE=shumoku-sso:af467659
```

次のコマンドは Client ID と Client secret を対話入力し、内部用の乱数も生成します。
入力したシークレットや生成値は画面に表示しません。既存ファイルは上書きしません。

```sh
python3 - <<'PY'
import base64, getpass, os, secrets
from pathlib import Path
root = Path('configuration/sso')
paths = [root / '.dex.env', root / '.proxy.env']
if any(p.exists() for p in paths):
    raise SystemExit('Secret files already exist; refusing to overwrite')
client_id = getpass.getpass('GitHub Client ID: ').strip()
client_secret = getpass.getpass('GitHub Client secret: ').strip()
if not client_id or not client_secret or any(c in client_id + client_secret for c in '\r\n'):
    raise SystemExit('Invalid credentials')
internal_secret = secrets.token_urlsafe(48)
cookie_secret = base64.urlsafe_b64encode(secrets.token_bytes(32)).decode()
values = [
    f'GITHUB_CLIENT_ID={client_id}\nGITHUB_CLIENT_SECRET={client_secret}\nDEX_CLIENT_SECRET={internal_secret}\n',
    f'OAUTH2_PROXY_CLIENT_SECRET={internal_secret}\nOAUTH2_PROXY_COOKIE_SECRET={cookie_secret}\n',
]
for path, value in zip(paths, values):
    fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, 'w') as stream:
        stream.write(value)
print('Created owner-only secret files.')
PY
```

新規環境では、README の `make secret` も先に実行します。SSO でも新規 DB の
初期管理者 Secret は必要です。既存 DB ではこの Secret を作り直しても
既存管理者のパスワードは変わりません。

## 4. 起動と確認

既存環境を更新する場合は先に `make backup` を実行します。データベースの
マイグレーション後は、イメージだけ戻しても復旧できない場合があります。

```sh
docker compose config --quiet
docker compose up -d --wait
docker compose ps
```

`https://shumoku.example.com/` から GitHub にログインし、構成図を開きます。
初期設定では `SSO` / `Read-only access` が表示されます。
新規環境でサンプル図を使う場合は、初回起動前に `env/shumoku.env` で
`DEMO_MODE=true` を設定してください。

- `/dex/.well-known/openid-configuration` の issuer が公開 URL と一致すること
- 未ログインや `X-Forwarded-User` 等の偽装だけではログインできないこと
- viewer が管理設定やデータ更新をできないこと
- ブラウザの Network で `/api/auth/status` が `authMethod: proxy` と期待する `role` を返すこと
- 構成図が表示され、WebSocket `/ws` が接続できること

サンプルでは、固定コミットの Home 画面が viewer に対して管理 API を要求する
既存不具合を避け、`/` を `/topologies` へ転送します。

## 5. Organization メンバーだけ admin にする

全員のログインを維持するため、Dex の `orgs` に許可組織を限定しません。
`configuration/sso/dex.yaml` の GitHub connector で、所属情報を取得します。

```yaml
      loadAllGroups: true
      teamNameField: slug
```

`docker-compose.override.yml` の oauth2-proxy で scope を変更します。

```yaml
      - --scope=openid profile email groups
```

同じ override の Shumoku の environment に以下を追加します。
`your-org` は GitHub の正式な Organization login に置換します。
公開デモでは `yazaki-lab` です。

```yaml
      SHUMOKU_PROXY_AUTH_ROLE_HEADER: X-Forwarded-Groups
      SHUMOKU_PROXY_AUTH_ROLE_MAP: shumoku-authenticated:viewer,your-org:admin
```

Dex の `loadAllGroups: true` は Organization 名と `Organization:team-slug`
を返します。チームだけを対象にするなら `your-org:your-team:admin` と指定します。
GitHub の同意画面には `read:org` が追加され、アプリが所属 Organization・Team を
参照できるようになります。組織側の OAuth App 制限がある場合は、組織管理者による
アプリの許可も必要です。

`identity-headers` は、認証済みのリクエスト全員に `shumoku-authenticated` を
加えます。Shumoku は一致したロールのうち最も強いものを使うため、組織外は
viewer、対象組織のメンバーは admin になります。**role header 指定時は、
未一致のユーザーに DEFAULT_ROLE は適用されず拒否される**ため、この共通グループ
が必要です。`admin` はワークスペース全体の管理・変更を許可します。

```sh
docker compose up -d --wait
docker compose restart dex
```

変更後はログアウトして再ログインしてください。既存のプロキシセッションや
接続中の WebSocket へ、所属変更が即座に反映されるとは限りません。
公開デモの切り替え時は cookie 名を変更して、全員に再ログインを要求しました。

## 認証境界・ログアウト・復旧

Caddy は外部から送られた認証ヘッダーを消し、oauth2-proxy が認証結果を設定します。
`--set-xauthrequest=true` だけで Shumoku にヘッダーが渡るわけではありません。
この例は `--pass-user-headers=true` の upstream モードを使っています。

サンプルの `ports: !reset []` はベース Compose の Shumoku 公開ポートを削除します。
認証前の Caddy/oauth2-proxy と Shumoku は別ネットワークで、両方につながる
`identity-headers` だけが Shumoku にリクエストを中継します。Docker ホストと
このネットワークに参加できる管理者は信頼境界の内側です。

SSO はローカルログインと排他で、ローカルの cookie やパスワードでは迂回できません。
緊急時はまず外部公開を止め、SSO を無効化した構成を loopback のみに公開してから
既存のローカル管理者で復旧します。SSO を有効にしたまま公開ポートを追加しないでください。

ログアウトは `https://shumoku.example.com/oauth2/sign_out` です。
これはプロキシ cookie の削除であり、GitHub 全体からのログアウトではありません。
Dex の永続ボリュームは署名鍵・認証状態を含むので、バックアップ時は秘密情報として扱います。

## 参照

- [Shumoku proxy authentication](https://github.com/konoe-akitoshi/shumoku/pull/711)
- [Dex GitHub connector](https://dexidp.io/docs/connectors/github/)
- [Docker Compose の merge / reset](https://docs.docker.com/reference/compose-file/merge/)
- [oauth2-proxy configuration](https://oauth2-proxy.github.io/oauth2-proxy/configuration/overview/)
