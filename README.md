# Udemy course 'GitOps with Kubernetes (K8S), Terraform, Azure and AWS'

Shared variables (`CLUSTER`, `CONTEXT`) are defined in `config.sh` and sourced by every script. Passwords and tokens go in the git-ignored `secrets.sh`, which is also sourced by every script. Copy `secrets.sh.example` to `secrets.sh` to start.

All scripts are written to work on both macOS and Linux Mint.
Shell output formatting is shared through `shared.sh`.

## Run all phases at once

Run `./manage-infra-base.sh [deploy|plan|stop|undeploy]` (default: `deploy`) from the repo root. `deploy` chains all phases in order: create the kind cluster, set up the cluster with Terraform, deploy ArgoCD, and deploy the GitHub Actions Runner Controller. `stop` stops the cluster's running Docker nodes without deleting them or destroying Terraform resources; run `deploy` to start them again. `undeploy` reverses everything: it destroys the runner controller, ArgoCD and infra resources with Terraform and then deletes the kind cluster (`kind delete cluster`). All phases are idempotent, so re-running is safe.

Requirements: Docker running, `kind`, `kubectl` and `tofu` (or `terraform`) installed.
The `stop` action only requires Docker.

## Create kind cluster

Run `00.kind/create-cluster.sh`. It creates the `gitops-lab` kind cluster using `00.kind/kind.yaml`, or starts it if it already exists, and sets the kube context to `kind-gitops-lab`. This step does not run Terraform.

Before starting the target cluster, the script stops the Docker nodes of all other kind clusters without deleting them. This also happens when running `./manage-infra-base.sh plan`; restart the other clusters when needed.

New clusters map localhost ports 80 and 443 to the control-plane node for ingress. These ports must be available; rootless Docker may require additional configuration for ports below 1024. Existing clusters do not acquire new port mappings: recreate the cluster after backing up any data that must be kept.

Requirements: Docker running, `kind` and `kubectl` installed.

## Setup cluster with terraform

Run `04.terraform-infra-repo/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It runs `init` and then the chosen command for `kind.tf`. Terraform installs the Traefik Ingress controller and routes `http://demo.localhost/` to the demo NGINX service. HTTPS port 443 is available for future TLS routes; no certificate is configured.

Traefik is enabled by default via `TRAEFIK_ENABLED` in `config.sh`; its Terraform resources and chart settings are in `traefik.tf` and `traefik-values.yaml`. Set `TRAEFIK_ENABLED="false"` and apply to remove Traefik, its namespace and the demo Ingress. The NGINX deployment and service remain, but the demo is no longer reachable through Traefik. Review the plan before applying: deleting the Traefik namespace also removes any other resources in it.

Requirements: `tofu` or `terraform` installed, and the `kind-gitops-lab` context present (run `00.kind/create-cluster.sh` first).

## Deploy ArgoCD to kind

Run `05.argocd-terraform-repo/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It installs ArgoCD in the `argocd` namespace and patches `argocd-server` to `NodePort`.

Requirements: same as the Terraform step above, with the cluster running.

The initial admin password is written to `ARGOCD_ADMIN_PASSWORD` in `secrets.sh` on apply. To read it again:

```
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d
```

Open the UI at https://argocd.test.com (user `admin`). Add `127.0.0.1 argocd.test.com` to `/etc/hosts` first. Traefik serves it on port 80 through the `argocd-server` Ingress.

## Deploy GitHub Actions Runner Controller

Run `06.gha-runner/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It installs `gha-runner-scale-set-controller` in the `arc-systems` namespace and one runner scale set in `arc-runners`. The chart version, namespaces and runner label (`self-hosted`) are set in `config.sh`.

Before the first apply, set `GITHUB_CONFIG_URL` in `config.sh` to your repo or org URL, and `GITHUB_TOKEN_RUNNERS` in `secrets.sh` to a GitHub PAT. The script stops with an error if either is missing or still a placeholder.

Requirements: `tofu` or `terraform` installed, `kind-gitops-lab` context present, cluster running.
