#!/usr/bin/env bash
# Four ordinary mistakes, and which step notices each one.
# Columns: the renderer alone, then the renderer's output piped to kubeconform -strict.
set -uo pipefail
root=$(cd "$(dirname "$0")/../.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
chart=$root/chart/service
good=$root/generated/helm/values/prod/svc-01.yaml
[[ -f $good ]] || { echo "run python3 gen.py first"; exit 1; }

check() { # label, command...
  local label=$1; shift
  local render conform
  if "$@" >"$tmp/out.yaml" 2>"$tmp/err"; then render="renders"; else render="FAILS"; fi
  if [[ $render == renders ]]; then
    if kubeconform -strict -summary "$tmp/out.yaml" >"$tmp/kc" 2>&1; then conform="passes"; else conform="FAILS"; fi
  else conform="-"; fi
  printf '%-58s %-8s %s\n' "$label" "$render" "$conform"
}

printf '%-58s %-8s %s\n' "mistake" "render" "kubeconform -strict"

# 1. misspelled values key: replcias instead of replicas
sed 's/^replicas:/replcias:/' "$good" >"$tmp/typo.yaml"
check "helm: misspelled values key" helm template s "$chart" -f "$tmp/typo.yaml"
cp -R "$chart" "$tmp/chart-schema"; cp "$root/traps/errors/values.schema.json" "$tmp/chart-schema/"
check "helm + values.schema.json: misspelled values key" helm template s "$tmp/chart-schema" -f "$tmp/typo.yaml"

# 2. wrong type: replicas: three
sed 's/^replicas:.*/replicas: three/' "$good" >"$tmp/type.yaml"
check "helm: replicas: three" helm template s "$chart" -f "$tmp/type.yaml"
check "helm + values.schema.json: replicas: three" helm template s "$tmp/chart-schema" -f "$tmp/type.yaml"

# kustomize cases start from a copy of one overlay
k() { rm -rf "$tmp/k"; mkdir -p "$tmp/k"; cp -R "$root/generated/kustomize/base/svc-01" "$tmp/k/base"; cat >"$tmp/k/kustomization.yaml"; }

# 3. misspelled field in a strategic merge patch: resorces
k <<'K'
resources: [base]
patches:
  - patch: |-
      apiVersion: apps/v1
      kind: Deployment
      metadata: { name: svc-01 }
      spec:
        template:
          spec:
            containers:
              - name: app
                resorces: { limits: { memory: 1Gi } }
K
check "kustomize: misspelled field in a patch" kustomize build "$tmp/k"

# 4. wrong type in a patch
k <<'K'
resources: [base]
patches:
  - target: { kind: Deployment, name: svc-01 }
    patch: |-
      - op: replace
        path: /spec/replicas
        value: three
K
check "kustomize: replicas: three" kustomize build "$tmp/k"

# 5. patch aimed at a resource that does not exist
k <<'K'
resources: [base]
patches:
  - target: { kind: Deployment, name: svc-99 }
    patch: |-
      - op: replace
        path: /spec/replicas
        value: 5
K
check "kustomize: patch target does not exist (target selector)" kustomize build "$tmp/k"
k <<'K'
resources: [base]
patches:
  - patch: |-
      apiVersion: apps/v1
      kind: Deployment
      metadata: { name: svc-99 }
      spec: { replicas: 5 }
K
check "kustomize: patch target does not exist (named patch)" kustomize build "$tmp/k"
