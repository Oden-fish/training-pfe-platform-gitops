# training-pfe-platform-gitops

プラットフォームの構成要素を宣言する GitOps リポジトリ

Argo CD が読む設定のうち、プラットフォームチームが管理するものを置きます。いまは、Argo CD の起点(`bootstrap/`)だけがあります。Argo CD 本体と、Istio、CloudNativePG、Strimzi、Crossplane などの部品は、`training-pfe-workshop` の `make` で入れています。

```
root の Application(platform)        training-pfe-workshop の make gitops で作る
└── bootstrap/                        このリポジトリ(Helm chart)
    ├── AppProject loan-screening     アプリチームがデプロイしてよい範囲
    ├── ApplicationSet loan-screening 環境リポジトリの envs/<環境>/ ごとに Application を作る
    │   ├── loan-screening-dev
    │   ├── loan-screening-staging
    │   └── loan-screening-production
    └── (Crossplane が入っているとき)プラットフォームの API
        ├── Configuration platform-apis
        └── ClusterRole platform-apis:aggregate-to-crossplane
```

## bootstrap/

root の Application が、次の値を渡します。Owner やレジストリのパスは、このリポジトリには書きません(別の Organization に移すときに、書き換えずに済むようにするため)。

| 値 | 内容 |
|---|---|
| `loanScreening.environmentsRepoURL` | 環境リポジトリ(`training-pfe-loan-screening-environments`)の URL |
| `loanScreening.revision` | 環境リポジトリのブランチ(既定: `main`) |
| `loanScreening.registry` | chart とイメージの取得元(例: `docker.io/<namespace>`) |
| `platformApis.enabled` | プラットフォームの API を入れるか。`make gitops` が、クラスターに Crossplane が入っていれば `true` にする |
| `platformApis.registry` | プラットフォームの API のパッケージの取得元(例: `docker.io/<namespace>`) |

プラットフォームの API のバージョン(`platformApis.version`)は、`bootstrap/values.yaml` に書きます。API を更新するときは、ここを書き換える PR を出します。

### AppProject `loan-screening`

アプリチームが環境リポジトリで変えられる範囲を、プラットフォームチームが決めます。

- 取得元: 環境リポジトリと、アプリの chart(`oci://<registry>/loan-screening-application`)だけ
- デプロイ先: このクラスターの `loan-screening-*` の名前空間だけ
- クラスター全体に効くリソース: 名前空間だけ(Argo CD が作る)

### ApplicationSet `loan-screening`

環境リポジトリの `envs/*/environment.yaml` を読み、環境ごとに Application を作ります。

- chart のバージョンは `environment.yaml` の `chartVersion`、values は同じディレクトリの `values.yaml` です。
- 同じディレクトリに `infrastructure.yaml` があれば、そこに書いた XR(プラットフォームの API の `Database` など)も入れます。無い環境では何も入れません。
- 失敗したら、間隔を空けて 10 回までやり直します(プラットフォームの API がまだ入っていないときなど)。
- 名前空間 `loan-screening-<環境>` を作り、サービスメッシュ(Istio の ambient)に入れます。
- Git の内容と違っていたら、自動で合わせます(`prune`、`selfHeal`)。環境のディレクトリを消すと、その環境のリソースも消えます。

### プラットフォームの API

`training-pfe-platform-apis` の Configuration パッケージを入れます。Crossplane が、パッケージの XRD、Composition、関数を入れます。

- `Configuration` は、Git から消してもクラスターからは消しません(`Prune=false`、`Delete=false`)。消すと XRD が消え、それを使っている環境のデータサービスもすべて消えるためです。
- Crossplane は、Composition が作るリソース(CloudNativePG の `Cluster`、Strimzi の `Kafka` など)を扱う権限を持っていません。ClusterRole で与えます(パッケージには権限を入れられないため)。Composition で新しい種類のリソースを使うときは、ここに足します。

## 確認

```bash
make lint   # helm lint と、テンプレートの展開
```
