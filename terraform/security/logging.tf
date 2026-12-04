# Organisation CloudTrail. The trail is defined in the management account and
# writes to the log bucket in the Security account. The bucket is in the
# management folder, so the logs stay when this folder is destroyed (D-009).

locals {
  # Must match aws_s3_bucket.cloudtrail_logs in management/logging.tf.
  cloudtrail_bucket = "portfolio-org-cloudtrail-logs--${local.security_account_id}-eu-west-2-an"
}

resource "aws_cloudtrail" "org" {
  provider = aws.mgmt

  name                          = "org-trail" # the log bucket policy allows only this name
  s3_bucket_name                = local.cloudtrail_bucket
  is_organization_trail         = true
  is_multi_region_trail         = true
  include_global_service_events = true
  enable_log_file_validation    = true # signed digest files detect edited or deleted logs
  enable_logging                = true

  # Management events only. Data events (for example S3 object reads) are not
  # recorded, to keep cost low.
  advanced_event_selector {
    name = "Management events selector"

    field_selector {
      field  = "eventCategory"
      equals = ["Management"]
    }
  }

  tags = { Project = "Portfolio", Env = "Management", Owner = "Emmy" }
}
