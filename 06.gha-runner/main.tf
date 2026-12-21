resource "kubernetes_namespace" "controller" {
  metadata {
    name = var.controller_namespace
  }
}

resource "kubernetes_namespace" "runners" {
  metadata {
    name = var.runners_namespace
  }
}

resource "kubernetes_secret_v1" "github_token" {
  metadata {
    name      = "github-token"
    namespace = kubernetes_namespace.runners.metadata[0].name
  }

  data = {
    github_token = var.github_token
  }
}

resource "helm_release" "arc_controller" {
  name       = "arc"
  namespace  = kubernetes_namespace.controller.metadata[0].name
  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set-controller"
  version    = var.chart_version
  wait       = true
  timeout    = 300
}

resource "helm_release" "runner_scale_set" {
  name       = var.runner_scale_set_name
  namespace  = kubernetes_namespace.runners.metadata[0].name
  repository = "oci://ghcr.io/actions/actions-runner-controller-charts"
  chart      = "gha-runner-scale-set"
  version    = var.chart_version
  wait       = true
  timeout    = 300

  values = [yamlencode({
    githubConfigUrl    = var.github_config_url
    githubConfigSecret = kubernetes_secret_v1.github_token.metadata[0].name
    runnerScaleSetName = var.runner_scale_set_name
    minRunners         = 0
    maxRunners         = 3
    controllerServiceAccount = {
      namespace = kubernetes_namespace.controller.metadata[0].name
      name      = "arc-gha-rs-controller"
    }
  })]

  depends_on = [helm_release.arc_controller]
}
