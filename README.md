# AWS Landing Zone
 
A secure AWS environment with multiple accounts, set up using AWS Organizations, IAM Identity Center and service control policies, and managed with Terraform. Each account has security controls, threat detection, central logging and cost alerts from the start.
 
The first workload running on it is a Django portfolio site: [secure-django-portfolio](https://github.com/emmanuelal99/secure-django-portfolio).
 
**Status:** Built and tested, then removed and imported into Terraform. The Dev and Security folders can each be removed with `terraform destroy` and rebuilt with `terraform apply` ([D-009](docs/design-decisions.md#d-009-one-terraform-folder-per-account-so-dev-or-security-can-be-destroyed-on-its-own)).
 
**Evidence:** screenshots of every control working are in the [evidence gallery](docs/evidence/README.md).
 
## Architecture
 
```
AWS Organization
├── Root ............................ DenyLeaveAndCloseAccount
├── Security OU ..................... region lock, protect-security, baseline-deny, tag policy
│   └── Security account ............ GuardDuty admin, Access Analyzer admin, CloudTrail log bucket
├── Workloads OU .................... same guardrails
│   └── Dev account ................. VPC, private subnet, S3 endpoint, workloads
└── Sandbox OU ...................... same guardrails (for experiments)
 
Management account .................. Organizations, Identity Center, org CloudTrail, budgets
```
 
```
Dev VPC 10.0.0.0/16 (eu-west-2)
├── Public subnet  10.0.0.0/28 ...... NAT gateway only, switched on when needed
├── Private subnet 10.0.1.0/24 ...... workloads, no public IP addresses
├── S3 gateway endpoint ............. private, free access to S3
└── Internet gateway ................ used by the NAT gateway and CloudFront VPC origins
```
 
## Design choices and trade-offs
 
Each decision explains what was chosen, why it was chosen and the cost. More details are in [design-decisions.md](docs/design-decisions.md).
 
### Foundation
 
| Choice | Why | Trade-off |
|---|---|---|
| **AWS Organizations and SCPs built by hand, not Control Tower** ([D-001](docs/design-decisions.md#d-001-aws-organizations-built-manually-instead-of-using-aws-control-tower)) | Every control is set up and managed directly, so I understand how it works rather than relying on AWS managed services. Control Tower enables AWS Config, which adds costs for recording changes. It also uses CloudFormation StackSets, which can conflict with Terraform, and takes longer to remove. | The downside is that account setup requires manual steps. There is no Account Factory, built-in control library or automatic drift detection. For organisations managing many accounts, Control Tower or Landing Zone Accelerator may be more suitable. |
| **A separate management account** | It manages the organisation, billing and sign-in. Keeping applications and workloads out of this account makes it easier to secure and monitor. | SCPs do not apply to the management account, so it is protected with other controls: no IAM users, MFA on the root account and alerts for root sign-ins. |
| **One Security account for logs and security tools** ([D-002](docs/design-decisions.md#d-002-using-one-security-account-for-logs-and-security-tooling)) | Logs and alerts are stored separately from the accounts being monitored. If someone gains access to Dev, they cannot delete the logs or disable GuardDuty. | Control Tower uses separate Log Archive and Audit accounts. Here, one account handles both to keep things simpler and cheaper. However, compromising this account exposes both the logs and security tools. |
| **A separate Dev account for workloads** | Any mistake or security breach in Dev stays within that account. It cannot access the organisation, logs or security tools. Its costs are also tracked separately. | Requires managing more accounts and sign-ins. |
| **Three OUs: Security, Workloads, Sandbox** | Security rules apply to OUs, so new accounts are protected as soon as they are added. Sandbox keeps experiments separate from Dev. | All three accounts currently use the same rules, although different rules can be set for each OU. |
 
### Guardrails
 
SCPs limit what users can do in an account, including administrators. They do not grant permissions; they only restrict them.
 
| Choice | Why | Trade-off |
|---|---|---|
| **Region lock: deny everything outside `eu-west-2`** ([D-004](docs/design-decisions.md#d-004-restrict-all-activity-to-eu-west-2)) | Keeps resources in one region, keeps data in the UK and stops stolen credentials from creating resources in unmonitored regions. | Some global AWS services need exceptions, such as IAM, CloudFront, ACM and WAF. The policy also blocks Admins from viewing resources in other regions. ([F-003](docs/findings.md#f-003-region-lock-blocks-investigation-in-other-regions-but-central-logs-keep-the-evidence)). |
| **baseline-deny: no IAM users, access keys or console passwords** | This SCP prevents long-term access keys from being created in member accounts, reducing the risk of stolen credentials being used. | Everyone and every tool must use SSO or IAM roles. Older tools that require access keys will not work. |
| **protect-security: only Admin can stop CloudTrail, GuardDuty, Access Analyzer, Config or Security Hub** | Prevents attackers from turning off logging, even with powerful permissions. | Admin and AWS's organisation access role are exempt. Admin access is limited to the Platform-Admins group, with 1-hour sessions. |
| **DenyLeaveAndCloseAccount, at the root** | Accounts cannot leave the organisation, remove their security rules or close themselves. | Closing an account must be done deliberately from the management account. |
| **Tag policy and an SCP for tags, used together** | The tag policy checks that the Project tag has the correct value ('Portfolio' or 'BusFleet'). The SCP makes sure the tag is added when an EC2 instance is created. Together, they ensure resources are tagged correctly so costs and ownership are clear. | These rules only apply to EC2 instances, volumes, VPCs, subnets and security groups. Other resources rely on Terraform to add tags. New projects must be added to the tag policy first. |
 
### Identity
 
| Choice | Why | Trade-off |
|---|---|---|
| **IAM Identity Center only, no IAM users** ([D-003](docs/design-decisions.md#d-003-sso-only-human-access-with-no-iam-users)) | One MFA-protected sign-in, short sessions and no access keys. Removing someone from a group immediately removes their access. | All access depends on Identity Center. If it goes down, only the root account can be used for emergency access. |
| **Access given to groups, not people** (Platform-Admins, Security-Audit, Developers) | Access reviews only require checking three groups, rather than managing users separately in each account. | Giving one person temporary access requires creating a new group or permission set. |
| **Four permission sets, each with one job** | **Admin** (1-hour sessions) for account-wide changes. **Auditor** (4 hours), read-only, for reviews and Terraform plans. **Developer** (4 hours) builds workloads but cannot create IAM roles. **PortfolioAdmin** (1 hour) can only open the admin tunnel. | More to maintain. The Auditor role needed small extra read permissions for some reviews ([F-008](docs/findings.md#f-008-read-only-auditor-role-could-not-read-cloudfront-function-code), [F-010](docs/findings.md#f-010-read-only-auditor-role-could-not-read-budgets-or-cost-anomaly-alerts)). |
| **Central root access management** | Dev and Security have no root password or access keys. Any root task is done through a short, logged session from the management account. |The management account still has a root user, protected by MFA and sign-in alerts. Some rare tasks, such as reopening a closed account, require help from AWS Support. |
 
### Detection and logging
 
| Choice | Why | Trade-off |
|---|---|---|
| **GuardDuty in every account, run from Security** ([D-005](docs/design-decisions.md#d-005-guardduty-enabled-for-the-whole-organisation-managed-from-the-security-account)) | Detects threats such as stolen credentials, crypto-mining and connections to known malicious IP addresses. All alerts go to one central account. | The main ongoing cost. Only basic threat detection and S3 Protection are enabled. Other features stay off until needed. All settings are managed through Terraform. ([F-011](docs/findings.md#f-011-guardduty-plans-that-should-be-off-were-on-in-the-management-account)), and each account is added manually in Terraform. This means destroying the infrastructure also removes all detectors. |
| **IAM Access Analyzer for the whole organisation** | Detects resources shared outside the organisation, such as public S3 buckets or roles that allow other AWS accounts access. It is free. | It only reports issues; it does not block them. Expected findings, such as roles that trust GitHub, must be reviewed and archived manually. |
| **One organisation CloudTrail trail, logs stored in the Security account** | Records API activity across all accounts in one central location that workload accounts cannot access. Log validation helps detect if logs have been changed or deleted. Only the break-glass Admin role can delete logs. The logs also remain after the Security infrastructure is destroyed. | Only management events are recorded. Data events, such as S3 object reads, are not included to keep costs down. |
| **Prowler on demand, not Security Hub and Config** ([D-006](docs/design-decisions.md#d-006-prowler-on-demand-instead-of-security-hub-and-aws-config)) | Prowler runs the same CIS security checks for free using read-only access. Security Hub and Config charge for checks and recorded changes in every account. | Changes between scans may go unnoticed until the next scan. There is also no history of changes to individual resources. In production, Security Hub and Config would be enabled. |
| **Root sign-in alert (EventBridge to email)** | Sends an email whenever the management account's root user signs in. | It only sends an alert. Someone must review it and take action. |
 
### Account defaults and network
 
| Choice | Why | Trade-off |
|---|---|---|
| **Safe defaults in every account:** EBS encryption, IMDSv2, S3 Block Public Access, password policy and ECR image scanning on push. | New resources are secure by default, even if someone forgets to configure them. IMDSv2 also helps protect server credentials from being stolen through web application vulnerabilities. | Older software that requires IMDSv1 will not work. These settings only apply to resources created after the defaults are enabled |
| **Private subnet with no internet route** | A server there cannot be reached from the internet and cannot reach out. | Anything that needs the internet, such as installing packages, has to wait for the NAT. |
| **NAT gateway on demand (`nat-on.sh` / `nat-off.sh`)** | Saves about $35 a month, and running servers cannot download tools or send data out. | Deployments and Session Manager only work while it is on, and it takes a few minutes to come up ([P-001](https://github.com/emmanuelal99/secure-django-portfolio/blob/main/docs/findings.md#p-001-session-manager-not-ready-straight-after-the-nat-is-turned-on)). Session Manager VPC endpoints would avoid this, but three are needed at about $7 a month each. |
| **S3 gateway endpoint** | Traffic to S3, including ECR image layers, stays inside AWS with the NAT off. Free. | Covers only S3 and DynamoDB. Every other AWS service still needs the NAT or its own paid endpoint. |
| **One Availability Zone** | Fewer subnets and no charges for traffic between zones. | An outage in that zone takes the workload down. A load balancer would need a second zone. |
 
### Cost alerts
 
| Choice | Why | Trade-off |
|---|---|---|
| **$15 monthly budget, alerts at 80% and 100%** | The whole organisation's spend is monitored from the management account. | Budgets send alerts when spending is high but do not stop further costs. |
| **Daily cost anomaly alerts from $3** | Catches sudden cost increases, such as a forgotten NAT, within a day instead of waiting until the end of the month. The default alert would not have triggered at this spending level. ([F-002](docs/findings.md#f-002-default-cost-anomaly-alert-could-not-fire-for-this-account)). | A low threshold can send alerts for small, expected changes. |
 
### Infrastructure as code
 
| Choice | Why | Trade-off |
|---|---|---|
| **Built in the console, then imported into Terraform** ([D-008](docs/design-decisions.md#d-008-how-the-existing-environment-was-brought-into-terraform)) | Each service was understood before writing the Terraform code. Every import was checked with a plan showing no changes, so nothing was accidentally rebuilt. | This took longer than using Terraform from the start and also revealed some settings that had changed. ([F-009](docs/findings.md#f-009-ebs-encryption-by-default-was-off-in-the-security-account)). |
| **One Terraform folder per account** ([D-009](docs/design-decisions.md#d-009-one-terraform-folder-per-account-so-dev-or-security-can-be-destroyed-on-its-own)) | Dev or Security can be destroyed and rebuilt with one command. The management folder, which handles accounts, sign-in, security rules and logs, is kept separate and never destroyed. | The downside is managing three separate Terraform states. Security gets account details directly from AWS Organizations instead of the management folder. |
| **Read-only by default** | Terraform uses the Auditor role unless an admin role is selected. This means a normal terraform plan cannot make changes. | The downside is that every change requires an extra flag, such as `-var dev_profile=dev-admin`. |
| **Local state** ([D-007](docs/design-decisions.md#d-007-terraform-state-is-stored-locally-one-state-per-project)) |No setup is needed, and it works well for one person. | The downside is no state locking or shared copy. Backups must be done manually. For a team, an S3 backend with locking would be better. |
 
## Infrastructure as code
 
| Folder | What it holds | Destroy? |
|---|---|---|
| `terraform/management` | Organisation, OUs and accounts, all permission sets and assignments, SCPs and tag policy, management account settings, cost alerts, CloudTrail log bucket | Never |
| `terraform/security` | GuardDuty in every account, organisation trail, Access Analyzer, delegated administrators, Security account settings | `terraform destroy` switches it all off |
| `terraform/dev` | Dev account settings, IMDSv2 defaults, Dev VPC and subnets | `terraform destroy` removes it |
 
Account IDs, email addresses and resource IDs come from references, data sources or a git-ignored `terraform.tfvars`, so none are written in the code. Import results: [evidence gallery](docs/evidence/README.md#terraform-import).
 
## Security review
 
The accounts were scanned with [Prowler](https://github.com/prowler-cloud/prowler) against CIS, and every finding was fixed, accepted or deferred with a written reason ([prowler-triage.md](docs/prowler-triage.md)). Screenshots: [Prowler evidence](docs/evidence/README.md#security-review-prowler).
 
| Account | Failed before | Failed after |
|---|---|---|
| Management | 75 | 72 |
| Security | 27 | 24 |
| Dev (platform findings) | 28 | 26 (after GuardDuty plan checks were added) |
 
Some failures are deliberate. For example, `vpc_different_regions` fails because the region lock allows only one region.
 
## Findings
 
Problems found while building and importing, each with the cause, the fix and the lesson ([findings.md](docs/findings.md)):
 
- **[F-002](docs/findings.md#f-002-default-cost-anomaly-alert-could-not-fire-for-this-account):** the default cost anomaly alert only fired for spending over $100 **and** 40%, and only emailed the root address.
- **[F-003](docs/findings.md#f-003-region-lock-blocks-investigation-in-other-regions-but-central-logs-keep-the-evidence):** the region lock also blocks read actions in other regions, even for Admin. CloudTrail showed which SCP was responsible.
- **[F-007](docs/findings.md#f-007-guardduty-could-not-be-turned-on-in-the-management-account-from-the-security-account):** the Security account could not turn on GuardDuty in the management account. The management account has to enable it first.
- **[F-008](docs/findings.md#f-008-read-only-auditor-role-could-not-read-cloudfront-function-code), [F-010](docs/findings.md#f-010-read-only-auditor-role-could-not-read-budgets-or-cost-anomaly-alerts):** the read-only Auditor role needed specific extra read actions to review CloudFront function code and cost guardrails.
- **[F-009](docs/findings.md#f-009-ebs-encryption-by-default-was-off-in-the-security-account):** EBS encryption by default was off in the Security account. Found while preparing the Terraform import, then fixed through Terraform.
- **[F-011](docs/findings.md#f-011-guardduty-plans-that-should-be-off-were-on-in-the-management-account):** a GuardDuty detector created from the command line used AWS's default plans, which turned on paid plans the design leaves off. Every plan is now set in code.
 
## Running a workload on the platform
 
[workload-onboarding.md](docs/workload-onboarding.md) explains what the platform provides and what a workload must do, with a checklist.
 
## Repository structure
 
```
policies/scp/           Service control policies (source for Terraform)
policies/tag/           Tag policy (source for Terraform)
scripts/                nat-on.sh and nat-off.sh
terraform/management/   Organisation, accounts, sign-in access, guardrails, cost alerts, log bucket (never destroyed)
terraform/security/     GuardDuty, CloudTrail trail, Access Analyzer, Security settings (apply / destroy)
terraform/dev/          Dev settings and network (apply / destroy)
docs/                   Design decisions, findings, Prowler triage, onboarding guide
docs/evidence/          Screenshots of each control, with private details covered
```
 
## Cost
 
Most of the landing zone is free, including accounts, OUs, SCPs, tag policies, Identity Center, Access Analyzer, VPCs and budgets. The main costs are GuardDuty, log storage (very cheap) and the NAT Gateway, which only costs money while running. GuardDuty can be removed by destroying the Security folder.
 