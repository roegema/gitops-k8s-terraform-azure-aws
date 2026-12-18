#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../secrets.sh"
source "${SCRIPT_DIR}/../shared.sh"
export TF_VAR_kube_context="${CONTEXT}"
export TF_VAR_argocd_host="${ARGOCD_HOST}"

ACTION="${1:-apply}"
case "${ACTION}" in
  plan|apply|destroy) ;;
  *) SetError "Usage: $0 [plan|apply|destroy]"; exit 1 ;;
esac

if command -v tofu >/dev/null 2>&1; then
  TF="tofu"
elif command -v terraform >/dev/null 2>&1; then
  TF="terraform"
else
  SetError "Neither OpenTofu (tofu) nor Terraform is installed."
  exit 1
fi

if ! contexts=$(kubectl config get-contexts -o name); then
  SetError "Could not list kube contexts."
  exit 1
fi
if ! grep -Fxq -- "${CONTEXT}" <<< "${contexts}"; then
  SetError "Kube context '${CONTEXT}' not found, run 00.kind/create-cluster.sh first."
  exit 1
fi

wait_for_argocd_password() {
  if ! kubectl --context "${CONTEXT}" -n argocd rollout status deployment/argocd-server --timeout=300s >&2; then
    SetError "argocd-server not ready; inspect with 'kubectl -n argocd get pods'."
    return 1
  fi
  local password=""
  for _ in $(seq 1 12); do
    password=$(kubectl --context "${CONTEXT}" -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' 2>/dev/null | base64 -d || true)
    if [[ -n "${password}" ]]; then
      printf '%s' "${password}"
      return 0
    fi
    sleep 5
  done
  return 1
}

cd "${SCRIPT_DIR}"
"${TF}" init -input=false
if [[ "${ACTION}" == "plan" ]]; then
  "${TF}" plan
else
  "${TF}" "${ACTION}" -auto-approve
fi

if [[ "${ACTION}" == "apply" ]]; then
  password=$(wait_for_argocd_password) || { SetError "ArgoCD initial admin secret not found."; exit 1; }
  secrets="${SCRIPT_DIR}/../secrets.sh"
  tmp=$(mktemp)
  grep -v '^export ARGOCD_ADMIN_PASSWORD=' "${secrets}" > "${tmp}" || true
  printf 'export ARGOCD_ADMIN_PASSWORD="%s"\n' "${password}" >> "${tmp}"
  mv "${tmp}" "${secrets}"
  SetInfo "ARGOCD_ADMIN_PASSWORD written to secrets.sh"
  SetInfo "Open ArgoCD: https://${ARGOCD_HOST} (add '127.0.0.1 ${ARGOCD_HOST}' to /etc/hosts, user 'admin')"
fi
