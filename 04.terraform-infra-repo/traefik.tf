variable "traefik_enabled" {
  description = "Install Traefik and the demo ingress"
  type        = bool
  default     = true
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = var.kube_context
  }
}

moved {
  from = kubernetes_namespace.ingress
  to   = kubernetes_namespace.ingress[0]
}

moved {
  from = helm_release.traefik
  to   = helm_release.traefik[0]
}

moved {
  from = kubernetes_ingress_v1.nginx
  to   = kubernetes_ingress_v1.nginx[0]
}

resource "kubernetes_namespace" "ingress" {
  count = var.traefik_enabled ? 1 : 0

  metadata {
    name = "traefik"
  }
}

resource "helm_release" "traefik" {
  count = var.traefik_enabled ? 1 : 0

  name       = "traefik"
  namespace  = kubernetes_namespace.ingress[0].metadata[0].name
  repository = "https://traefik.github.io/charts"
  chart      = "traefik"
  version    = "43.3.0"
  wait       = true
  timeout    = 300
  skip_crds  = true

  values = [yamlencode(yamldecode(file("${path.module}/traefik-values.yaml")))]
}
