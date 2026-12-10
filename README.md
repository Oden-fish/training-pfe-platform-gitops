# training-pfe-platform-gitops

プラットフォームの構成要素を宣言する GitOps リポジトリ

Argo CD が読む設定のうち、プラットフォームチームが管理するものを置きます。いまは、Argo CD の起点(`bootstrap/`)だけがあります。Argo CD 本体と、Istio、CloudNativePG、Strimzi などの部品は、`training-pfe-workshop` の `make` で入れています。

```
root の Application(platform)        training-pfe-workshop の make gitops で作る
└── bootstrap/                        このリポジトリ(Helm chart)
    ├── AppProject loan-screening     アプリチームがデプロイしてよい範囲
    └── ApplicationSet loan-screening 環境リポジトリの envs/<環境>/ ごとに Application を作る
        ├── loan-screening-dev
        ├── loan-screening-staging
        └── loan-screening-production
```

## bootstrap/

root の Application が、次の値を渡します。Owner やレジストリのパスは、このリポジトリには書きません(別の Organization に移すときに、書き換えずに済むようにするため)。

| 値 | 内容 |
|---|---|
| `loanScreening.environmentsRepoURL` | 環境リポジトリ(`training-pfe-loan-screening-environments`)の URL |
| `loanScreening.revision` | 環境リポジトリのブランチ(既定: `main`) |
| `loanScreening.registry` | chart とイメージの取得元(例: `docker.io/<namespace>`) |

### AppProject `loan-screening`

アプリチームが環境リポジトリで変えられる範囲を、プラットフォームチームが決めます。

- 取得元: 環境リポジトリと、アプリの chart(`oci://<registry>/loan-screening-application`)だけ
- デプロイ先: このクラスターの `loan-screening-*` の名前空間だけ
- クラスター全体に効くリソース: 名前空間だけ(Argo CD が作る)

### ApplicationSet `loan-screening`

環境リポジトリの `envs/*/environment.yaml` を読み、環境ごとに Application を作ります。

- chart のバージョンは `environment.yaml` の `chartVersion`、values は同じディレクトリの `values.yaml` です。
- 名前空間 `loan-screening-<環境>` を作り、サービスメッシュ(Istio の ambient)に入れます。
- Git の内容と違っていたら、自動で合わせます(`prune`、`selfHeal`)。環境のディレクトリを消すと、その環境のリソースも消えます。

## 確認

```bash
make lint   # helm lint と、テンプレートの展開
```
