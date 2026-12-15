#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../secrets.sh"
source "${SCRIPT_DIR}/../shared.sh"

if ! docker info >/dev/null 2>&1; then
  SetError "Docker is not running."
  exit 1
fi

if ! command -v terraform >/dev/null 2>&1 && ! command -v tofu >/dev/null 2>&1; then
  SetError "Neither OpenTofu (tofu) nor Terraform is installed."
  exit 1
fi

if [[ -z "${CLUSTER}" ]]; then
  SetError "CLUSTER is not set."
  exit 1
fi

for tool in kind kubectl; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    SetError "'${tool}' is not installed."
    exit 1
  fi
done

if ! clusters=$(kind get clusters); then
  SetError "Could not list kind clusters."
  exit 1
fi

SetHeading "Stop other kind clusters"
while IFS= read -r cluster; do
  [[ -n "${cluster}" && "${cluster}" != "${CLUSTER}" ]] || continue
  if ! nodes=$(kind get nodes --name "${cluster}"); then
    SetError "Could not list nodes for kind cluster '${cluster}'."
    exit 1
  fi
  SetInfo "Stopping kind cluster '${cluster}'."
  while IFS= read -r node; do
    [[ -n "${node}" ]] || continue
    SetComment "Stopping node '${node}'."
    if ! docker stop "${node}" >/dev/null; then
      SetError "Could not stop node '${node}' in kind cluster '${cluster}'."
      exit 1
    fi
  done <<< "${nodes}"
done <<< "${clusters}"

SetHeading "Create or start kind cluster '${CLUSTER}'"
if grep -Fxq -- "${CLUSTER}" <<< "${clusters}"; then
  SetInfo "Cluster '${CLUSTER}' already exists, starting it."
  ids=$(docker ps -aq --filter "label=io.x-k8s.kind.cluster=${CLUSTER}")
  if [[ -n "${ids}" ]]; then
    docker start ${ids} >/dev/null
  fi
else
  SetInfo "Cluster '${CLUSTER}' does not exist, creating it."
  config=$(mktemp "${TMPDIR:-/tmp}/kind-${CLUSTER}.XXXXXX.yaml")
  trap 'rm -f "${config}"' EXIT

  cat > "${config}" <<'EOF'
kind: Cluster
apiVersion: kind.x-k8s.io/v1alpha4

nodes:
  - role: control-plane
  - role: worker
EOF

  kind create cluster --name "${CLUSTER}" --config "${config}"
fi

kind get clusters
kubectl config use-context "${CONTEXT}"
kubectl cluster-info --context "${CONTEXT}"
