# Argo CD の起点(bootstrap/)の確認。
SHELL := /bin/bash
.SHELLFLAGS := -eu -o pipefail -c
.DEFAULT_GOAL := help

# 確認用の値(実際の値は、root の Application が渡す)
LINT_VALUES := --set loanScreening.environmentsRepoURL=https://github.com/example/training-pfe-loan-screening-environments \
  --set loanScreening.registry=docker.io/example

# Helm。バージョンは training-pfe-workshop の versions.env に合わせる。CI でも同じバージョンを使うために bin/ に入れる
HELM_VERSION := v4.3.2
LOCALBIN := $(CURDIR)/bin
HELM := $(LOCALBIN)/helm-$(HELM_VERSION)

.PHONY: help
help: ## ターゲットの一覧を表示する
	@awk 'BEGIN {FS = ":.*##"} /^[a-zA-Z0-9_-]+:.*##/ { printf "  \033[36m%-10s\033[0m %s\n", $$1, $$2 }' $(MAKEFILE_LIST)

.PHONY: lint
lint: $(HELM) ## bootstrap/ をチェックする(helm lint と、テンプレートの展開)
	$(HELM) lint --strict bootstrap $(LINT_VALUES)
	$(HELM) template platform bootstrap --namespace argocd $(LINT_VALUES) > /dev/null
	@# プラットフォームの API を入れる場合(Ch5)と、開発者ポータルも入れる場合(Ch6)
	$(HELM) template platform bootstrap --namespace argocd $(LINT_VALUES) \
	  --set platformApis.enabled=true --set platformApis.registry=docker.io/example > /dev/null
	$(HELM) template platform bootstrap --namespace argocd $(LINT_VALUES) \
	  --set platformApis.enabled=true --set platformApis.registry=docker.io/example --set devPortal.tag=sha-0000000 > /dev/null
	@# Kyverno のルールを入れる場合
	$(HELM) template platform bootstrap --namespace argocd $(LINT_VALUES) \
	  --set policies.enabled=true --set policies.enforce=true --set policies.signatures.enabled=true --set policies.repoURL=https://github.com/example/training-pfe-platform-policies > /dev/null

$(HELM):
	mkdir -p $(LOCALBIN)
	os=$$(uname -s | tr '[:upper:]' '[:lower:]'); arch=$$(uname -m | sed -e 's/x86_64/amd64/' -e 's/aarch64/arm64/'); \
	  curl -fsSL "https://get.helm.sh/helm-$(HELM_VERSION)-$$os-$$arch.tar.gz" \
	  | tar -xz -C $(LOCALBIN) --strip-components=1 "$$os-$$arch/helm"
	mv $(LOCALBIN)/helm $@
