variable "app_name" {
  description = "Repository name; prefixes every role and policy name."
  type        = string
}

variable "tenant" {
  description = "Tenant of this account in infra-terraform's naming (topia, stride, sspace)."
  type        = string
}

variable "services" {
  description = "Services running in this account: service key -> identity policy JSON (read/write on its bucket)."
  type        = map(string)
}


variable "eks" {
  description = "EKS cluster in this account and the apps namespace. null until the account has one: no IRSA roles until then."
  type = object({
    cluster_name = string
    namespace    = string
  })
  default = null
}
