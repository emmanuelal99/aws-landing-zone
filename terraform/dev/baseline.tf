# Account-wide security settings in the Dev account. Destroying this folder
# returns them to AWS defaults; applying it sets them again.

resource "aws_iam_account_password_policy" "dev" {
  minimum_password_length        = 14
  password_reuse_prevention      = 24
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 0
  hard_expiry                    = false
}

resource "aws_s3_account_public_access_block" "dev" {
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_ebs_encryption_by_default" "dev" {
  enabled = true
}

# Scan every repository in the account when an image is pushed.
resource "aws_ecr_registry_scanning_configuration" "dev" {
  scan_type = "BASIC"

  rule {
    scan_frequency = "SCAN_ON_PUSH"
    repository_filter {
      filter      = "*"
      filter_type = "WILDCARD"
    }
  }
}

# Every new EC2 instance in Dev must use IMDSv2 (session tokens). Hop limit 2
# lets containers on an instance reach the metadata service.
resource "aws_ec2_instance_metadata_defaults" "dev" {
  http_tokens                 = "required"
  http_put_response_hop_limit = 2
}
