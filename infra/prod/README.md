# infra/prod — what would live here on real AWS

This folder is intentionally empty of code. It shows where production infrastructure goes
so the layout matches a real team's repo. Locally, `infra/local/` plays this role.

| File (in a real repo) | What it creates | Local stand-in |
|---|---|---|
| `backend.tf` | S3 bucket + state locking for Terraform state | local `terraform.tfstate` (git-ignored) |
| `providers.tf` | AWS provider using your SSO role, no endpoint overrides | Floci endpoints in `infra/local/providers.tf` |
| `vpc.tf` | VPC, 2 AZs, public + private subnets, 1 NAT gateway | Docker network `freshcart-net` |
| `eks.tf` | EKS cluster, managed node groups `general` and `batch` (Spot) | `infra/local/k3d-cluster.yaml` |
| `iam-irsa.tf` | IAM roles for ServiceAccounts (EBS CSI, LB controller, backup job) | not emulated |
| `main.tf` | the same `../modules/ecr-repository` and `../modules/backup-bucket` | identical modules |

The key idea: **modules are shared, environments are thin.** `local` and `prod` call the
same modules with different inputs. Only the provider and the environment-specific values differ.
