# This folder manages the organisation from the management account, plus the
# CloudTrail log bucket in the Security account. There is no Dev provider.

# Management account
provider "aws" {
  alias   = "mgmt"
  region  = "eu-west-2"
  profile = var.mgmt_profile
}

# Security account
provider "aws" {
  alias   = "security"
  region  = "eu-west-2"
  profile = var.security_profile
}
