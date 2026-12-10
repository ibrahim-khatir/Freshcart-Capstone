# Architecture

```mermaid
flowchart LR
  user([Browser]) -->|localhost:8080| lb[k3d load balancer]
  lb --> traefik[Traefik ingress<br/>kube-system]

  subgraph general["general nodes (agent-0, agent-1)"]
    web1[web pod] & web2[web pod]
    api1[api pod] & api2[api pod]
    db[(postgres<br/>StatefulSet)]
  end

  subgraph batch["batch node (agent-2, tainted)"]
    migrate[migrate Job]
    report[report CronJob]
    backup[backup CronJob] --> bpvc[(backups PVC)]
  end

  traefik -->|/| web1 & web2
  traefik -->|/api| api1 & api2
  api1 & api2 --> db
  migrate & report & backup --> db

  subgraph floci["Floci (local AWS, localhost:4566)"]
    ecr[(ECR)]
    s3[(S3 backups bucket)]
  end
  ecr -. image pulls via containerd mirror .-> general & batch
```

## Request path

1. The browser hits `localhost:8080`. k3d forwards it to port 80 of the cluster, where Traefik listens.
2. The `freshcart` Ingress routes `/api/*` to the `freshcart-api` Service and everything else to `freshcart-web`.
3. Each Service load-balances to pods that are passing their **readiness** probe.
4. The API connects to `freshcart-db`, a **headless** Service, which resolves straight to the `freshcart-db-0` pod.

## Why each workload uses the controller it does

| Workload | Controller | Why |
|---|---|---|
| web, api | Deployment | stateless, interchangeable replicas, rolling updates |
| db | StatefulSet | stable name (`-0`), its own persistent volume that follows it |
| migrate | Job (Helm hook) | runs to completion once per install/upgrade |
| report, backup | CronJob | runs to completion on a schedule |
| node-agent | DaemonSet | exactly one per node, including tainted ones |

## Security layers

- **Pod Security Admission** (`restricted`) on the `freshcart` namespace blocks root and privileged pods.
- Every container runs as non-root with a read-only root filesystem, all capabilities dropped and the RuntimeDefault seccomp profile.
- No pod mounts a ServiceAccount token, because none of them call the Kubernetes API.
- NetworkPolicies start with default-deny. Only pods labelled `freshcart.io/db-access=true` can reach the database.
- The DB password exists only in a Kubernetes Secret created by a script, never in Git or values files.
