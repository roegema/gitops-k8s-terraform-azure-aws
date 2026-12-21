#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/config.sh"
source "${SCRIPT_DIR}/secrets.sh"
source "${SCRIPT_DIR}/shared.sh"


ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|plan|stop|undeploy) ;;
  *) SetError "Usage: $0 [deploy|plan|stop|undeploy]"; exit 1 ;;
esac

if ! docker info >/dev/null 2>&1; then
  SetError "Docker is not running."
  exit 1
fi


if [[ -t 1 && -n "${TERM:-}" ]]; then
  clear
fi

if [[ "${ACTION}" == "stop" ]]; then
  if [[ -z "${CLUSTER:-}" ]]; then
    SetError "CLUSTER is not set."
    exit 1
  fi

  SetTopHeading "Stop kind cluster '${CLUSTER}'"
  if ! nodes=$(docker ps -q --filter "label=io.x-k8s.kind.cluster=${CLUSTER}"); then
    SetError "Could not list nodes for kind cluster '${CLUSTER}'."
    exit 1
  fi

  if [[ -z "${nodes}" ]]; then
    SetInfo "Cluster '${CLUSTER}' has no running nodes."
    exit 0
  fi

  while IFS= read -r node; do
    [[ -n "${node}" ]] || continue
    SetComment "Stopping node '${node}'."
    if ! docker stop "${node}" >/dev/null; then
      SetError "Could not stop node '${node}' in kind cluster '${CLUSTER}'."
      exit 1
    fi
  done <<< "${nodes}"
  SetInfo "Cluster '${CLUSTER}' is stopped."
  exit 0
fi

for tool in kind kubectl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    SetError "'${tool}' is not installed."
    exit 1
  fi
done

if ! command -v tofu >/dev/null 2>&1 && ! command -v terraform >/dev/null 2>&1; then
  SetError "Neither OpenTofu (tofu) nor Terraform is installed."
  exit 1
fi

if [[ "${ACTION}" == "undeploy" ]]; then
  SetTopHeading "Undeploy kind cluster '${CLUSTER}'"
  if ! contexts=$(kubectl config get-contexts -o name); then
    SetError "Could not list kube contexts."
    exit 1
  fi
  if grep -Fxq -- "${CONTEXT}" <<< "${contexts}"; then
    SetHeading "Phase 1/4: destroy GitHub Actions Runner Controller (terraform)"
    "${SCRIPT_DIR}/06.gha-runner/terraform-kind.sh" destroy

    SetHeading "Phase 2/4: destroy ArgoCD (terraform)"
    "${SCRIPT_DIR}/05.argocd-terraform-repo/terraform-kind.sh" destroy

    SetHeading "Phase 3/4: destroy terraform infra"
    "${SCRIPT_DIR}/04.terraform-infra-repo/terraform-kind.sh" destroy
  else
    SetInfo "Context '${CONTEXT}' not found, skipping terraform destroy."
  fi

  SetHeading "Phase 4/4: delete kind cluster '${CLUSTER}'"
  if ! clusters=$(kind get clusters); then
    SetError "Could not list kind clusters."
    exit 1
  fi
  if grep -Fxq -- "${CLUSTER}" <<< "${clusters}"; then
    kind delete cluster --name "${CLUSTER}"
  else
    SetInfo "Cluster '${CLUSTER}' does not exist, nothing to delete."
  fi

  SetInfo "Done. Cluster '${CLUSTER}' is removed."
  exit 0
fi

TF_ACTION="apply"
if [[ "${ACTION}" == "plan" ]]; then
  SetTopHeading "Plan kind cluster '${CLUSTER}'"
  TF_ACTION="plan"
else
  SetTopHeading "Deploy kind cluster '${CLUSTER}'"
fi

SetHeading "Phase 1/4: create/start kind cluster '${CLUSTER}'"
"${SCRIPT_DIR}/00.kind/create-cluster.sh"

SetHeading "Phase 2/4: terraform infra (${TF_ACTION})"
"${SCRIPT_DIR}/04.terraform-infra-repo/terraform-kind.sh" "${TF_ACTION}"

SetHeading "Phase 3/4: deploy ArgoCD (${TF_ACTION})"
"${SCRIPT_DIR}/05.argocd-terraform-repo/terraform-kind.sh" "${TF_ACTION}"

SetHeading "Phase 4/4: deploy GitHub Actions Runner Controller (${TF_ACTION})"
"${SCRIPT_DIR}/06.gha-runner/terraform-kind.sh" "${TF_ACTION}"

SetInfo "Done. Open ArgoCD: https://${ARGOCD_HOST} (add '127.0.0.1 ${ARGOCD_HOST}' to /etc/hosts, user 'admin')"
