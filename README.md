# Helm vs Kustomize in Argo CD: render benchmark and trap reproductions

Code behind the article:

- **English:** [Kustomize vs Helm in Argo CD](https://www.alekseialeinikov.com/en/blog/topics/devops/kustomize-vs-helm-argo-cd)
- **Deutsch:** [Kustomize vs. Helm in Argo CD](https://www.alekseialeinikov.com/de/blog/topics/devops/kustomize-vs-helm-argo-cd-vergleich)

Everything here is synthetic: service names, registry and values are examples.

## What is inside

| Path | Question it answers |
|---|---|
| `gen.py`, `chart/`, `scripts/` | The same 10 services in 3 environments, written as a Helm chart, as Kustomize overlays, and as Kustomize `helmCharts`. Are the results identical, and how long does each render take? |
| `heavy/bench.sh` | One large third-party chart (`kube-prometheus-stack`, pinned by version and digest) rendered three ways. |
| `heavy/diff.sh` | What a one-line chart version bump looks like after rendering, and whether two renders of the same version match. |
| `traps/crd-list/` | The same strategic merge patch on a `Deployment` and on an Argo Rollouts `Rollout`. |
| `traps/errors/run.sh` | Four ordinary mistakes and which step notices them: the renderer, `values.schema.json`, or `kubeconform -strict`. |
| `argocd/` | A kind cluster with a pinned Argo CD and four Applications: a chart with Helm hooks, a Kustomize directory that inflates a chart, a multi-source Application, and the large chart. |

## Requirements

`helm` 4.x, `kustomize` 5.x, `kubeconform`, `hyperfine`, Python 3.9+ (standard library only).
For `argocd/`: Docker, `kind`, `kubectl`, the `argocd` CLI. Versions used for the article are in `config.json`.

## Run

```bash
python3 gen.py              # writes generated/ (git-ignored)
scripts/verify.sh           # the three methods must render the same objects
scripts/bench.sh            # wall time and peak memory
heavy/bench.sh
heavy/diff.sh
traps/errors/run.sh
kustomize build --load-restrictor LoadRestrictionsNone traps/crd-list/strategic
kustomize build --load-restrictor LoadRestrictionsNone traps/crd-list/json6902
```

Argo CD part:

```bash
argocd/setup.sh
kubectl apply -f argocd/apps/
argocd --core app sync helm-hooks
helm list -A                                   # empty: Argo CD created no Helm release
kubectl -n demo-helm get configmap helm-hooks-config -o yaml
kind delete cluster --name helm-kustomize
```

## Method notes

- Timing is `hyperfine` with 2 warm-up runs and 10 measured runs. One run renders all 30 targets one after another, each in its own process.
- Helm output is passed once through `kustomize build` before comparison, so key order and formatting match. `scripts/verify.sh` fails on any difference.
- Absolute numbers depend on the machine. Compare the ratios and re-run locally.
