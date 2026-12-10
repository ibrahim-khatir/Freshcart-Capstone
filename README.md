# FreshCart on Kubernetes (local, production-shaped)

A small grocery app (web, API, PostgreSQL, batch jobs) running on a local multi-node
Kubernetes cluster. **Floci** plays the AWS account and **k3d** plays EKS. The repo is laid out
the way a real platform team organizes one, so what you learn here carries over to production.

## How the folders map to a real company

```
freshcart/
├── apps/                  APPLICATION CODE           -> in prod: one repo per service, owned by dev teams
│   ├── api/               Python API + Dockerfile
│   └── web/               static site on unprivileged nginx + Dockerfile
│
├── infra/                 INFRASTRUCTURE (Terraform)  -> "what the cloud gives us"
│   ├── modules/           reusable building blocks (ECR repo, S3 bucket)
│   ├── local/             Floci + k3d + Terraform pointed at Floci
│   └── prod/              where real VPC/EKS code would go (README explains)
│
├── platform/              CLUSTER-WIDE SETUP          -> owned by the platform team
│   ├── namespaces.yaml    namespaces + Pod Security levels
│   ├── rbac/              who can do what (developer, auditor, CI deployer)
│   ├── node-agent/        DaemonSet on every node
│   ├── network-policies/  default-deny for the platform namespace
│   └── tools/             on-demand helpers (load generator)
│
├── charts/freshcart/      HOW TO DEPLOY THE APP       -> a reusable template, no env specifics
│   ├── values.yaml        safe, production-shaped defaults
│   ├── files/             SQL + scripts shipped as ConfigMaps
│   └── templates/         grouped by component: api/ web/ db/ jobs/ network/
│
├── environments/          PER-ENVIRONMENT CONFIG      -> in prod: often a separate GitOps repo
│   ├── local/values.yaml  only what differs locally
│   └── prod/values.yaml   only what differs in prod (ALB, gp3, real ECR...)
│
├── scripts/               small helpers (secret creation, smoke test, request loop)
├── docs/                  architecture, learning path, runbook
└── Makefile               one entry point: `make up`, `make down`
```

The main idea is to **separate things that change for different reasons and at different
speeds**. App code changes daily, the chart changes when deployment shape changes, environment
values change per environment, and infra changes rarely. Keeping them apart is why production
repos look like this.

## Local vs. production

| Concern | Local (this repo) | Production (EKS) |
|---|---|---|
| AWS account | Floci on `localhost:4566` | real AWS account |
| Cluster | k3d: 1 control plane + 3 agents | EKS + managed node groups |
| Node groups | agents labelled `workload=general` / `workload=batch` (+ taint) | same labels/taint on Spot node groups |
| Image registry | Floci ECR, reached through a containerd mirror | ECR |
| Ingress / load balancer | Traefik (built into k3s) on `localhost:8080` | AWS Load Balancer Controller → ALB |
| Storage | `local-path` (node disk) | EBS CSI, encrypted gp3 |
| Network policies | enforced by k3s (kube-router) | VPC CNI network policy |
| Secrets | `kubectl create secret` by script | Secrets Manager + External Secrets |

The Helm chart is **identical** in both columns. Only `environments/<env>/values.yaml` changes.

## Prerequisites

Docker, [k3d](https://k3d.io) ≥ 5.6, kubectl, Helm 3, Terraform ≥ 1.6, curl, openssl.
About 4 GB of free RAM for the 4-node cluster.

## Quick start

```bash
make up        # floci -> terraform -> k3d cluster -> build/push images -> platform -> secret -> helm -> smoke test
open http://localhost:8080
make status    # what runs where
make down      # remove everything
```

`make up` is just these steps in order. Run them one by one the first time to see each layer:

```bash
make floci      # local AWS
make infra      # ECR repos + S3 bucket, via Terraform
make cluster    # k3d cluster; check the labels in the output
make images     # docker build + push to Floci ECR
make platform   # namespaces, RBAC, node agent
make secret     # DB password, created outside Git
make app        # helm upgrade --install
make smoke
```

**If pods show `ImagePullBackOff`**, the cluster couldn't pull from Floci through the mirror.
Run `make import` to load the images straight into the cluster nodes, then
`kubectl rollout restart deploy -n freshcart`. The images keep their production-style names,
so nothing else changes.

## Where to go next

Work through [docs/learning-path.md](docs/learning-path.md): self-healing, zero-downtime
releases, a broken release and rollback, autoscaling, node drains, network policies and RBAC,
each with commands. [docs/architecture.md](docs/architecture.md) has the diagram, and
[docs/runbook.md](docs/runbook.md) covers what to do when something breaks.
