#!/usr/bin/env bash
# What a one-line chart version bump looks like after rendering, and whether
# rendering the same version twice is stable.
set -eu
CHART=oci://ghcr.io/prometheus-community/charts/kube-prometheus-stack
OLD=${OLD:-96.9.3}
NEW=${NEW:-96.9.4}
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
for v in "$OLD" "$NEW"; do
  helm pull "$CHART" --version "$v" --untar -d "c-$v" >/dev/null 2>&1
  helm template kps "c-$v/kube-prometheus-stack" -n monitoring --include-crds >"r-$v.yaml"
done
helm template kps "c-$NEW/kube-prometheus-stack" -n monitoring --include-crds >again.yaml

changed=$(diff "r-$OLD.yaml" "r-$NEW.yaml" | grep -c '^>' || true)
labels=$(diff "r-$OLD.yaml" "r-$NEW.yaml" | grep '^>' | grep -c -E 'chart:|app.kubernetes.io/version' || true)
echo "source diff: 1 line (targetRevision $OLD -> $NEW)"
echo "rendered diff: $changed lines changed, $labels of them version labels"
echo "what is left:"
diff "r-$OLD.yaml" "r-$NEW.yaml" | grep '^>' | grep -v -E 'chart:|app.kubernetes.io/version' |
  sed -E 's/(password: ).*/\1<random>/; s/(checksum\/secret: ).*/\1<hash>/'
echo
echo "same version rendered twice: $(diff "r-$NEW.yaml" again.yaml | grep -c '^>' || true) lines differ"
