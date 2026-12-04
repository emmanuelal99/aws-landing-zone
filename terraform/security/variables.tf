# AWS CLI profiles used by each provider. The defaults are read-only (audit)
# roles, so a normal "terraform plan" can never change anything. Write roles
# are chosen on purpose on the command line (see README.md in this folder).
# The Dev profile is needed because GuardDuty runs a detector in Dev too.

variable "dev_profile" {
  description = "AWS CLI profile for the Dev account"
  type        = string
  default     = "dev-audit"
}

variable "mgmt_profile" {
  description = "AWS CLI profile for the management account"
  type        = string
  default     = "mgmt-audit"
}

variable "security_profile" {
  description = "AWS CLI profile for the Security account"
  type        = string
  default     = "sec-audit"
}
