# 設定ファイルのマウント

環境変数だけで足りることがほとんどですが、`config.yaml` や外部プラグイン定義を
ファイルで持ち込みたい場合の手順です。

## config.yaml

1. テンプレートをコピー:

   ```bash
   cp configuration/config.example.yaml configuration/config.yaml
   ```

2. `docker-compose.override.yml` で `./configuration` をマウント:

   ```yaml
   services:
     shumoku:
       volumes:
         - shumoku-data:/data
         - ./configuration:/config:ro
   ```

   > `volumes:` は compose のマージで**置換ではなく結合**されますが、明示的に
   > `shumoku-data:/data` も書いておく方が意図が読めます。

3. `env/shumoku.env` でパスを指定:

   ```ini
   SHUMOKU_CONFIG=/config/config.yaml
   ```

4. `make up`

環境変数の方が `config.yaml` より優先されます。両方に書くと env が勝つので、
どちらか一方に寄せてください。

### 値の中の `${VAR}` 展開

`config.yaml` の文字列値では `${VAR}` がコンテナの環境変数に展開されます。
秘密情報をファイルに直書きせずに済みます:

```yaml
# 定義されていない変数は空文字列になります（エラーにはなりません）
token: ${ZABBIX_TOKEN}
```

`ZABBIX_TOKEN` は `env/shumoku.env` に置くか、Docker secret 経由で渡します。
`configuration/config.yaml` は `.gitignore` 済みですが、認証情報を書くなら
そもそもコミットしない運用にしてください。

## データソースの設定

日常的なデータソース（Zabbix / Prometheus / NetBox など）の追加は、
**Web UI から行うのが正規の方法**です。設定は DB に保存され、ファイルは要りません。
`configuration/` を使うのは、サーバー全体の挙動を変えたいときだけです。

## 外部プラグイン

同梱プラグイン以外を読み込む場合、`plugins.yaml` にディレクトリを列挙します:

```yaml
# configuration/plugins.yaml
plugins:
  - id: my-plugin
    path: /plugins/my-plugin    # plugin.json と index.js を含むディレクトリ
    enabled: true
```

`docker-compose.override.yml` でプラグイン本体もマウントし:

```yaml
services:
  shumoku:
    volumes:
      - shumoku-data:/data
      - ./configuration:/config:ro
      - ./plugins:/plugins:ro
```

`env/shumoku.env` で:

```ini
SHUMOKU_PLUGINS_CONFIG=/config/plugins.yaml
```

`path` は絶対パス、または `plugins.yaml` からの相対パスです。指定しない場合の
既定は `/data/plugins.yaml`（＝データボリューム内）で、UI からプラグインを
追加するとそちらが書き換えられます。ファイルをマウントで固定した場合は
読み取り専用にしないでください（UI からの追加が失敗します）。
