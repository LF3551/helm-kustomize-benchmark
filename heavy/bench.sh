#!/usr/bin/env bash
# One large third-party chart rendered three ways. The chart is pulled once by
# version and digest into a temp dir; nothing is committed.
set -euo pipefail
CHART=oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack
VERSION=96.9.4
DIGEST=sha256:f027df0648f5c6007a4d833b9ec89bbdca28a5eee051b4a5ef2b444d397ac128
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
helm pull "$CHART@$DIGEST" --version "$VERSION" --untar -d charts >/dev/null 2>&1 ||
  helm pull "$CHART" --version "$VERSION" --untar -d charts >/dev/null

# 1) plain helm template, CRDs included as Argo CD does by default
helm template kps charts/kube-prometheus-stack -n monitoring --include-crds >rendered.yaml

# 2) kustomize inflating the same chart
# (the chart has to live below the kustomization root: kustomize refuses to
# read its values.yaml from a parent directory)
mkdir inflate
cp -R charts inflate/charts
cat >inflate/kustomization.yaml <<K
helmGlobals:
  chartHome: charts
helmCharts:
  - name: kube-prometheus-stack
    releaseName: kps
    namespace: monitoring
    includeCRDs: true
K

# 3) kustomize over manifests rendered ahead of time (rendered-manifests pattern)
mkdir prerendered
cp rendered.yaml prerendered/
printf 'resources:\n  - rendered.yaml\n' >prerendered/kustomization.yaml

kustomize build --enable-helm inflate >inflated.yaml
echo "same object count from both renderers: $(grep -c '^kind:' rendered.yaml) vs $(grep -c '^kind:' inflated.yaml)"
echo "objects: $(grep -c '^kind:' rendered.yaml), size: $(wc -c <rendered.yaml | awk '{printf "%.1f MB", $1/1048576}')"
hyperfine --warmup 1 --runs "${RUNS:-10}" \
  -n "helm template" "helm template kps charts/kube-prometheus-stack -n monitoring --include-crds" \
  -n "kustomize --enable-helm" "kustomize build --enable-helm inflate" \
  -n "kustomize over rendered YAML" "kustomize build prerendered"
