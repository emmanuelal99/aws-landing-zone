# Dev account only.
provider "aws" {
  region  = "eu-west-2"
  profile = var.dev_profile
}
