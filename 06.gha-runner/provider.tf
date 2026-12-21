terraform {
  required_providers {
    kubernetes = {
      source  = "hashicorp/kubernetes"
      version = "~> 2.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 2.17.0"
    }
  }
}

variable "kube_context" {
  description = "Kubeconfig context to deploy to, also settable via TF_VAR_kube_context"
  type        = string
  default     = "kind-gitops-lab"
}

variable "chart_version" {
  description = "Version of the gha-runner-scale-set-controller and gha-runner-scale-set charts"
  type        = string
  default     = "0.15.1"
}

variable "controller_namespace" {
  description = "Namespace for the ARC controller"
  type        = string
  default     = "arc-systems"
}

variable "runners_namespace" {
  description = "Namespace for the runner scale set"
  type        = string
  default     = "arc-runners"
}

variable "runner_scale_set_name" {
  description = "Name of the runner scale set, used as the runs-on label"
  type        = string
  default     = "self-hosted"
}

variable "github_config_url" {
  description = "GitHub repo or org URL the runners register to"
  type        = string
}

variable "github_token" {
  description = "GitHub PAT used by the runner scale set, also settable via TF_VAR_github_token"
  type        = string
  sensitive   = true
}

provider "kubernetes" {
  config_path    = "~/.kube/config"
  config_context = var.kube_context
}

provider "helm" {
  kubernetes {
    config_path    = "~/.kube/config"
    config_context = var.kube_context
  }
}
