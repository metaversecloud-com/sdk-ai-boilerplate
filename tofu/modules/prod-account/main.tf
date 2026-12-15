# One prod account's side of the app's bucket access. The root module calls it
# once per account, each with that account's provider; the bucket itself (in
# topia-sdk-prod) lets these principals in through its bucket policy.
#
# Nothing here touches SDK ECS. The ECS task roles keep their access from
# infra-terraform (PL-*Bucket_policy, plus a bucket-policy statement naming
# them) for as long as they exist; this module only adds the EKS side, so it
# applies the same whether a service still runs on ECS or not.
#
# Every name is this workspace's own ("<repo>-<svc>-prod-..."), never the
# infra-terraform ones (PL-*Bucket_policy, sdk-apps-prod-<svc>-irsa), so both
# sets overlap and retiring SDK ECS breaks nothing here.

terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

data "aws_caller_identity" "this" {}

resource "aws_iam_policy" "bucket" {
  for_each = var.services

  name        = "${var.app_name}-${each.key}-prod-bucket"
  description = "Bucket access for ${each.key} in ${var.tenant} prod (ECS task and EKS pod)"
  policy      = each.value
}

# ── EKS IRSA (once the account has a cluster) ────────────────────────────────

data "aws_eks_cluster" "this" {
  count = var.eks == null ? 0 : 1
  name  = var.eks.cluster_name
}

locals {
  oidc_host         = var.eks == null ? null : replace(data.aws_eks_cluster.this[0].identity[0].oidc[0].issuer, "https://", "")
  oidc_provider_arn = var.eks == null ? null : "arn:aws:iam::${data.aws_caller_identity.this.account_id}:oidc-provider/${local.oidc_host}"
  irsa_services     = var.eks == null ? {} : var.services
}

data "aws_iam_policy_document" "irsa_assume" {
  for_each = local.irsa_services

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:sub"
      values   = ["system:serviceaccount:${var.eks.namespace}:${each.key}-sa"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "irsa" {
  for_each = local.irsa_services

  name               = "${var.app_name}-${each.key}-prod-irsa"
  description        = "IRSA role for ${var.eks.namespace}/${each.key}-sa on ${var.eks.cluster_name}"
  assume_role_policy = data.aws_iam_policy_document.irsa_assume[each.key].json
}

resource "aws_iam_role_policy_attachment" "irsa" {
  for_each = local.irsa_services

  role       = aws_iam_role.irsa[each.key].name
  policy_arn = aws_iam_policy.bucket[each.key].arn
}
