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
