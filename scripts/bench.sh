#!/usr/bin/env bash
# Wall time (hyperfine) and peak memory (/usr/bin/time) for the three methods.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
runs=${RUNS:-10}
hyperfine --warmup 2 --runs "$runs" \
  -n helm "scripts/render.sh helm" \
  -n kustomize "scripts/render.sh kustomize" \
  -n kustomize-helm "scripts/render.sh kustomize-helm"

echo
echo "peak RSS of a single render (prod/svc-01):"
cd generated
rss() { # macOS prints bytes, Linux prints kilobytes
  if [[ $(uname) == Darwin ]]; then
    /usr/bin/time -l "$@" 2>&1 >/dev/null | awk '/maximum resident set size/ {printf "%.0f MiB\n", $1/1048576}'
  else
    /usr/bin/time -v "$@" 2>&1 >/dev/null | awk -F: '/Maximum resident set size/ {printf "%.0f MiB\n", $2/1024}'
  fi
}
printf '  helm template            '; rss helm template svc-01 ../chart/service -n shop-prod -f helm/values/prod/svc-01.yaml
printf '  kustomize build          '; rss kustomize build kustomize/overlays/prod/svc-01
printf '  kustomize --enable-helm  '; rss kustomize build --enable-helm kustomize-helm/prod/svc-01
