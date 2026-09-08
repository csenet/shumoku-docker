# リバースプロキシと TLS

Shumoku Server 自体は HTTP のみを話します。ドメインで公開するなら**必ず**
リバースプロキシで TLS を終端してください。管理者パスワードとセッション Cookie が
平文で流れます。

既定の `docker-compose.yml` は `127.0.0.1:8080` にだけ publish するので、
同一ホスト上のプロキシから見える一方、外部からは直接叩けません。

プロキシを入れたら `env/shumoku.env` で以下を有効にします:

```ini
SHUMOKU_SECURE_COOKIES=true
SHUMOKU_TRUST_PROXY=true   # プロキシが X-Forwarded-For を「置換」する場合のみ
```

`SHUMOKU_TRUST_PROXY` は、クライアントが送ってきた `X-Forwarded-For` にプロキシが
**追記**する構成だと、ログイン試行回数制限を偽装ヘッダで回避されます。置換する
設定になっているか確認してから有効にしてください。

## 必要な要件（どのプロキシでも共通）

- **WebSocket**: `/ws` で `Upgrade` / `Connection` ヘッダを透過させること
- **タイムアウト**: SNMP スキャンを伴う同期は数分無応答になる。読み取り
  タイムアウトを 300 秒程度まで延ばす（既定 60 秒だと切れる）
- **SSE**: 共有ダッシュボードのストリームはサーバーが `X-Accel-Buffering: no` を
  返すので、追加設定は不要

## Caddy（推奨）

証明書の自動取得・更新込みでこれだけです。WebSocket も長時間リクエストも
追加設定なしで通ります。

`Caddyfile`:

```
shumoku.example.com {
    reverse_proxy shumoku:8080
}
```

`docker-compose.override.yml` の `caddy` ブロックのコメントを外し、
`.env` で `SHUMOKU_BIND=127.0.0.1` のまま（compose ネットワーク内で解決されます）:

```bash
cp docker-compose.override.yml.example docker-compose.override.yml
$EDITOR docker-compose.override.yml   # caddy ブロックを有効化
make up
```

## nginx

TLS 証明書は別途取得してください（例: `certbot --nginx`）。

```nginx
server {
    listen 443 ssl;
    server_name shumoku.example.com;

    # ssl_certificate / ssl_certificate_key は certbot 等が設定

    location / {
        proxy_pass http://127.0.0.1:8080;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection "upgrade";
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $remote_addr;   # 追記ではなく置換
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 300s;
    }
}
```

`X-Forwarded-For $remote_addr` は**置換**です（`$proxy_add_x_forwarded_for` だと
クライアント送信値に追記されるので、`SHUMOKU_TRUST_PROXY=true` と組み合わせては
いけません）。

## Traefik

`docker-compose.override.yml` でラベルを付けます:

```yaml
services:
  shumoku:
    labels:
      - "traefik.enable=true"
      - "traefik.http.routers.shumoku.rule=Host(`shumoku.example.com`)"
      - "traefik.http.routers.shumoku.entrypoints=websecure"
      - "traefik.http.routers.shumoku.tls.certresolver=le"
      - "traefik.http.services.shumoku.loadbalancer.server.port=8080"
    networks:
      - traefik
```

Traefik は WebSocket を透過するので追加設定は不要ですが、同期のために
`respondingTimeouts.readTimeout` を延ばしておきます。

## サブパス配下での公開

Shumoku はルートパス配信を前提にしています。`https://example.com/shumoku/` の
ような配置は現状サポートされていません。サブドメインを使ってください。

## GitHub / OIDC でログインする場合

TLS 終端に加えて認証プロキシを使う手順は [SSO 設定](sso.md)を参照してください。
同梱サンプルは Dex と oauth2-proxy を使い、未認証ヘッダーの除去と
Organization / Team による Shumoku ロールの割当を扱います。
