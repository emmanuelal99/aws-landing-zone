# AWS CLI profile for the Dev account. The default is the read-only audit
# role, so a normal "terraform plan" can never change anything. The Admin role
# is chosen on the command line to apply or destroy:
#   terraform apply -var dev_profile=dev-admin

variable "dev_profile" {
  description = "AWS CLI profile for the Dev account"
  type        = string
  default     = "dev-audit"
}
