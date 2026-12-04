# Security folder

Everything the Security account runs for the organisation, and everything
that costs money to keep on: GuardDuty in every account (Security, management
and Dev), the organisation CloudTrail trail, IAM Access Analyzer, the
delegated administrators, and the Security account's own settings. See D-009.

```bash
ADMIN="-var mgmt_profile=mgmt-admin -var security_profile=sec-admin -var dev_profile=dev-admin"

terraform apply   $ADMIN    # build or rebuild
terraform destroy $ADMIN    # switch off
```

All three Admin profiles are needed because GuardDuty and the trail touch all
three accounts. The CloudTrail log bucket and its logs are in the management
folder, so a destroy here never deletes the audit history.
