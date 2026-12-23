#!/usr/bin/env python3
"""Generate the same workload three ways: Helm chart, Kustomize overlays,
Kustomize + helmCharts. Standard library only.

    python3 gen.py            # 10 services x 3 environments
    python3 gen.py --services 3
"""
import argparse
import json
import pathlib
import shutil

ROOT = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "generated"
CFG = json.loads((ROOT / "config.json").read_text())
ENVS = CFG["environments"]


def service(i):
    return {"name": f"svc-{i:02d}", "port": 8000 + i}


def values(svc, env):
    e = ENVS[env]
    return f"""name: {svc['name']}
port: {svc['port']}
image:
  repository: registry.example.com/shop/{svc['name']}
  tag: "{e['tag']}"
replicas: {e['replicas']}
logLevel: {e['logLevel']}
resources:
  cpu: {e['cpu']}
  memory: {e['memory']}
autoscaling:
  maxReplicas: {e['maxReplicas']}
"""


def base(svc):
    n, p = svc["name"], svc["port"]
    d = ENVS["dev"]
    return {
        "serviceaccount.yaml": f"""apiVersion: v1
kind: ServiceAccount
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
""",
        "configmap.yaml": f"""apiVersion: v1
kind: ConfigMap
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
data:
  LOG_LEVEL: {d['logLevel']}
  PORT: "{p}"
""",
        "service.yaml": f"""apiVersion: v1
kind: Service
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
spec:
  selector:
    app.kubernetes.io/name: {n}
  ports:
    - name: http
      port: 80
      targetPort: http
""",
        "deployment.yaml": f"""apiVersion: apps/v1
kind: Deployment
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
spec:
  replicas: {d['replicas']}
  selector:
    matchLabels:
      app.kubernetes.io/name: {n}
  template:
    metadata:
      labels:
        app.kubernetes.io/name: {n}
    spec:
      serviceAccountName: {n}
      containers:
        - name: app
          image: registry.example.com/shop/{n}:{d['tag']}
          ports:
            - name: http
              containerPort: {p}
          envFrom:
            - configMapRef:
                name: {n}
          resources:
            requests:
              cpu: {d['cpu']}
              memory: {d['memory']}
            limits:
              memory: {d['memory']}
          readinessProbe:
            httpGet:
              path: /healthz
              port: http
""",
        "hpa.yaml": f"""apiVersion: autoscaling/v2
kind: HorizontalPodAutoscaler
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
spec:
  scaleTargetRef:
    apiVersion: apps/v1
    kind: Deployment
    name: {n}
  minReplicas: {d['replicas']}
  maxReplicas: {d['maxReplicas']}
  metrics:
    - type: Resource
      resource:
        name: cpu
        target:
          type: Utilization
          averageUtilization: 70
""",
        "pdb.yaml": f"""apiVersion: policy/v1
kind: PodDisruptionBudget
metadata:
  name: {n}
  labels:
    app.kubernetes.io/name: {n}
spec:
  maxUnavailable: 1
  selector:
    matchLabels:
      app.kubernetes.io/name: {n}
""",
    }


def overlay(svc, env):
    n, e = svc["name"], ENVS[env]
    return f"""apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: shop-{env}
resources:
  - ../../../base/{n}
images:
  - name: registry.example.com/shop/{n}
    newTag: "{e['tag']}"
replicas:
  - name: {n}
    count: {e['replicas']}
patches:
  - target:
      kind: ConfigMap
      name: {n}
    patch: |-
      - op: replace
        path: /data/LOG_LEVEL
        value: {e['logLevel']}
  - target:
      kind: Deployment
      name: {n}
    patch: |-
      - op: replace
        path: /spec/template/spec/containers/0/resources/requests/cpu
        value: {e['cpu']}
      - op: replace
        path: /spec/template/spec/containers/0/resources/requests/memory
        value: {e['memory']}
      - op: replace
        path: /spec/template/spec/containers/0/resources/limits/memory
        value: {e['memory']}
  - target:
      kind: HorizontalPodAutoscaler
      name: {n}
    patch: |-
      - op: replace
        path: /spec/minReplicas
        value: {e['replicas']}
      - op: replace
        path: /spec/maxReplicas
        value: {e['maxReplicas']}
"""


def kustomize_helm(svc, env):
    n = svc["name"]
    return f"""apiVersion: kustomize.config.k8s.io/v1beta1
kind: Kustomization
namespace: shop-{env}
helmGlobals:
  chartHome: ../../../../chart
helmCharts:
  - name: service
    releaseName: {n}
    namespace: shop-{env}
    valuesFile: values.yaml
"""


def write(path, text):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--services", type=int, default=CFG["services"])
    args = ap.parse_args()
    shutil.rmtree(OUT, ignore_errors=True)
    for i in range(1, args.services + 1):
        svc = service(i)
        for fname, text in base(svc).items():
            write(OUT / "kustomize/base" / svc["name"] / fname, text)
        write(
            OUT / "kustomize/base" / svc["name"] / "kustomization.yaml",
            "apiVersion: kustomize.config.k8s.io/v1beta1\nkind: Kustomization\nresources:\n"
            + "".join(f"  - {f}\n" for f in sorted(base(svc))),
        )
        for env in ENVS:
            write(OUT / "helm/values" / env / f"{svc['name']}.yaml", values(svc, env))
            write(OUT / "kustomize/overlays" / env / svc["name"] / "kustomization.yaml", overlay(svc, env))
            write(OUT / "kustomize-helm" / env / svc["name"] / "kustomization.yaml", kustomize_helm(svc, env))
            # kustomize refuses files outside the kustomization root, so the values sit next to it
            write(OUT / "kustomize-helm" / env / svc["name"] / "values.yaml", values(svc, env))
    print(f"generated {args.services} services x {len(ENVS)} environments in {OUT}")


if __name__ == "__main__":
    main()
