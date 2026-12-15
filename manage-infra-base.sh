#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"
source "${SCRIPT_DIR}/secrets.sh"

ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|plan|undeploy) ;;
  *) echo "Usage: $0 [deploy|plan|undeploy]" >&2; exit 1 ;;
esac

if ! docker info >/dev/null 2>&1; then
  echo "Error: Docker is not running." >&2
  exit 1
fi

for tool in kind kubectl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "Error: '${tool}' is not installed." >&2
    exit 1
  fi
done

if ! command -v tofu >/dev/null 2>&1 && ! command -v terraform >/dev/null 2>&1; then
  echo "Error: neither opentofu (tofu) nor terraform is installed." >&2
  exit 1
fi

if [[ "${ACTION}" == "undeploy" ]]; then
  if kubectl config get-contexts -o name 2>/dev/null | grep -qx "${CONTEXT}"; then
    echo "==> Phase 1/3: destroy ArgoCD (terraform)"
    "${SCRIPT_DIR}/05.argocd-terraform-repo/terraform-kind.sh" destroy

    echo "==> Phase 2/3: destroy terraform infra"
    "${SCRIPT_DIR}/04.terraform-infra-repo/terraform-kind.sh" destroy
  else
    echo "==> Context '${CONTEXT}' not found, skipping terraform destroy"
  fi

  echo "==> Phase 3/3: delete kind cluster '${CLUSTER}'"
  if kind get clusters 2>/dev/null | grep -qx "${CLUSTER}"; then
    kind delete cluster --name "${CLUSTER}"
  else
    echo "Cluster '${CLUSTER}' does not exist, nothing to delete."
  fi

  echo "==> Done. Cluster '${CLUSTER}' is removed."
  exit 0
fi

TF_ACTION="apply"
if [[ "${ACTION}" == "plan" ]]; then
  TF_ACTION="plan"
fi

echo "==> Phase 1/3: create/start kind cluster '${CLUSTER}'"
"${SCRIPT_DIR}/00.kind/create-cluster.sh"

echo "==> Phase 2/3: terraform infra (${TF_ACTION})"
"${SCRIPT_DIR}/04.terraform-infra-repo/terraform-kind.sh" "${TF_ACTION}"

echo "==> Phase 3/3: deploy ArgoCD (${TF_ACTION})"
"${SCRIPT_DIR}/05.argocd-terraform-repo/terraform-kind.sh" "${TF_ACTION}"

echo "==> Done. Open ArgoCD: kubectl -n argocd port-forward svc/argocd-server 8080:443, then https://localhost:8080 (user 'admin')"
