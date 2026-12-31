#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)"
PROJECT_ROOT="$(cd -- "${SCRIPT_DIR}/.." && pwd -P)"
PLATFORM_ROOT="${PLATFORM_DIR:-${PROJECT_ROOT}/../local-k8s-platform}"
if [[ ! -f "${PLATFORM_ROOT}/config.sh" || ! -f "${PLATFORM_ROOT}/shared.sh" ]]; then
  printf 'ERROR: Shared platform configuration is unavailable.\n' >&2
  exit 1
fi
PLATFORM_ROOT="$(cd -- "${PLATFORM_ROOT}" && pwd -P)"
source "${PLATFORM_ROOT}/config.sh"
if [[ -f "${PLATFORM_ROOT}/secrets.sh" ]]; then source "${PLATFORM_ROOT}/secrets.sh"; fi
source "${PLATFORM_ROOT}/shared.sh"
CaptureSharedAccounts
readonly EXPECTED_CLUSTER="${CLUSTER_NAME}"
readonly EXPECTED_CONTEXT="${CONTEXT}"
export SHARED_PLATFORM_CONTEXT=1
source "${PROJECT_ROOT}/config.sh"
unset GITHUB_USER DOCKER_USER
unset SMAPP_GITHUB_TOKEN_RUNNER
if [[ -f "${PROJECT_ROOT}/secrets.sh" ]]; then source "${PROJECT_ROOT}/secrets.sh"; fi
source "${PROJECT_ROOT}/shared.sh"
RestoreSharedAccounts

if [[ "${CLUSTER_NAME}" != "${EXPECTED_CLUSTER}" || "${CONTEXT}" != "${EXPECTED_CONTEXT}" || "${PLATFORM_DIR}" != "${PLATFORM_ROOT}" ]]; then
  SetError "Project configuration must not change the shared platform identity."
  exit 1
fi

ACTION="${1:-deploy}"
case "${ACTION}" in
  deploy|plan|undeploy) ;;
  stop) SetError "Only the platform manager can stop the shared cluster."; exit 1 ;;
  *) SetError "Usage: $0 [deploy|plan|undeploy]"; exit 1 ;;
esac

for tool in kubectl jq; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    SetError "'${tool}' is not installed."
    exit 1
  fi
done
if ! kubectl --context "${CONTEXT}" --request-timeout=5s get --raw=/readyz >/dev/null 2>&1; then
  SetError "The shared platform context '${CONTEXT}' is not ready."
  exit 1
fi
if ! kubectl --context "${CONTEXT}" get crd applications.argoproj.io >/dev/null 2>&1; then
  SetError "Argo CD is not available in the shared platform."
  exit 1
fi

PROJECT_SETTINGS="GITOPS_PROJECT_OWNER GITOPS_CONTROLLER_NAMESPACE GITOPS_RUNNER_NAMESPACE GITOPS_RUNNER_SECRET GITOPS_RUNNER_SCALE_SET_NAME GITOPS_RUNNER_IMAGE GITOPS_RUNNER_CHART_VERSION GITHUB_CONFIG_URL GITOPS_SONAR_APP_NAME GITOPS_SONAR_RELEASE_NAME GITOPS_SONAR_NAMESPACE GITOPS_SONAR_SERVICE_NAME GITOPS_SONAR_HOST GITOPS_SONAR_TLS_SECRET GITOPS_SONAR_MONITORING_SECRET GITOPS_SONAR_STORAGE_CLASS GITOPS_SONAR_CHART_VERSION NS_ARGOCD"
for setting in ${PROJECT_SETTINGS}; do
  if [[ ! "${!setting:-}" =~ ^[A-Za-z0-9._:/+-]+$ ]]; then
    SetError "Missing or invalid project setting '${setting}'."
    exit 1
  fi
done

render_application() {
  local template="$1" manifest setting token
  if [[ "${template}" != runner && "${template}" != sonarqube ]]; then
    SetError "Unknown GitOps Application template '${template}'."
    return 1
  fi
  manifest=$(<"${SCRIPT_DIR}/${template}.yaml")
  for setting in ${PROJECT_SETTINGS}; do
    token="@@${setting}@@"
    manifest="${manifest//${token}/${!setting}}"
  done
  if [[ "${manifest}" == *@@*@@* ]]; then
    SetError "Application template '${template}' has an unresolved placeholder."
    return 1
  fi
  printf '%s\n' "${manifest}"
}

check_application_ownership() {
  local application="$1" existing owner
  existing=$(kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" get application "${application}" --ignore-not-found -o json) || return 1
  if [[ -n "${existing}" ]]; then
    owner=$(printf '%s' "${existing}" | jq -r '.metadata.labels["app.kubernetes.io/managed-by"] // ""')
    if [[ "${owner}" != "${GITOPS_PROJECT_OWNER}" ]]; then
      SetError "Application '${application}' already exists and is not owned by this project."
      return 1
    fi
  fi
}

check_namespace_ownership() {
  local namespace="$1" existing owner
  existing=$(kubectl --context "${CONTEXT}" get namespace "${namespace}" --ignore-not-found -o json) || return 1
  if [[ -n "${existing}" ]]; then
    owner=$(printf '%s' "${existing}" | jq -r '.metadata.labels["app.kubernetes.io/managed-by"] // ""')
    if [[ "${owner}" != "${GITOPS_PROJECT_OWNER}" ]]; then
      SetError "Namespace '${namespace}' already exists and is not owned by this project."
      return 1
    fi
  fi
}

check_secret_ownership() {
  local namespace="$1" secret="$2" existing owner
  existing=$(kubectl --context "${CONTEXT}" -n "${namespace}" get secret "${secret}" --ignore-not-found -o json) || return 1
  if [[ -n "${existing}" ]]; then
    owner=$(printf '%s' "${existing}" | jq -r '.metadata.labels["app.kubernetes.io/managed-by"] // ""')
    if [[ "${owner}" != "${GITOPS_PROJECT_OWNER}" ]]; then
      SetError "Secret '${secret}' in namespace '${namespace}' is not owned by this project."
      return 1
    fi
  fi
}

ensure_namespace() {
  local namespace="$1" existing
  check_namespace_ownership "${namespace}"
  existing=$(kubectl --context "${CONTEXT}" get namespace "${namespace}" --ignore-not-found -o name)
  if [[ -z "${existing}" ]]; then
    kubectl --context "${CONTEXT}" create namespace "${namespace}" --dry-run=client -o json |
      jq --arg owner "${GITOPS_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
  fi
}

ensure_sonar_tls_secret() {
  local certificate="${temp_dir}/sonarqube.crt" key="${temp_dir}/sonarqube.key"
  if kubectl --context "${CONTEXT}" -n "${GITOPS_SONAR_NAMESPACE}" get secret "${GITOPS_SONAR_TLS_SECRET}" -o json 2>/dev/null |
    jq -er '.data["tls.crt"] | @base64d' > "${certificate}" &&
    openssl x509 -in "${certificate}" -checkend 2592000 -noout >/dev/null 2>&1 &&
    openssl verify -CAfile "$(mkcert -CAROOT)/rootCA.pem" -verify_hostname "${GITOPS_SONAR_HOST}" "${certificate}" >/dev/null 2>&1; then
    SetInfo "Existing SonarQube TLS certificate is valid."
  else
    TRUST_STORES=system mkcert -cert-file "${certificate}" -key-file "${key}" "${GITOPS_SONAR_HOST}"
    kubectl --context "${CONTEXT}" -n "${GITOPS_SONAR_NAMESPACE}" create secret tls "${GITOPS_SONAR_TLS_SECRET}" \
      --cert "${certificate}" --key "${key}" --dry-run=client -o json |
      jq --arg owner "${GITOPS_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
  fi
}

ensure_sonar_monitoring_secret() {
  local existing
  existing=$(kubectl --context "${CONTEXT}" -n "${GITOPS_SONAR_NAMESPACE}" get secret "${GITOPS_SONAR_MONITORING_SECRET}" --ignore-not-found -o name)
  if [[ -z "${existing}" ]]; then
    openssl rand -hex 32 |
      kubectl --context "${CONTEXT}" -n "${GITOPS_SONAR_NAMESPACE}" create secret generic "${GITOPS_SONAR_MONITORING_SECRET}" \
        --from-file=monitoringPasscode=/dev/stdin --dry-run=client -o json |
      jq --arg owner "${GITOPS_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
  fi
}

wait_for_application() {
  local application="$1" state attempt
  SetInfo "Waiting for Argo CD application '${application}' to become Synced and Healthy."
  for ((attempt = 1; attempt <= 120; attempt++)); do
    state=$(kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" get application "${application}" -o jsonpath='{.status.sync.status}{" "}{.status.health.status}' 2>/dev/null || true)
    if [[ "${state}" == "Synced Healthy" ]]; then
      SetInfo "Application '${application}' is Synced and Healthy."
      return 0
    fi
    if (( attempt > 1 && (attempt - 1) % 6 == 0 )); then
      SetInfo "Still waiting for application '${application}' (state: ${state:-unknown}; elapsed: about $(((attempt - 1) * 5))s)."
    fi
    sleep 5
  done
  SetError "Application '${application}' did not become Synced and Healthy (last state: ${state:-unknown})."
  return 1
}

check_application_ownership gitops-runner
check_application_ownership "${GITOPS_SONAR_APP_NAME}"

case "${ACTION}" in
  plan)
    for template in sonarqube runner; do
      result=0
      render_application "${template}" | kubectl --context "${CONTEXT}" diff -f - >/dev/null || result=$?
      if [[ ${result} -gt 1 ]]; then exit "${result}"; fi
      if [[ ${result} == 1 ]]; then
        SetInfo "GitOps '${template}' Application has changes."
      else
        SetInfo "GitOps '${template}' Application is unchanged."
      fi
    done
    ;;
  deploy)
    if [[ "${GITHUB_CONFIG_URL}" == *"OWNER"* || -z "${SMAPP_GITHUB_TOKEN_RUNNER:-}" ]]; then
      SetError "Set GITHUB_CONFIG_URL in config.sh and SMAPP_GITHUB_TOKEN_RUNNER in secrets.sh before deploying the runner."
      exit 1
    fi
    kubectl --context "${CONTEXT}" -n "${GITOPS_CONTROLLER_NAMESPACE}" get serviceaccount arc-controller-gha-rs-controller >/dev/null
    if ! command -v mkcert >/dev/null 2>&1; then SetError "'mkcert' is not installed."; exit 1; fi
    if ! command -v openssl >/dev/null 2>&1; then SetError "'openssl' is not installed."; exit 1; fi
    ensure_namespace "${GITOPS_RUNNER_NAMESPACE}"
    ensure_namespace "${GITOPS_SONAR_NAMESPACE}"
    check_secret_ownership "${GITOPS_RUNNER_NAMESPACE}" "${GITOPS_RUNNER_SECRET}"
    check_secret_ownership "${GITOPS_SONAR_NAMESPACE}" "${GITOPS_SONAR_TLS_SECRET}"
    check_secret_ownership "${GITOPS_SONAR_NAMESPACE}" "${GITOPS_SONAR_MONITORING_SECRET}"
    umask 077
    temp_dir=$(mktemp -d)
    trap 'rm -rf "${temp_dir}"' EXIT
    TRUST_STORES=system mkcert -install
    ensure_sonar_tls_secret
    ensure_sonar_monitoring_secret
    printf '%s' "${SMAPP_GITHUB_TOKEN_RUNNER}" |
      kubectl --context "${CONTEXT}" -n "${GITOPS_RUNNER_NAMESPACE}" create secret generic "${GITOPS_RUNNER_SECRET}" \
        --from-file=github_token=/dev/stdin --dry-run=client -o json |
      jq --arg owner "${GITOPS_PROJECT_OWNER}" '.metadata.labels["app.kubernetes.io/managed-by"] = $owner' |
      kubectl --context "${CONTEXT}" apply -f - >/dev/null
    render_application sonarqube | kubectl --context "${CONTEXT}" apply -f -
    wait_for_application "${GITOPS_SONAR_APP_NAME}"
    render_application runner | kubectl --context "${CONTEXT}" apply -f -
    wait_for_application gitops-runner
    ;;
  undeploy)
    kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" delete application "${GITOPS_SONAR_APP_NAME}" --ignore-not-found --wait=true --timeout=300s
    kubectl --context "${CONTEXT}" -n "${NS_ARGOCD}" delete application gitops-runner --ignore-not-found --wait=true --timeout=300s
    for entry in "${GITOPS_RUNNER_NAMESPACE}:${GITOPS_RUNNER_SECRET}" \
      "${GITOPS_SONAR_NAMESPACE}:${GITOPS_SONAR_TLS_SECRET}" \
      "${GITOPS_SONAR_NAMESPACE}:${GITOPS_SONAR_MONITORING_SECRET}"; do
      namespace="${entry%%:*}"
      secret="${entry#*:}"
      existing_namespace=$(kubectl --context "${CONTEXT}" get namespace "${namespace}" --ignore-not-found -o name)
      if [[ -z "${existing_namespace}" ]]; then continue; fi
      check_secret_ownership "${namespace}" "${secret}"
      kubectl --context "${CONTEXT}" -n "${namespace}" delete secret \
        --field-selector="metadata.name=${secret}" \
        -l "app.kubernetes.io/managed-by=${GITOPS_PROJECT_OWNER}" --ignore-not-found
    done
    SetInfo "The GitOps Applications and owned secrets were removed; namespaces, SonarQube PVC, and shared services remain."
    ;;
esac
