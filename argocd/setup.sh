#!/usr/bin/env bash
# A throwaway kind cluster with a pinned Argo CD. Delete it with:
#   kind delete cluster --name helm-kustomize
set -euo pipefail
ARGOCD_VERSION=${ARGOCD_VERSION:-v3.6.7}
kind create cluster --name helm-kustomize --wait 120s
kubectl create namespace argocd
kubectl apply -n argocd --server-side \
  -f "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=300s
kubectl -n argocd rollout status deploy/argocd-server --timeout=300s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s
kubectl config set-context --current --namespace=argocd
echo "ready. Apply the Applications in argocd/apps and drive them with: argocd --core app sync <name>"
