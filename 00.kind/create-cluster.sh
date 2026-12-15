#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "${SCRIPT_DIR}/../config.sh"
source "${SCRIPT_DIR}/../secrets.sh"

if ! docker info >/dev/null 2>&1; then
  echo "Error: Docker is not running." >&2
  exit 1
fi

if ! command -v terraform >/dev/null 2>&1 && ! command -v tofu >/dev/null 2>&1; then
  echo "Error: neither terraform nor opentofu (or tofu on Linux) is installed." >&2
  exit 1
fi

if kind get clusters 2>/dev/null | grep -qx "${CLUSTER}"; then
  echo "Cluster '${CLUSTER}' already exists, starting it..."
  ids=$(docker ps -aq --filter "label=io.x-k8s.kind.cluster=${CLUSTER}")
  if [[ -n "${ids}" ]]; then
    docker start ${ids} >/dev/null
  fi
else
  echo "Cluster '${CLUSTER}' does not exist, creating it..."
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
