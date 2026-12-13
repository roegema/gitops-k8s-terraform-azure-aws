variable "kube_context" {
  description = "Kubeconfig context to deploy to, also settable via TF_VAR_kube_context"
  type        = string
  default     = "kind-gitops-lab"
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = var.kube_context
}
