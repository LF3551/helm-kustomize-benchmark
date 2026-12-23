#!/usr/bin/env bash
# Render every service in every environment with one method.
#   scripts/render.sh helm|kustomize|kustomize-helm [outdir]
set -euo pipefail
cd "$(dirname "$0")/../generated"
method=$1
out=${2:-}
for env in dev staging prod; do
  for dir in kustomize/overlays/"$env"/*/; do
    svc=$(basename "$dir")
    case $method in
      helm) cmd=(helm template "$svc" ../chart/service -n "shop-$env" -f "helm/values/$env/$svc.yaml") ;;
      kustomize) cmd=(kustomize build "kustomize/overlays/$env/$svc") ;;
      kustomize-helm) cmd=(kustomize build --enable-helm "kustomize-helm/$env/$svc") ;;
    esac
    if [[ -n $out ]]; then
      mkdir -p "$out/$method/$env"
      "${cmd[@]}" >"$out/$method/$env/$svc.yaml"
    else
      "${cmd[@]}" >/dev/null
    fi
  done
done
