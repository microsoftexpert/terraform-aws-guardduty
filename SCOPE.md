# terraform-aws-guardduty — SCOPE

Composite module for Amazon GuardDuty: the detector, suppression/archival filters, optional
member accounts, an optional S3 publishing destination, and optional trusted-IP / threat-intel
sets. A single module call enables continuous threat detection aligned with the Casey's
(NPI / GLBA / FCA) baseline. **GuardDuty allows exactly one detector per Region per account.**

- **Module type:** Composite
- **Primary resource (keystone):** `aws_guardduty_detector.this`

## In-scope resources

The module manages **all** of the following (allow-list):

- `aws_guardduty_detector` — keystone (the detector; one per Region)
- `aws_guardduty_filter` — finding filters / suppression rules (`map(object(...))`, `for_each`)
- `aws_guardduty_member` — optional member-account invitations (`map(object(...))`, `for_each`)
- `aws_guardduty_publishing_destination` — optional findings export to S3
- `aws_guardduty_ipset` — optional trusted-IP allow lists (`map(object(...))`, `for_each`)
- `aws_guardduty_threatintelset` — optional threat-intel deny lists (`map(object(...))`, `for_each`)

## Out-of-scope resources (consumed by reference)

Referenced by `arn`, never created here:

- S3 bucket for findings publishing — `destination_arn` (from `terraform-aws-s3-bucket`)
- KMS CMK encrypting the publishing destination — `kms_key_arn` (from `terraform-aws-kms`)
- IP/threat-list source objects in S3 — by S3 object URI
- Member AWS accounts — referenced by account id / email (not created here)

## Consumes

| Input | Type | Source module |
|---|---|---|
| `publishing_destination.destination_arn` | `string` (S3 bucket ARN) | `terraform-aws-s3-bucket` |
| `publishing_destination.kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `ip_sets[*].location` | `string` (S3 object URI) | `terraform-aws-s3-bucket` |
| `threatintel_sets[*].location` | `string` (S3 object URI) | `terraform-aws-s3-bucket` |

## Required IAM permissions

Least-privilege actions the Terraform identity needs:

| Action | Required for |
|---|---|
| `guardduty:CreateDetector`, `guardduty:DeleteDetector`, `guardduty:GetDetector`, `guardduty:UpdateDetector` | Detector lifecycle |
| `guardduty:CreateFilter`, `guardduty:UpdateFilter`, `guardduty:DeleteFilter`, `guardduty:GetFilter` | Filters |
| `guardduty:CreateMembers`, `guardduty:DeleteMembers`, `guardduty:InviteMembers`, `guardduty:GetMembers` | Member accounts |
| `guardduty:CreatePublishingDestination`, `guardduty:UpdatePublishingDestination`, `guardduty:DeletePublishingDestination` | S3 publishing |
| `guardduty:CreateIPSet`, `guardduty:UpdateIPSet`, `guardduty:DeleteIPSet` | Trusted IP sets |
| `guardduty:CreateThreatIntelSet`, `guardduty:UpdateThreatIntelSet`, `guardduty:DeleteThreatIntelSet` | Threat-intel sets |
| `guardduty:TagResource`, `guardduty:UntagResource`, `guardduty:ListTagsForResource` | Tagging |
| `iam:CreateServiceLinkedRole` (for `guardduty.amazonaws.com`) | SLR auto-creation on first enable |
| `guardduty:EnableOrganizationAdminAccount` | Org-wide delegated admin (optional) |
| `s3:PutObject` / `kms:GenerateDataKey` (granted to GuardDuty on the bucket/key, not the TF identity) | Findings publishing |

No `iam:PassRole` required by this module.

## AWS Prerequisites

- **Service-linked role:** GuardDuty uses `AWSServiceRoleForAmazonGuardDuty` (auto-created via
  `iam:CreateServiceLinkedRole` on first detector enablement).
- **One detector per Region:** GuardDuty allows exactly **one detector per account per Region**.
  Creating a second in the same Region fails — design accordingly.
- **Publishing destination (optional):** the target S3 bucket policy must allow
  `guardduty.amazonaws.com` to `s3:PutObject`, and the KMS key policy must allow GuardDuty to
  `kms:GenerateDataKey`. Wire `destination_arn` from `terraform-aws-s3-bucket` and `kms_key_arn`
  from `terraform-aws-kms`.
- **Organization-wide (optional):** multi-account GuardDuty requires AWS Organizations and a
  **delegated administrator** (`guardduty:EnableOrganizationAdminAccount` from the management
  account); members are then added by account id/email.
- **Quotas** (per [Amazon GuardDuty quotas](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_limits.html) — Region-specific, **none adjustable**):
  - **1 detector** per account per Region.
  - **100 saved filters** per account per Region.
  - **1 trusted IP set** per account per Region — `ip_sets` should hold **at most one** entry.
  - **6 threat-intel sets** per account per Region.
  - **2,000** IPs/CIDRs per trusted IP list; **250,000** per threat IP list; **35 MB** max list file size.
  - **5,000** member accounts by invitation (**50,000** via AWS Organizations).
  - **90-day** finding retention.

## Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Detector id | references / member association |
| `detector_id` | Detector id (explicit alias of `id`) | filters, members, publishing dest |
| `arn` | Detector ARN (`arn:<partition>:guardduty:<region>:<acct>:detector/<id>`) — cross-resource reference type | Security Hub integration, audit |
| `account_id` | Account the detector belongs to | audit |
| `tags_all` | All tags incl. provider `default_tags` (on the detector) | governance/audit |
| `filter_arns` | Map of filter name → filter ARN | audit |
| `member_account_ids` | Map of member label → account id | org rollup |
| `member_relationship_statuses` | Map of member label → relationship status | monitoring |
| `publishing_destination_id` / `publishing_destination_arn` | Publishing destination id / ARN (`null` when unconfigured) | export audit |
| `ip_set_ids` / `ip_set_arns` | Maps of IP set name → id / ARN | audit |
| `threatintel_set_ids` / `threatintel_set_arns` | Maps of threat-intel set name → id / ARN | audit |

## Provider gotchas

- **One detector per Region (hard limit).** Do not instantiate this module twice in the same
  account+Region; the second `aws_guardduty_detector` will fail.
- **`enable` toggles, but the detector is regional and singular.** Disabling deletes findings
  history after a retention period — treat disable as destructive.
- **Publishing destination validation.** GuardDuty validates the S3 bucket + KMS key policies
  at create time; if the bucket/key policy is missing the GuardDuty grant, creation fails.
- **Feature/data-source toggles** (S3 protection, EKS/Runtime/Malware protection) are nested
  configuration that changed shape across provider versions — render via `dynamic` blocks with
  `try(...)` on optional nested fields.
- **`tags` vs `tags_all`.** `var.tags` flows to taggable GuardDuty resources (detector, filters,
  publishing destination, IP/threat sets); **`aws_guardduty_member` is NOT taggable.** `tags_all`
  (on the detector) is the computed merge over provider `default_tags` (resource tags win); child
  collections additionally merge per-item tags over `var.tags` (per-item wins). `default_tags` is
  the caller's concern.
- **Force-new fields.** A filter's `name` (map key) is FORCE-NEW; an IP/threat set's `name` (map
  key) and `format` are FORCE-NEW; the publishing destination's `destination_type` and a member's
  `account_id` are FORCE-NEW. The detector's `enable`, `finding_publishing_frequency`, and
  `datasources` are mutable in place.
- **`arn` is the cross-resource reference type.**

## Secure-by-default decisions

| Posture | Default | Opt-out |
|---|---|---|
| Detector | enabled (`enable = true`) | disable (discouraged — stops threat detection) |
| Finding publishing frequency | `FIFTEEN_MINUTES` (fastest) | `ONE_HOUR` / `SIX_HOURS` |
| Protection plans | S3 Protection, EKS audit logs, and Malware Protection (EBS scan) ON via `datasources` | toggle off per-feature, or `datasources = null` (Runtime/RDS/Lambda plans are out of `datasources` scope) |
| Findings export | export to an SSE-KMS S3 bucket recommended | omit publishing destination |
| Suppression filters | none by default (no findings hidden) | add `filters` to archive known-benign findings |

## Design decisions

- One composite owns the detector plus filters, members, publishing destination, and IP/threat
  sets so a single call yields a fully configured threat-detection posture.
- The findings S3 bucket and KMS key are deliberately **out of scope** (referenced by ARN) —
  they are shared governance resources owned by `terraform-aws-s3-bucket` / `terraform-aws-kms`.
- Members, publishing, filters, IP sets, and threat-intel sets are all **optional**
  (`map(object(...))` defaulting `{}` / nullable) and rendered via `for_each` / `dynamic`
  blocks. Org delegated-admin is documented as a prerequisite rather than managed here.
