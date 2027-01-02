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
    ├── (Kyverno が入っているとき)ルール
    │   ├── Application platform-policies             ラベル、root の禁止、イメージの取得元
    │   └── Application platform-policies-signatures  イメージの署名(公開鍵があるとき)
    └── (Crossplane が入っているとき)プラットフォームの API
        ├── Configuration platform-apis
        ├── ClusterRole platform-apis:aggregate-to-crossplane
        ├── Provider crossplane-contrib-provider-helm と ClusterProviderConfig in-cluster(Ch6)
        ├── EnvironmentConfig platform-settings(Ch6)
        └── 開発者ポータル bespoke-dev-portal(Ch6。devPortal.tag を書いたとき)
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
| `policies.enabled` | Kyverno のルールを入れるか。`make gitops` が、クラスターに Kyverno が入っていれば `true` にする |
| `policies.repoURL` | ルールのリポジトリ(`training-pfe-platform-policies`)の URL |
| `policies.signatures.enabled` | イメージの署名のルールを入れるか。`make gitops` が、公開鍵(ConfigMap `kyverno/cosign-public-key`)があれば `true` にする |

プラットフォームの API のバージョン(`platformApis.version`)は、`bootstrap/values.yaml` に書きます。API を更新するときは、ここを書き換える PR を出します。

### AppProject `loan-screening`

アプリチームが環境リポジトリで変えられる範囲を、プラットフォームチームが決めます。

- 取得元: 環境リポジトリと、アプリの chart(`oci://<registry>/loan-screening-application`)だけ
- デプロイ先: このクラスターの `loan-screening-*` の名前空間だけ
- クラスター全体に効くリソース: 名前空間だけ(Argo CD が作る)

### ApplicationSet `loan-screening`

環境リポジトリの `envs/*/environment.yaml` を読み、環境ごとに Application を作ります。

- chart のバージョンは `environment.yaml` の `chartVersion`、values は同じディレクトリの `values.yaml` です。
- 同じディレクトリに `infrastructure.yaml` か `infrastructure/*.yaml` があれば、そこに書いた XR(プラットフォームの API の `Database` など)も入れます。無い環境では何も入れません。
- 失敗したら、間隔を空けて 10 回までやり直します(プラットフォームの API がまだ入っていないときなど)。
- 名前空間 `loan-screening-<環境>` を作り、サービスメッシュ(Istio の ambient)に入れます。
- Git の内容と違っていたら、自動で合わせます(`prune`、`selfHeal`)。環境のディレクトリを消すと、その環境のリソースも消えます。
- 例外として、HTTPRoute の `weight` と、カナリアの間だけ増えるヘッダーのルール(`loan-portal-canary-header`)の違いは無視します。Argo Rollouts(Ch8)が書き換えるためです。違いのあるリソースだけを apply する(`ApplyOutOfSyncOnly`)ので、カナリアの途中で別の値を変えても、割合は戻りません。

### プラットフォームの API

`training-pfe-platform-apis` の Configuration パッケージを入れます。Crossplane が、パッケージの XRD、Composition、関数を入れます。

- `Configuration` は、Git から消してもクラスターからは消しません(`Prune=false`、`Delete=false`)。消すと XRD が消え、それを使っている環境のデータサービスもすべて消えるためです。
- Crossplane は、Composition が作るリソース(CloudNativePG の `Cluster`、Strimzi の `Kafka` など)を扱う権限を持っていません。ClusterRole で与えます(パッケージには権限を入れられないため)。Composition で新しい種類のリソースを使うときは、ここに足します。

### Kyverno のルール

`training-pfe-platform-policies` のルールを、タグを指定して入れます。ルールの対象は `loan-screening-*` の名前空間(与信審査アプリの環境)だけです。次の値は、`bootstrap/values.yaml` を書き換える PR で変えます。

| 値 | 内容 |
|---|---|
| `policies.revision` | ルールのバージョン(タグ)。環境リポジトリの `Makefile` の `POLICIES_VERSION` とそろえる |
| `policies.enforce` | `false` は違反を記録するだけ(Audit)、`true` は止める(Deny) |
| `policies.signatures.enforce` | 署名のルールの、同じ設定。3 つの環境のイメージがすべて署名済みになってから `true` にする |

イメージの取得元(ルールの設定の `appRegistry`)には、`loanScreening.registry` を差し込みます。

### 開発環境(Ch6)

`training-pfe-platform-apis` の `Environment`(vCluster と与信審査アプリの開発環境)が使うものを入れます。`platformApis.enabled` のときだけ入れます。

| リソース | 内容 | 値 |
|---|---|---|
| `Provider` `crossplane-contrib-provider-helm` | Crossplane から Helm の chart を入れる。vCluster と、vCluster の中のアプリを入れる | `providerHelm.version`(`platform-apis` の `dependsOn` とそろえる) |
| `DeploymentRuntimeConfig` `provider-helm` | provider-helm の設定。状態を確かめる間隔を 1 分にする(既定の 10 分では、更新の反映が遅いため) | |
| `ClusterRoleBinding` `provider-helm-cluster-admin` | provider-helm に cluster-admin を与える。vCluster の chart が ClusterRole などを作るため | |
| `ClusterProviderConfig` `in-cluster` | provider-helm が、このクラスターに chart を入れるときの設定 | |
| `EnvironmentConfig` `platform-settings` | Composition が読む、クラスターごとの設定。`environment.registry` には `loanScreening.registry` を入れる | `platformSettings`(アプリの chart の既定のバージョン、Gateway、ホスト名。クラウドの Composition を使うときは `aws` や `gcp` も) |
| 開発者ポータル(名前空間 `dev-portal`) | `training-pfe-bespoke-dev-portal-service`。`http://<devPortal.hostname>:8080/` で開く。権限は、名前空間と `Environment` の作成・削除と、片付けの判断に使う一覧だけ | `devPortal.tag`(空なら入れない)、`devPortal.hostname`、`devPortal.namespacePrefix` |

ポータルのイメージのタグ(`devPortal.tag`)は、`training-pfe-bespoke-dev-portal-service` の CI が push した `sha-<短い SHA>` を書く PR で更新します。

## 確認

```bash
make lint   # helm lint と、テンプレートの展開
```
