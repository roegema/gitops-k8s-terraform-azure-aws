#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"
source "${SCRIPT_DIR}/secrets.sh"

ACTION="${1:-apply}"
case "${ACTION}" in
  plan|apply) ;;
  *) echo "Usage: $0 [plan|apply]" >&2; exit 1 ;;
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

echo "==> Phase 1/3: create/start kind cluster '${CLUSTER}'"
"${SCRIPT_DIR}/create-cluster.sh"

echo "==> Phase 2/3: terraform infra (${ACTION})"
"${SCRIPT_DIR}/terraform-infra-repo/terraform-kind.sh" "${ACTION}"

echo "==> Phase 3/3: deploy ArgoCD (${ACTION})"
"${SCRIPT_DIR}/argocd-terraform-repo/terraform-kind.sh" "${ACTION}"

echo "==> Done. Open ArgoCD: kubectl -n argocd port-forward svc/argocd-server 8080:443, then https://localhost:8080 (user 'admin')"
