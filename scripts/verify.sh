#!/usr/bin/env bash
# Prove the three methods produce the same objects. Helm output is passed
# through `kustomize build` once so key order and formatting are comparable.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
for m in helm kustomize kustomize-helm; do "$root/scripts/render.sh" "$m" "$tmp"; done
fail=0
count=0
for f in "$tmp"/helm/*/*.yaml; do
  rel=${f#"$tmp"/helm/}
  d=$(mktemp -d "$tmp/n.XXXX")
  cp "$f" "$d/r.yaml"
  printf 'resources:\n  - r.yaml\n' >"$d/kustomization.yaml"
  kustomize build "$d" >"$d/canon.yaml"
  for m in kustomize kustomize-helm; do
    if ! diff -q "$d/canon.yaml" "$tmp/$m/$rel" >/dev/null; then
      echo "DIFF helm vs $m: $rel"
      fail=1
    fi
  done
  count=$((count + 1))
done
objects=$(cat "$tmp"/kustomize/*/*.yaml | grep -c '^kind:')
echo "compared $count renders, $objects objects per method, mismatch=$fail"
exit $fail
