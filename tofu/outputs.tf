output "buckets" {
  description = "Service -> bucket. Hand each to its service as S3_BUCKET."
  value       = { for svc, s in var.services : svc => s.bucket }
}

output "dev_irsa_role_arns" {
  description = "Annotate each dev ServiceAccount with its role: eks.amazonaws.com/role-arn."
  value       = { for svc, r in aws_iam_role.dev : svc => r.arn }
}

output "prod_irsa_role_arns" {
  description = "Prod account -> service -> IRSA role ARN, for each prod ServiceAccount's eks.amazonaws.com/role-arn."
  value = {
    topia_prod  = module.topia_prod.irsa_role_arns
    stride_prod = module.stride_prod.irsa_role_arns
    sspace_prod = module.sspace_prod.irsa_role_arns
  }
}

output "bucket_policy_principals" {
  description = "Roles from other accounts that each bucket policy lets in (ECS task roles, dev IRSA, legacy, developers)."
  value       = local.bucket_foreign_principals
}
