# Account-wide security settings in the Security account. Destroying this
# folder returns them to AWS defaults; applying it sets them again.

resource "aws_iam_account_password_policy" "security" {
  provider = aws.security

  minimum_password_length        = 14
  password_reuse_prevention      = 24
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = false # differs from the other accounts; no IAM users exist
  max_password_age               = 0
  hard_expiry                    = false
}

resource "aws_s3_account_public_access_block" "security" {
  provider = aws.security

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# Was off when imported (finding F-009). Enabled through Terraform.
resource "aws_ebs_encryption_by_default" "security" {
  provider = aws.security
  enabled  = true
}
