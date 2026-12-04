# Account-wide security settings for the management account.
# The Security and Dev accounts' settings are in their own folders.

resource "aws_iam_account_password_policy" "mgmt" {
  provider = aws.mgmt

  minimum_password_length        = 14
  password_reuse_prevention      = 24
  require_lowercase_characters   = true
  require_uppercase_characters   = true
  require_numbers                = true
  require_symbols                = true
  allow_users_to_change_password = true
  max_password_age               = 0 # no forced expiry (NCSC and NIST guidance)
  hard_expiry                    = false
}

resource "aws_s3_account_public_access_block" "mgmt" {
  provider = aws.mgmt

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_ebs_encryption_by_default" "mgmt" {
  provider = aws.mgmt
  enabled  = true
}
