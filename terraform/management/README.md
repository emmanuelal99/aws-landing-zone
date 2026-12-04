# Management folder

The organisation itself. This folder is never destroyed.

It holds the organisation, OUs and member accounts, every permission set and
account assignment (so every sign-in profile keeps working), the SCPs and tag
policy, the management account's own settings, the budget and anomaly alerts,
and the CloudTrail log bucket, so the audit history is kept. See D-009.

Changes are made with a reviewed plan and the management Admin role:

```bash
terraform plan -var mgmt_profile=mgmt-admin -out=change.tfplan
terraform apply change.tfplan
```

There is no `terraform destroy` here: the organisation, the accounts, the
Admin permission set and the log bucket all have `prevent_destroy`.
