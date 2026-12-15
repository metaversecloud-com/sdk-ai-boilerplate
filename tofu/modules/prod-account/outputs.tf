output "irsa_role_arns" {
  description = "Service -> IRSA role ARN (empty until the account has an EKS cluster)."
  value       = { for svc, r in aws_iam_role.irsa : svc => r.arn }
}
