# Kubernetes へ Helmfile でデプロイ

このリポジトリの `helmfile.yaml` は、公式OCI Helm Chart
`oci://ghcr.io/konoe-akitoshi/charts/shumoku` を使って Shumoku Server を
Kubernetesへデプロイします。Chartとアプリのバージョンは `0.1.6-beta.4` に固定して
あります。Docker Compose用の `.env` にある `SHUMOKU_VERSION` とは独立しているため、
Kubernetes側の更新時は `helmfile.yaml` の `version` を変更します。

## 必要なもの

- Kubernetes 1.25以降
- Helm 3以降
- Helmfile 1.x
- 対象クラスタを指す `kubectl` context
- 動的プロビジョニング可能なStorageClass、または事前作成したPVC

本番クラスタへ適用する前に、接続先を必ず確認してください。

```bash
kubectl config current-context
kubectl cluster-info
```

## 初回デプロイ

新しいDBでは、最初の管理者パスワードをKubernetes Secretとして先に作成します。
Docker Compose用に `make secret` を実行済みなら、同じローカルファイルを利用できます。
まだ作成していない場合だけ `make secret` を実行し、表示されたパスワードを
パスワードマネージャーへ保存してください。

```bash
# .shumoku/admin-password がまだ存在しない場合だけ実行
make secret
kubectl create namespace shumoku --dry-run=client -o yaml | kubectl apply -f -
kubectl -n shumoku create secret generic shumoku-admin \
  --from-file=admin-password=.shumoku/admin-password \
  --dry-run=client -o yaml | kubectl apply -f -
```

この既存Secret方式では、パスワード本体を `helmfile.yaml` やvaluesファイルへ書かず、
Secretの名前とキー（`auth.passwordKey: admin-password`）だけを渡します。

### valuesで初期パスワードを指定する場合

Secretを事前作成する代わりに、ローカルのvaluesファイルから初期管理者パスワードを
渡すこともできます。この方式では、上記の `make secret` とSecret作成は不要です。

```bash
cp values.local.yaml.example values.local.yaml
chmod 600 values.local.yaml
```

`values.local.yaml` の `SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD` の `value` に、
8文字以上の初期パスワードを文字列として設定してください。

```yaml
auth:
  existingSecret: ""
env:
  - name: SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD
    value: "" # ここに初期パスワードを設定
```

Helmfileは `values.local.yaml` を既定のvaluesの後に読み込みます。
`auth.existingSecret: ""` は、既定のSecretマウントと
`SHUMOKU_BOOTSTRAP_ADMIN_PASSWORD_FILE` の設定を無効にします。
ファイル入力と環境変数入力は併用できないため、この上書きも必要です。

`values.local.yaml` はGitの追跡対象外です。ただし、指定したパスワードはHelmの
リリース情報と生成されたDeploymentの環境変数に保存されます。
`helmfile template` の出力にも含まれるため、共有ログや資料には載せないでください。
値をHelmで保持したくない場合は、既定の既存Secret方式を使ってください。

この指定は初回起動時だけ有効です。管理者設定済みのDBでは、valuesの変更や
`helmfile sync` によって既存パスワードは変更されません。

ローカルvaluesファイルがない場合は警告を出してスキップし、既定の
`shumoku-admin` Secretを参照します。

### 配備

レンダリング結果を確認してから同期します。

```bash
helmfile template
helmfile sync
```

`helmfile sync` は `shumoku` namespaceへリリースを作成または更新し、PodがReadyに
なるまで待機します。PVCは既定で1GiB、アクセスモードは `ReadWriteOnce` です。

## 動作確認とログイン

```bash
helmfile status
kubectl -n shumoku get pods,service,pvc
kubectl -n shumoku rollout status deployment/shumoku
kubectl -n shumoku logs deployment/shumoku
```

Ingressをまだ設定していない場合は、ローカルへport-forwardします。

```bash
kubectl -n shumoku port-forward service/shumoku 8080:8080
```

別のターミナルまたはブラウザで `http://localhost:8080/login` を開き、ユーザー
`admin` と、Secret方式なら `make secret` で生成したパスワード、values方式なら
`values.local.yaml` に指定したパスワードを使ってログインします。

管理者がDBに作成された後はSecretの値を変更してもパスワードは変わりません。
パスワード変更はWeb UIから行ってください。

## Ingressを有効にする

`helmfile.yaml` の `values` を、クラスタのIngress Controllerとホスト名に合わせて
次のように設定します。

```yaml
    values:
      - auth:
          existingSecret: shumoku-admin
          secureCookies: true
          trustProxy: true
        persistence:
          enabled: true
          size: 1Gi
        ingress:
          enabled: true
          className: nginx
          annotations:
            cert-manager.io/cluster-issuer: letsencrypt
          hosts:
            - host: shumoku.example.com
              paths:
                - path: /
                  pathType: Prefix
          tls:
            - secretName: shumoku-tls
              hosts:
                - shumoku.example.com
```

編集後に差分を確認し、同期します。`helmfile apply` を使う場合はHelm Diff pluginが
必要なため、このリポジトリの基本手順では `template` と `sync` を使用します。

```bash
helmfile template
helmfile sync
```

## StorageClassまたは既存PVCを指定する

StorageClassを指定する場合は `persistence.storageClass`、既存PVCを使う場合は
`persistence.existingClaim` を設定します。

```yaml
        persistence:
          enabled: true
          storageClass: fast-ssd
          size: 10Gi
```

既存PVCの例:

```yaml
        persistence:
          enabled: true
          existingClaim: shumoku-data
```

ShumokuはSQLiteを使用するため、通常は `replicaCount: 1` のまま運用してください。

## 更新

更新前にPVCのバックアップを取得します。その後、`helmfile.yaml` の `version` を
更新したいChartバージョンへ変更して同期します。`image.tag` を個別に指定しなければ、
Chartの `appVersion` と同じコンテナイメージが使われます。

```bash
helmfile template
helmfile sync
kubectl -n shumoku rollout status deployment/shumoku
```

## アンインストール

```bash
helmfile destroy
```

リリースを削除してもPVCと `shumoku-admin` Secretは残ります。データも完全に削除する
場合だけ、対象名を確認した上でPVCとSecretを明示的に削除してください。
