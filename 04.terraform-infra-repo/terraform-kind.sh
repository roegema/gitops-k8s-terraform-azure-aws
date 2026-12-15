#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../secrets.sh"
export TF_VAR_kube_context="${CONTEXT}"

ACTION="${1:-apply}"
case "${ACTION}" in
  plan|apply|destroy) ;;
  *) echo "Usage: $0 [plan|apply|destroy]" >&2; exit 1 ;;
esac

if command -v tofu >/dev/null 2>&1; then
  TF="tofu"
elif command -v terraform >/dev/null 2>&1; then
  TF="terraform"
else
  echo "Error: neither opentofu (tofu) nor terraform is installed." >&2
  exit 1
fi

if ! kubectl config get-contexts -o name | grep -qx "${CONTEXT}"; then
  echo "Error: kube context '${CONTEXT}' not found, run 00.kind/create-cluster.sh first." >&2
  exit 1
fi

cd "${SCRIPT_DIR}"
"${TF}" init -input=false
if [[ "${ACTION}" == "plan" ]]; then
  "${TF}" plan
else
  "${TF}" "${ACTION}" -auto-approve
fi
