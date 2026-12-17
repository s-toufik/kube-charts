SHELL         := bash
.SHELLFLAGS   := -eu -o pipefail -c
.DEFAULT_GOAL := help

REGISTRY ?= oci://ghcr.io/s-toufik/charts
KUBECONFORM = kubeconform -strict -summary -kubernetes-version 1.37.0 -ignore-missing-schemas \
	-schema-location default \
	-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
CHARTS = $(patsubst charts/%/Chart.yaml,%,$(wildcard charts/*/Chart.yaml))

.PHONY: help
help: ## List the targets
	@grep -hE '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-10s %s\n", $$1, $$2}'

.PHONY: check
check: ## Lint every chart with each of its ci/ values, render it and validate the manifests
	@for chart in $(CHARTS); do \
		for values in charts/$$chart/ci/*.yaml; do \
			echo "==> $$chart with $$(basename $$values)"; \
			helm lint --strict charts/$$chart -f $$values >/dev/null; \
			helm template example charts/$$chart -f $$values | $(KUBECONFORM); \
		done; \
	done

.PHONY: publish
publish: ## Push the chart versions the registry does not have yet
	@for chart in $(CHARTS); do \
		version=$$(yq '.version' charts/$$chart/Chart.yaml); \
		if helm show chart $(REGISTRY)/$$chart --version $$version >/dev/null 2>&1; then \
			echo "$$chart $$version is already published"; \
		else \
			helm package charts/$$chart --destination dist >/dev/null; \
			helm push dist/$$chart-$$version.tgz $(REGISTRY); \
		fi; \
	done
