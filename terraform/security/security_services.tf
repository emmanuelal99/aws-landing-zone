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
  # AWS reports an enabled member as "invited", so that value is ignored.
  invite = false

  lifecycle {
    ignore_changes = [invite]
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
# Protection plans (D-005): foundational detection plus S3 Protection only.
# Other plans stay at their defaults and are checked after each apply.
# ---------------------------------------------------------------------------

resource "aws_guardduty_detector_feature" "security_s3" {
  provider    = aws.security
  detector_id = aws_guardduty_detector.security.id
  name        = "S3_DATA_EVENTS"
  status      = "ENABLED"
}

resource "aws_guardduty_member_detector_feature" "s3" {
  provider    = aws.security
  for_each    = local.guardduty_members
  detector_id = aws_guardduty_detector.security.id
  account_id  = each.value.account_id
  name        = "S3_DATA_EVENTS"
  status      = "ENABLED"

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

  depends_on = [time_sleep.delegation]
}
