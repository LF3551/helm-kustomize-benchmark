#!/usr/bin/env bash
# Same throwaway cluster, but Argo CD itself is installed from its Helm chart.
set -euo pipefail
CHART_VERSION=${CHART_VERSION:-10.20.13}
kind create cluster --name helm-kustomize --wait 120s
helm repo add argo https://argoproj.github.io/argo-helm
helm install argocd argo/argo-cd --version "$CHART_VERSION" -n argocd --create-namespace --wait
kubectl config set-context --current --namespace=argocd
helm list -A
