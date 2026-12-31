#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/../../.." && pwd -P)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
if [[ ! -f "${PLATFORM_ROOT}/config.sh" ]]; then
  printf 'ERROR: Platform configuration is unavailable at %s.\n' "${PLATFORM_ROOT}" >&2
  exit 1
fi
PLATFORM_ROOT="$(cd -- "${PLATFORM_ROOT}" && pwd -P)"
source "${PLATFORM_ROOT}/config.sh"
source "${PROJECT_ROOT}/config.sh"

for tool in docker kind; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    printf "ERROR: '%s' is not installed.\n" "${tool}" >&2
    exit 1
  fi
done
if ! docker info >/dev/null 2>&1; then
  printf 'ERROR: Docker is not running.\n' >&2
  exit 1
fi

clusters="$(kind get clusters)"
case " ${clusters} " in
  *" ${CLUSTER_NAME} "*) ;;
  *) printf "ERROR: Kind cluster '%s' does not exist.\n" "${CLUSTER_NAME}" >&2; exit 1 ;;
esac

docker build --pull --file "${SCRIPT_DIR}/Dockerfile" --tag "${GITOPS_RUNNER_IMAGE}" "${SCRIPT_DIR}"
docker run --rm --entrypoint sh "${GITOPS_RUNNER_IMAGE}" -c 'command -v gpg && command -v dirmngr && node --version'
kind load docker-image "${GITOPS_RUNNER_IMAGE}" --name "${CLUSTER_NAME}"
printf 'Loaded %s into Kind cluster %s.\n' "${GITOPS_RUNNER_IMAGE}" "${CLUSTER_NAME}"
