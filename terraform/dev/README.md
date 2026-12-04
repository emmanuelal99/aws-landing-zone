# Dev folder

The Dev account's own settings (password policy, S3 Block Public Access, EBS
encryption, ECR scanning, IMDSv2 defaults) and the Dev network. See D-009.

```bash
terraform apply   -var dev_profile=dev-admin    # build or rebuild
terraform destroy -var dev_profile=dev-admin    # remove
```

Destroy any workload in Dev (for example the bus fleet app) first: the
network and account settings it relies on are removed here. The Dev account
itself stays open, and GuardDuty in Dev is controlled by the security folder.
