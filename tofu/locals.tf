locals {
  terrakube_role_arns = { for key, id in var.accounts : key => "arn:aws:iam::${id}:role/terrakube-role" }

  tenants = {
    topia_prod  = "topia"
    stride_prod = "stride"
    sspace_prod = "sspace"
  }

  # Bucket name -> settings. Services never share a bucket today; if two ever
  # do, this fails on the duplicate key instead of silently picking one.
  buckets = { for svc, s in var.services : s.bucket => {
    cors_methods = s.cors_methods
    cors_max_age = s.cors_max_age
    public_list  = s.public_list
  } }

  created_buckets = var.create_buckets ? local.buckets : {}

  bucket_arns = { for svc, s in var.services : svc => "arn:aws:s3:::${s.bucket}" }

  # Fargate task roles created by infra-terraform's ecs module, named by the
  # cloudposse label there: "<tenant>-<environment>-<service>-task". Matched
  # by name, not looked up: those roles belong to infra-terraform.
  task_roles = {
    for acct in keys(local.tenants) : acct => {
      for svc, s in var.services :
      svc => "arn:aws:iam::${var.accounts[acct]}:role/${local.tenants[acct]}-prod-${coalesce(s.ecs_service, svc)}-task"
      if contains(s.prod_accounts, acct)
    }
  }

  # Names of this workspace's own, never the ones infra-terraform used
  # (sdk-apps-<env>-<svc>-irsa, PL-*Bucket_policy). Both sets exist side by
  # side: retiring SDK ECS and its infra-terraform roles breaks nothing here.
  dev_irsa_role_names = { for svc in keys(var.services) : svc => "${var.app_name}-${svc}-dev-irsa" }

  # Services per prod account, with the identity policy each one gets there.
  prod_services = {
    for acct in keys(local.tenants) : acct => {
      for svc, s in var.services : svc => data.aws_iam_policy_document.bucket_rw[svc].json
      if contains(s.prod_accounts, acct)
    }
  }

  # Principals from OTHER accounts that need a bucket-policy statement. Inside
  # topia-sdk-prod an identity policy is enough, so its task and IRSA roles are
  # absent on purpose. Stride and SchoolSpace IRSA roles are listed before
  # they exist (aws:PrincipalArn tolerates that), so a cluster added there
  # later needs no bucket change.
  bucket_foreign_principals = {
    for svc, s in var.services : s.bucket => concat(
      [for acct in ["stride_prod", "sspace_prod"] : local.task_roles[acct][svc] if contains(s.prod_accounts, acct)],
      [for acct in ["stride_prod", "sspace_prod"] : "arn:aws:iam::${var.accounts[acct]}:role/${var.app_name}-${svc}-prod-irsa" if contains(s.prod_accounts, acct)],
      ["arn:aws:iam::${var.accounts.dev}:role/${local.dev_irsa_role_names[svc]}"],
      var.legacy_principal_arns,
      var.developer_role_arns,
    )
  }

  dev_oidc_host         = replace(data.aws_eks_cluster.dev.identity[0].oidc[0].issuer, "https://", "")
  dev_oidc_provider_arn = "arn:aws:iam::${var.accounts.dev}:oidc-provider/${local.dev_oidc_host}"


  tags = {
    App       = var.app_name
    ManagedBy = "terrakube"
    Repo      = "metaversecloud-com/${var.app_name}"
  }
}
