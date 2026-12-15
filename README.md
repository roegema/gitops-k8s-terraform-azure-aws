# Udemy course 'GitOps with Kubernetes (K8S), Terraform, Azure and AWS'

Shared variables (`CLUSTER`, `CONTEXT`) are defined in `config.sh` and sourced by every script. Passwords and tokens go in the git-ignored `secrets.sh`, which is also sourced by every script. Copy `secrets.sh.example` to `secrets.sh` to start.

All scripts are written to work on both macOS and Linux Mint.
Shell output formatting is shared through `shared.sh`.

## Run all phases at once

Run `./manage-infra-base.sh [deploy|plan|stop|undeploy]` (default: `deploy`) from the repo root. `deploy` chains all phases in order: create the kind cluster, set up the cluster with Terraform, and deploy ArgoCD. `stop` stops the cluster's running Docker nodes without deleting them or destroying Terraform resources; run `deploy` to start them again. `undeploy` reverses everything: it destroys the ArgoCD and infra resources with Terraform and then deletes the kind cluster (`kind delete cluster`). All phases are idempotent, so re-running is safe.

Requirements: Docker running, `kind`, `kubectl` and `tofu` (or `terraform`) installed.
The `stop` action only requires Docker.

## Create kind cluster

Run `00.kind/create-cluster.sh`. It creates the `gitops-lab` kind cluster, or starts it if it already exists, and sets the kube context to `kind-gitops-lab`.

Before starting the target cluster, the script stops the Docker nodes of all other kind clusters without deleting them. This also happens when running `./manage-infra-base.sh plan`; restart the other clusters when needed.

Requirements: Docker running, `kind`, `kubectl` and `tofu` (or `terraform`) installed.

## Setup cluster with terraform

Run `04.terraform-infra-repo/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It runs `init` and then the chosen command for `kind.tf`.

Requirements: `tofu` or `terraform` installed, and the `kind-gitops-lab` context present (run `00.kind/create-cluster.sh` first).

## Deploy ArgoCD to kind

Run `05.argocd-terraform-repo/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It installs ArgoCD in the `argocd` namespace and patches `argocd-server` to `NodePort`.

Requirements: same as the Terraform step above, with the cluster running.

The initial admin password is written to `ARGOCD_ADMIN_PASSWORD` in `secrets.sh` on apply. To read it again:

```
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

Open the UI with `kubectl -n argocd port-forward svc/argocd-server 8080:443`, then go to https://localhost:8080 (user `admin`).
