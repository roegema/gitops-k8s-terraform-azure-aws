resource "kubernetes_namespace_v1" "argocd" {
  metadata {
    name = "argocd"
  }
}

resource "null_resource" "install_argocd" {
  depends_on = [kubernetes_namespace_v1.argocd]

  provisioner "local-exec" {
    command = "kubectl --context ${var.kube_context} apply --server-side --force-conflicts -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml"
  }

  triggers = {
    always_run = "${timestamp()}"
  }
}

resource "null_resource" "apply_service_patch" {
  depends_on = [null_resource.install_argocd]

  provisioner "local-exec" {
    command = "kubectl --context ${var.kube_context} apply -f argocd-service-patch.yaml"
  }

  triggers = {
    always_run = "${timestamp()}"
  }
}

# Traefik terminates HTTP on port 80, so ArgoCD must serve plain HTTP.
resource "kubernetes_config_map_v1_data" "argocd_cmd_params" {
  depends_on = [null_resource.install_argocd]

  metadata {
    name      = "argocd-cmd-params-cm"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  }

  data = {
    "server.insecure" = "true"
  }

  force = true
}

resource "null_resource" "restart_argocd_server" {
  depends_on = [kubernetes_config_map_v1_data.argocd_cmd_params, null_resource.apply_service_patch]

  provisioner "local-exec" {
    command = "kubectl --context ${var.kube_context} -n argocd rollout restart deployment/argocd-server && kubectl --context ${var.kube_context} -n argocd rollout status deployment/argocd-server"
  }

  triggers = {
    config = sha1(jsonencode(kubernetes_config_map_v1_data.argocd_cmd_params.data))
  }
}

resource "kubernetes_ingress_v1" "argocd" {
  metadata {
    name      = "argocd-server"
    namespace = kubernetes_namespace_v1.argocd.metadata[0].name
  }

  spec {
    ingress_class_name = "traefik"

    rule {
      host = var.argocd_host

      http {
        path {
          path      = "/"
          path_type = "Prefix"

          backend {
            service {
              name = "argocd-server"
              port {
                number = 80
              }
            }
          }
        }
      }
    }
  }

  depends_on = [null_resource.apply_service_patch]
}
