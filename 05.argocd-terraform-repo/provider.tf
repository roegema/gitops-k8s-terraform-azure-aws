variable "kube_context" {
  description = "Kubeconfig context to deploy to, also settable via TF_VAR_kube_context"
  type        = string
  default     = "kind-gitops-lab"
}

variable "argocd_host" {
  description = "Hostname for the ArgoCD ingress"
  type        = string
  default     = "argocd.test.com"
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = var.kube_context
}
