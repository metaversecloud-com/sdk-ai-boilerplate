# OIDC issuers for the IRSA trust policies. Read rather than hardcoded: the
# issuer changes if a cluster is rebuilt, and a stale value fails as a silent
# 403 at pod start instead of at plan time.
data "aws_eks_cluster" "dev" {
  provider = aws.dev
  name     = var.eks_dev.cluster_name
}

# Identity-side grant, attached to every principal that runs a service.
# Cross-account S3 needs BOTH this and a matching bucket-policy statement; in
# the bucket's own account this alone is enough.
data "aws_iam_policy_document" "bucket_rw" {
  for_each = var.services

  statement {
    sid       = "ListBucket"
    effect    = "Allow"
    actions   = ["s3:ListBucket"]
    resources = [local.bucket_arns[each.key]]
  }

  statement {
    sid    = "Objects"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
    ]
    resources = ["${local.bucket_arns[each.key]}/*"]
  }
}

data "aws_iam_policy_document" "bucket" {
  for_each = local.buckets

  # The app hands out plain object URLs, so reads are public. Anonymous
  # ListBucket only where public_list asks for it (to keep what an old bucket
  # allowed); otherwise anyone could enumerate the bucket.
  statement {
    sid       = "PublicRead"
    effect    = "Allow"
    actions   = each.value.public_list ? ["s3:GetObject", "s3:ListBucket"] : ["s3:GetObject"]
    resources = each.value.public_list ? ["arn:aws:s3:::${each.key}", "arn:aws:s3:::${each.key}/*"] : ["arn:aws:s3:::${each.key}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }
  }

  # Principal "*" narrowed by aws:PrincipalArn, the form the old policies used,
  # instead of listing the roles as principals: a role named here that is later
  # deleted (an ECS service retired) does not invalidate the whole policy.
  statement {
    sid    = "CrossAccountReadWrite"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
    ]
    resources = ["arn:aws:s3:::${each.key}", "arn:aws:s3:::${each.key}/*"]

    principals {
      type        = "*"
      identifiers = ["*"]
    }

    condition {
      test     = "ArnEquals"
      variable = "aws:PrincipalArn"
      values   = local.bucket_foreign_principals[each.key]
    }
  }
}

data "aws_iam_policy_document" "dev_irsa_assume" {
  for_each = var.services

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [local.dev_oidc_provider_arn]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.dev_oidc_host}:sub"
      values   = ["system:serviceaccount:${var.eks_dev.namespace}:${each.key}-sa"]
    }

    condition {
      test     = "StringEquals"
      variable = "${local.dev_oidc_host}:aud"
      values   = ["sts.amazonaws.com"]
    }
  }
}
