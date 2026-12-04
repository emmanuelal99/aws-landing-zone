# Organisation security services, run from the Security account (D-002, D-005).
#
# Everything here is created by "terraform apply" and removed completely by
# "terraform destroy" in this folder, including the GuardDuty detector in every
# account. Nothing has to be switched on or off by hand (D-009).

# ---------------------------------------------------------------------------
# Delegation: the management account hands each service to the Security account
# ---------------------------------------------------------------------------

resource "aws_guardduty_organization_admin_account" "this" {
  provider         = aws.mgmt
  admin_account_id = local.security_account_id

  # The Security detector must exist first, and must outlive the delegation
  # on destroy.
  depends_on = [aws_guardduty_detector.security]
}

resource "aws_organizations_delegated_administrator" "access_analyzer" {
  provider          = aws.mgmt
  account_id        = local.security_account_id
  service_principal = "access-analyzer.amazonaws.com"
}

resource "aws_organizations_delegated_administrator" "iam" {
  provider          = aws.mgmt
  account_id        = local.security_account_id
  service_principal = "iam.amazonaws.com"
}

# AWS takes a short time to finish a delegation. Without this wait, the first
# GuardDuty setting failed with "a delegated administrator account has not
# been enabled" (rebuild on 4 Dec 2026).
resource "time_sleep" "delegation" {
  create_duration = "60s"

  depends_on = [
    aws_guardduty_organization_admin_account.this,
    aws_organizations_delegated_administrator.access_analyzer,
  ]
}

# ---------------------------------------------------------------------------
# GuardDuty detectors: one per account, each created by its own account
# ---------------------------------------------------------------------------

resource "aws_guardduty_detector" "security" {
  provider                     = aws.security
  enable                       = true
  finding_publishing_frequency = "SIX_HOURS"
}

# The management account must turn GuardDuty on itself (finding F-007).
resource "aws_guardduty_detector" "mgmt" {
  provider                     = aws.mgmt
  enable                       = true
  finding_publishing_frequency = "SIX_HOURS"
}

resource "aws_guardduty_detector" "dev" {
  enable                       = true
  finding_publishing_frequency = "SIX_HOURS"
}

# ---------------------------------------------------------------------------
# Organisation settings and members (Security account)
# ---------------------------------------------------------------------------

# "NONE": accounts are added as members below, one by one, instead of by
# auto-enable. With auto-enable set to ALL, GuardDuty cannot be switched off in
# a member account, so a destroy would leave detectors running (D-005).
resource "aws_guardduty_organization_configuration" "this" {
  provider                         = aws.security
  detector_id                      = aws_guardduty_detector.security.id
  auto_enable_organization_members = "NONE"

  depends_on = [time_sleep.delegation]
}

locals {
  guardduty_members = {
    mgmt = { account_id = local.mgmt_account_id, email = local.mgmt_account_email }
    dev  = { account_id = local.dev_account_id, email = local.dev_account_email }
  }
}

resource "aws_guardduty_member" "this" {
  provider    = aws.security
  for_each    = local.guardduty_members
  detector_id = aws_guardduty_detector.security.id
  account_id  = each.value.account_id
  email       = each.value.email

  # Organisation members are enabled by CreateMembers; no invitation is sent.
  # AWS reports an enabled member as "invited", and does not return the email
  # address, so both are ignored after creation. Without this, an imported
  # member would be planned for replacement.
  invite = false

  lifecycle {
    ignore_changes = [invite, email]
  }

  # On destroy, the membership must be removed before each member's own
  # detector can be deleted.
  depends_on = [
    aws_guardduty_detector.mgmt,
    aws_guardduty_detector.dev,
    aws_guardduty_organization_configuration.this,
  ]
}

# ---------------------------------------------------------------------------
# Protection plans (D-005): every plan is set in code for every account.
# A new detector uses AWS defaults, which switched on EKS audit logs and
# Malware Protection in the management account (finding F-011).
# ---------------------------------------------------------------------------

locals {
  guardduty_plans = {
    S3_DATA_EVENTS         = "ENABLED"  # S3 Protection
    EKS_AUDIT_LOGS         = "DISABLED" # no EKS in use
    EBS_MALWARE_PROTECTION = "DISABLED" # extra cost per scan
    RDS_LOGIN_EVENTS       = "DISABLED" # no RDS in use
    LAMBDA_NETWORK_LOGS    = "DISABLED" # no Lambda in use
    RUNTIME_MONITORING     = "DISABLED" # needs an agent and VPC endpoints
    AI_PROTECTION          = "DISABLED" # no AI services in use
  }

  # One entry per member account and plan, for example "dev/S3_DATA_EVENTS".
  member_plans = {
    for pair in setproduct(keys(local.guardduty_members), keys(local.guardduty_plans)) :
    "${pair[0]}/${pair[1]}" => { member = pair[0], plan = pair[1] }
  }
}

# The Security account's own detector.
resource "aws_guardduty_detector_feature" "security" {
  provider    = aws.security
  for_each    = local.guardduty_plans
  detector_id = aws_guardduty_detector.security.id
  name        = each.key
  status      = each.value
}

# Member detectors are configured by the administrator (Security account).
resource "aws_guardduty_member_detector_feature" "this" {
  provider    = aws.security
  for_each    = local.member_plans
  detector_id = aws_guardduty_detector.security.id
  account_id  = local.guardduty_members[each.value.member].account_id
  name        = each.value.plan
  status      = local.guardduty_plans[each.value.plan]

  depends_on = [aws_guardduty_member.this]
}

# ---------------------------------------------------------------------------
# IAM Access Analyzer: one analyzer for the whole organisation
# ---------------------------------------------------------------------------

# Reports any resource in any account that is shared outside the organisation.
resource "aws_accessanalyzer_analyzer" "org" {
  provider      = aws.security
  analyzer_name = "org-external-access"
  type          = "ORGANIZATION"

  tags = { Project = "Portfolio", Env = "Security", Owner = "Emmy" }

  depends_on = [time_sleep.delegation]
}
