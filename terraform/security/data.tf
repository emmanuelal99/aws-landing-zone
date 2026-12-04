# Account IDs and email addresses are read from AWS Organizations, not
# from another folder's state file. No account ID or email address is written
# in code, so this folder needs no terraform.tfvars.

data "aws_organizations_organization" "this" {
  provider = aws.mgmt
}

locals {
  accounts = { for a in data.aws_organizations_organization.this.accounts : a.name => a }

  mgmt_account_id    = data.aws_organizations_organization.this.master_account_id
  mgmt_account_email = data.aws_organizations_organization.this.master_account_email

  security_account_id = local.accounts["Security"].id
  dev_account_id      = local.accounts["Dev"].id
  dev_account_email   = local.accounts["Dev"].email
}
