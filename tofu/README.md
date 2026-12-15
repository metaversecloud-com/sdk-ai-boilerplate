# tofu/

AWS resources this app owns, applied by **Terrakube** (workspace
`sdk-ai-boilerplate`, folder `tofu`, OpenTofu). Same layout as sdk-toycoon's `tofu/`,
extended to a map of services because one repo can run several.

Until now these lived in `infra-terraform`: the buckets in the `s3_buckets`
variable of whichever account's workspace held them, the bucket policies
(`PL-*Bucket_policy`) in each account's `iam_policies` variable, and the IRSA
roles in `aws/iam_sdk_apps_irsa.tf`.

## What it creates

Nothing until `services` lists a service. For each one:

| Where | What |
| --- | --- |
| topia-sdk-prod `471112828260` | S3 bucket `<bucket>` once `create_buckets = true` |
| each prod account in `prod_accounts` | policy `<repo>-<svc>-prod-bucket`; IRSA role `<repo>-<svc>-prod-irsa` where `eks_prod` sets a cluster (only topia-prod-sdk today) |
| dev / infra-sandbox `368076259134` | IRSA role `<repo>-<svc>-dev-irsa` + policy `<repo>-<svc>-dev-bucket` |

Every bucket lives in **topia-sdk-prod** (`471112828260`). Every role and
policy here uses this workspace's own names
(`<repo>-<svc>-<env>-irsa`, `<repo>-<svc>-<env>-bucket`), never the ones
infra-terraform created for the same apps: the ECS task roles,
`PL-*Bucket_policy` and `sdk-apps-<env>-<svc>-irsa`. The two sets overlap
until the ServiceAccounts move to these roles and SDK ECS is retired, so
removing infra-terraform's set later breaks nothing here.

Every prod account the app runs in (Topia, Stride, SchoolSpace) gets the same
set from `modules/prod-account`: a `<repo>-<svc>-prod-bucket` policy, attached
to a `<repo>-<svc>-prod-irsa` role once the account has an EKS cluster
(`eks_prod`). Only topia-prod-sdk exists today.

SDK ECS is not touched. Its task roles keep `PL-*Bucket_policy` from
infra-terraform and are let in by the bucket policy, so this applies the same
whether a service still runs on ECS or has already left it.

Cross-account access needs a grant on both sides: an identity policy on the
principal *and* the bucket policy's `CrossAccountReadWrite` statement. The
bucket policy names the Stride and SchoolSpace task roles and IRSA roles
(the latter before they exist), the dev IRSA roles (new and legacy) and the
developer role by `aws:PrincipalArn`, so a role that does not exist yet, or
is later deleted, does not invalidate it.

## How four accounts work from one workspace

Terrakube issues one web-identity JWT per job, and every account's
`terrakube-role` trusts `organization:topia-mgmt:workspace:*`. `providers.tf`
declares one aliased provider per account and only overrides `role_arn`.

## New bucket vs. existing bucket

For a new app, set `create_buckets = true` with the first service: the bucket
is created in topia-sdk-prod. For an app whose bucket already exists elsewhere
(the ECS era), leave it `false` and migrate as in EXP-536: copy to a temp
bucket, delete the old one, flip to `true`, copy back. S3 names are global, so
the old bucket must be gone before this can create it.

## Using this in a new repo

Replace every `CHANGE ME` (`tofu/backend.tf`, `app_name` in
`tofu/variables.tf`, `TK_WORKSPACE_NAME` in `.github/workflows/tofu.yml`), add
the services, and add the workspace to Doppler `infra-terrakube/prd`
`TERRAKUBE_WORKSPACES_VCS` (`folder = "tofu"`, `iac_type = "tofu"`,
`"aws_dynamic_credentials": true`).

## Running it

Actions → **Tofu (plan / apply / destroy)**. A merge to `main` that touches
`tofu/` applies. The workflow calls the Terrakube API and waits; it never runs
tofu on the runner. It needs the org secret `TERRAKUBE_TOKEN`, and the
workspace must be listed in Doppler's `TERRAKUBE_WORKSPACES_VCS` with
`"aws_dynamic_credentials": true`.
