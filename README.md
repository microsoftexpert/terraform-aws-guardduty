# 🟧 AWS **GuardDuty** Terraform Module

> **Stands up continuous, account-wide threat detection in one call — the regional GuardDuty detector with all protection plans on, plus suppression filters, member-account invitations, an encrypted S3 findings export, and trusted-IP / threat-intel lists, all correctly ordered and secure-by-default.** Built for the AWS provider **v6.x**.

[![Terraform](https://img.shields.io/badge/Terraform-%3E%3D1.12-7B42BC)](https://www.terraform.io)
[![aws](https://img.shields.io/badge/aws-6.x-FF9900)](https://registry.terraform.io/providers/hashicorp/aws/latest)
[![module](https://img.shields.io/badge/module-v1.0.0-1F6FEB)](#)
[![type](https://img.shields.io/badge/type-composite-8957E5)](#)
[![resources](https://img.shields.io/badge/resources-6-2E7D32)](#)

---

## 🧩 Overview

- 🛡️ **Threat detection, fully wired.** Creates `aws_guardduty_detector` (the keystone) plus everything that is meaningless without it: finding filters, member-account invitations, an S3 publishing destination, and trusted-IP / threat-intel sets.
- 🟢 **On by default.** The secure baseline enables the detector, turns on **every supported protection plan** (S3 Protection, EKS audit-log monitoring, Malware Protection / EBS scan), and selects the **fastest** finding-publishing cadence (`FIFTEEN_MINUTES`) — the tightest detection-to-response loop for a regulated FI.
- 🔁 **Correct ordering, automatically.** Every child resource references the detector by `id`, so Terraform's dependency graph encodes `detector → filters / members / publishing / IP sets / threat sets` and tears down in reverse on destroy.
- 🔐 **Encrypted export.** Wire `destination_arn` from `terraform-aws-s3-bucket` and `kms_key_arn` from `terraform-aws-kms` to ship findings to an SSE-KMS bucket — GuardDuty **requires** a KMS key for the publishing destination.
- 🧮 **Collections as data.** `filters`, `members`, `ip_sets`, and `threatintel_sets` are `map(object(...))` collections rendered with `for_each` — keyed by stable caller strings, with per-item `tags` merged over module tags.
- 🏢 **Multi-account ready.** Supply `members` in the delegated-administrator account to invite/associate member accounts under this detector.
- 🏷️ **Tags where they're accepted.** `var.tags` flows to the **taggable** GuardDuty resources (detector, filters, publishing destination, IP sets, threat-intel sets) and merges with provider `default_tags`; **members are not taggable**.

> 💡 **Why it matters:** GuardDuty is the account's always-on intrusion-detection sensor — it analyzes CloudTrail, VPC flow logs, DNS logs, S3 data events, EKS audit logs, and EBS volumes for compromise. For an FI under regulatory oversight handling PII, a detector that is enabled, fully covered, fast-publishing, and exporting to an encrypted audit bucket is the difference between catching a breach in minutes and discovering it in a forensic review. One consistent module keeps that posture identical across every account and Region.

---

## ❤️ Support this project

If these Terraform modules have been helpful to you or your organization, I'd appreciate your support in any of the following ways:

- ⭐ **Star this repository** to help others discover this Terraform module.
- 🤝 **Connect with me on LinkedIn:** [linkedin.com/in/microsoftexpert](https://www.linkedin.com/in/microsoftexpert)
- ☕ **Buy me a coffee:** [buymeacoffee.com/microsoftexpert](https://buymeacoffee.com/microsoftexpert)

Whether it's a star, a professional connection, or a coffee, every gesture helps keep these modules actively maintained and continually improving. Thank you for being part of the community!

---

## 🗺️ Where this fits in the family

`terraform-aws-guardduty` is a **security consumer** — it wires foundation resources (a findings bucket, a CMK) into the account's threat-detection plane and feeds findings downstream to aggregation and response.

```mermaid
flowchart LR
 s3["terraform-aws-s3-bucket<br/>findings export + IP/threat lists"]
 kms["terraform-aws-kms<br/>publishing CMK"]
 gd["terraform-aws-guardduty"]
 hub["terraform-aws-security-hub<br/>findings aggregation"]
 eb["terraform-aws-eventbridge<br/>finding-driven response"]
 cfg["terraform-aws-config<br/>compliance plane"]

 s3 -->|"destination_arn / ip_sets[*].location"| gd
 kms -->|"kms_key_arn"| gd
 gd -.->|"findings"| hub
 gd -.->|"finding events"| eb
 cfg -.->|"governance peer"| gd

 style gd fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
```

---

## 🧬 What this module builds

```mermaid
flowchart TD
 subgraph mod["terraform-aws-guardduty"]
 det["aws_guardduty_detector.this<br/>(keystone)<br/>enable + datasources + frequency"]
 filt["aws_guardduty_filter.this<br/>for_each filters"]
 mem["aws_guardduty_member.this<br/>for_each members"]
 pub["aws_guardduty_publishing_destination.this<br/>optional, guarded for_each"]
 ip["aws_guardduty_ipset.this<br/>for_each ip_sets"]
 ti["aws_guardduty_threatintelset.this<br/>for_each threatintel_sets"]
 end

 det --> filt
 det --> mem
 det --> pub
 det --> ip
 det --> ti

 style det fill:#FF9900,color:#fff,stroke:#cc7a00,stroke-width:2px
 style pub stroke-dasharray: 5 5
 style mem stroke-dasharray: 5 5
```

| Resource | Count | Created when |
|---|---|---|
| `aws_guardduty_detector.this` | 1 | always (keystone) |
| `aws_guardduty_filter.this` | 0..N | one per `filters` entry |
| `aws_guardduty_member.this` | 0..N | one per `members` entry |
| `aws_guardduty_publishing_destination.this` | 0 or 1 | `publishing_destination != null` |
| `aws_guardduty_ipset.this` | 0..N | one per `ip_sets` entry (**max 1 per Region**) |
| `aws_guardduty_threatintelset.this` | 0..N | one per `threatintel_sets` entry (**max 6 per Region**) |

---

## ✅ Provider / Versions

| Requirement | Version |
|---|---|
| Terraform | `>= 1.12.0` |
| `hashicorp/aws` | `>= 6.0, < 7.0` |

The module declares only a `required_providers` block (`providers.tf`) and inherits the configured provider. There is **no `provider {}` block** and **no credential variable** — credentials resolve through the standard AWS chain at the root/pipeline level (env vars → SSO/shared credentials → `assume_role` → instance profile / IRSA → OIDC web identity). GuardDuty is **regional**: the detector and all children are created in the inherited provider's Region. To cover multiple Regions, instantiate this module once per Region with provider aliases.

---

## 🔑 Required IAM Permissions

Least-privilege actions the **Terraform execution identity** needs to manage this module.

| Action | Required for | Notes |
|---|---|---|
| `guardduty:CreateDetector`, `guardduty:DeleteDetector`, `guardduty:GetDetector`, `guardduty:UpdateDetector` | Detector lifecycle | One detector per account per Region |
| `guardduty:CreateFilter`, `guardduty:UpdateFilter`, `guardduty:DeleteFilter`, `guardduty:GetFilter` | Finding filters | Only when `filters` is set |
| `guardduty:CreateMembers`, `guardduty:DeleteMembers`, `guardduty:InviteMembers`, `guardduty:GetMembers`, `guardduty:DisassociateMembers` | Member accounts | Primary (admin) account only; when `members` is set |
| `guardduty:CreatePublishingDestination`, `guardduty:UpdatePublishingDestination`, `guardduty:DeletePublishingDestination`, `guardduty:DescribePublishingDestination` | S3 findings export | Only when `publishing_destination` is set |
| `guardduty:CreateIPSet`, `guardduty:UpdateIPSet`, `guardduty:DeleteIPSet`, `guardduty:GetIPSet` | Trusted IP sets | Only when `ip_sets` is set |
| `guardduty:CreateThreatIntelSet`, `guardduty:UpdateThreatIntelSet`, `guardduty:DeleteThreatIntelSet`, `guardduty:GetThreatIntelSet` | Threat-intel sets | Only when `threatintel_sets` is set |
| `guardduty:TagResource`, `guardduty:UntagResource`, `guardduty:ListTagsForResource` | Tagging | Detector, filters, publishing dest, IP/threat sets (members untaggable) |
| `iam:CreateServiceLinkedRole` | SLR auto-creation for `guardduty.amazonaws.com` | First detector enablement only |
| `guardduty:EnableOrganizationAdminAccount` | Org-wide delegated administrator | Management account only; optional (out of module scope) |

> 🔒 **The publishing grants are not on the Terraform identity.** The findings bucket policy must grant **`guardduty.amazonaws.com`** `s3:PutObject` / `s3:GetBucketLocation`, and the CMK key policy must grant GuardDuty `kms:GenerateDataKey` / `kms:Decrypt`. These are configured on the bucket (`terraform-aws-s3-bucket`) and key (`terraform-aws-kms`), **not** here — GuardDuty validates them at create time and `CreatePublishingDestination` fails if they are missing.

> ℹ️ **No `iam:PassRole`.** GuardDuty uses a service-linked role it manages itself; this module passes no IAM role.

---

## 📋 AWS Prerequisites

- **Service-linked role.** GuardDuty uses `AWSServiceRoleForAmazonGuardDuty` (auto-created via `iam:CreateServiceLinkedRole` on first detector enablement). No customer role is passed.
- **One detector per Region (hard limit).** GuardDuty allows exactly **one detector per account per Region** — not adjustable. Instantiating this module twice in the same account+Region fails on the second detector. Use provider aliases (one module instance per Region).
- **Publishing destination (optional).** The target S3 bucket policy must allow `guardduty.amazonaws.com` to `s3:PutObject` + `s3:GetBucketLocation`, and the **KMS key is mandatory** — GuardDuty enforces SSE-KMS on exported findings and the key policy must allow GuardDuty `kms:GenerateDataKey`. Wire `destination_arn` from `terraform-aws-s3-bucket` and `kms_key_arn` from `terraform-aws-kms`. See [Exporting findings](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_exportfindings.html).
- **Trusted-IP / threat-intel list sources.** `ip_sets[*].location` / `threatintel_sets[*].location` point at an S3 object (or HTTPS URL); the object must exist and be readable before apply. Lists can be `TXT`, `STIX`, `OTX_CSV`, `ALIEN_VAULT`, `PROOF_POINT`, or `FIRE_EYE`. Only the **primary** account may manage IP/threat sets.
- **Organization-wide (optional).** Multi-account GuardDuty requires AWS Organizations and a **delegated administrator** (`guardduty:EnableOrganizationAdminAccount` from the management account). That delegation is a **prerequisite**, not managed here; once delegated, add accounts via `members`.
- **Quotas** (per [Amazon GuardDuty quotas](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_limits.html) — Region-specific, **none adjustable**):
 - **1 detector** per account per Region.
 - **100 saved filters** per account per Region.
 - **1 trusted IP set** per account per Region — so `ip_sets` should hold **at most one** entry.
 - **6 threat-intel sets** per account per Region.
 - **2,000** IPs/CIDRs per trusted IP list; **250,000** per threat IP list; **35 MB** max list file size.
 - **5,000** member accounts by invitation (**50,000** via AWS Organizations).
 - **90-day** finding retention (not adjustable).

---

## 📁 Module Structure

```
terraform-aws-guardduty/
├── providers.tf # required_providers (aws >= 6.0, < 7.0); no provider block
├── variables.tf # enable → frequency → datasources → filters → members → publishing → ip/threat sets → tags → timeouts
├── main.tf # detector (this) → filters / members / publishing / ip sets / threat sets
├── outputs.tf # id + arn + detector/member/publishing/ip/threat attrs + tags_all
├── README.md # this file
└── SCOPE.md # in/out-of-scope, IAM permissions, prerequisites, gotchas
```

---

## ⚙️ Quick Start

Smallest secure call — detector on, every protection plan enabled, fastest publishing:

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # Secure defaults already on: enable = true, all protection plans ON,
  # finding_publishing_frequency = FIFTEEN_MINUTES. No further input needed
  # for the single-account baseline.

  tags = {
    Environment = "prod"
    CostCenter  = "1234"
  }
}
```

---

## 🔌 Cross-Module Contract

### Consumes

| Input | Type | Source module |
|---|---|---|
| `publishing_destination.destination_arn` | `string` (S3 bucket ARN, ±prefix) | `terraform-aws-s3-bucket` |
| `publishing_destination.kms_key_arn` | `string` (KMS key ARN) | `terraform-aws-kms` |
| `ip_sets[*].location` | `string` (S3 object URI / HTTPS) | `terraform-aws-s3-bucket` |
| `threatintel_sets[*].location` | `string` (S3 object URI / HTTPS) | `terraform-aws-s3-bucket` |
| `members[*].account_id` / `.email` | `string` | member AWS accounts (not created here) |

### Emits

| Output | Description | Consumed by |
|---|---|---|
| `id` | Detector id | references / member association |
| `detector_id` | Detector id (explicit alias of `id`) | filters, members, publishing dest, Security Hub integration |
| `arn` | Detector ARN (`arn:<partition>:guardduty:<region>:<account>:detector/<id>`) — cross-resource reference type | Security Hub, audit |
| `account_id` | Account that owns the detector | audit |
| `tags_all` | All tags incl. provider `default_tags` on the detector | governance/audit |
| `filter_arns` | Map of filter name → filter ARN | audit |
| `member_account_ids` | Map of member label → account id | org rollup |
| `member_relationship_statuses` | Map of member label → relationship status | monitoring |
| `publishing_destination_id` / `publishing_destination_arn` | Publishing destination id / ARN (else `null`) | export audit |
| `ip_set_ids` / `ip_set_arns` | Maps of IP set name → id / ARN | audit |
| `threatintel_set_ids` / `threatintel_set_arns` | Maps of threat-intel set name → id / ARN | audit |

---

## 📚 Example Library

<details>
<summary><strong>1 · Minimal secure baseline (detector on, all plans, fast publishing)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # enable = true, all protection plans ON, FIFTEEN_MINUTES — all defaults.
}
```
</details>

<details>
<summary><strong>2 · Tags (merge with provider <code>default_tags</code>)</strong></summary>

```hcl
# Caller's provider block owns default_tags; the module never sets it.
provider "aws" {
  default_tags { tags = { Owner = "security", ManagedBy = "terraform" } }
}

module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  tags = {
    Environment = "prod" # resource tag — wins over default_tags on key conflict
    DataClass   = "internal"
  }
}
# module.guardduty.tags_all == { Owner, ManagedBy, Environment, DataClass }
# Members are NOT taggable; all other GuardDuty resources receive these tags.
```
</details>

<details>
<summary><strong>3 · Encrypted findings export to S3 (customer-managed KMS)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  publishing_destination = {
    destination_arn = "${module.findings_bucket.arn}/guardduty" # from terraform-aws-s3-bucket
    kms_key_arn     = module.findings_kms.arn                   # from terraform-aws-kms (REQUIRED)
  }
}
# The bucket policy must allow guardduty.amazonaws.com s3:PutObject + s3:GetBucketLocation,
# and the CMK policy must allow guardduty.amazonaws.com kms:GenerateDataKey — or apply fails.
```
</details>

<details>
<summary><strong>4 · Tune publishing cadence (cost / noise tradeoff)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # Opt-out of the fastest default (documented exception). New findings still
  # publish immediately; this only affects UPDATES to existing findings.
  finding_publishing_frequency = "SIX_HOURS" # default FIFTEEN_MINUTES
}
```
</details>

<details>
<summary><strong>5 · Opt a single protection plan out (keep the rest on)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # Every plan defaults to enabled; turn off only EKS audit-log monitoring.
  datasources = {
    kubernetes = { audit_logs = { enable = false } }
    # s3_logs and malware_protection stay ON (their nested enable defaults to true)
  }
}
```
</details>

<details>
<summary><strong>6 · Omit the (deprecated) datasources block entirely</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # Manage feature toggles out-of-band (aws_guardduty_detector_feature) — render no
  # datasources block at all. The detector stays enabled; features default to AWS's.
  datasources = null
}
```
</details>

<details>
<summary><strong>7 · Suppression filter — auto-archive vetted, known-benign findings</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  filters = {
    archive-low-sev-test-vpc = {
      action      = "ARCHIVE" # ARCHIVE auto-archives matches | NOOP takes no action
      rank        = 1         # application order (1 = first)
      description = "Suppress low-severity findings from the sandbox VPC"
      finding_criteria = {
        "severity"                                         = { less_than = "4" }
        "resource.instanceDetails.networkInterfaces.vpcId" = { equals = ["vpc-0abc123"] }
      }
      tags = { Reviewed = "2026-06" }
    }
  }
}
# Never use ARCHIVE to mask genuine risk — only to hide reviewed, known-benign noise.
```
</details>

<details>
<summary><strong>8 · Trusted IP allow-list (max ONE per Region)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  ip_sets = {
    corp-egress = {
      location = "https://s3.amazonaws.com/${module.trusted_lists.id}/trusted-ips.txt" # from terraform-aws-s3-bucket
      format   = "TXT"
      activate = true
    }
  }
  # GuardDuty allows exactly ONE trusted IP set per account per Region — keep this map to a single entry.
  # IPs on a trusted list are NOT flagged; suppressing detection for a range is a security decision.
}
```
</details>

<details>
<summary><strong>9 · Threat-intel deny-list(s) (up to 6 per Region)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  threatintel_sets = {
    known-bad-actors = {
      location = "s3://${module.trusted_lists.id}/threat-list.txt" # from terraform-aws-s3-bucket
      format   = "TXT"
      activate = true
    }
    stix-feed = {
      location = "s3://${module.trusted_lists.id}/feed.stix"
      format   = "STIX"
    }
  }
  # IPs/domains on a threat-intel list GENERATE findings; AWS-managed threat intel still applies too.
}
```
</details>

<details>
<summary><strong>10 · Multi-account: invite member accounts (primary/admin account)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  members = {
    audit = {
      account_id = "123456789012"
      email      = "security+audit@financialpartners.com"
      invite     = true # send/refresh the invitation
    }
    sandbox = {
      account_id                 = "444455556666"
      email                      = "security+sandbox@financialpartners.com"
      disable_email_notification = true
    }
  }
  # Valid only in the GuardDuty primary (delegated-admin) account. Members are not taggable.
}
```
</details>

<details>
<summary><strong>11 · Member operation timeouts</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  members  = { audit = { account_id = "123456789012", email = "security+audit@financialpartners.com" } }
  timeouts = { create = "10m", update = "10m" } # member ops are the only sub-resource exposing timeouts
}
```
</details>

<details>
<summary><strong>12 · Suspend monitoring without deleting findings (discouraged)</strong></summary>

```hcl
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  # Secure-by-default opt-out: stops monitoring but retains existing findings.
  # NOT the same as destroying the detector (which deletes findings). Discouraged for PII/privacy-regulation.
  enable = false
}
```
</details>

<details>
<summary><strong>13 · Multi-Region coverage with provider aliases</strong></summary>

```hcl
# GuardDuty is regional and singular — one detector per Region. Instantiate per Region.
provider "aws" { region = "us-east-1" }
provider "aws" { alias = "west"
 region = "us-west-2"
}

module "guardduty_use1" {
 source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"
}

module "guardduty_usw2" {
 source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"
 providers = { aws = aws.west }
}
```
</details>

<details>
<summary><strong>14 · End-to-end composition — CMK + findings bucket + detector + export + lists</strong></summary>

```hcl
# Customer-managed CMK for findings-at-rest
module "findings_kms" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-kms?ref=v1.0.0"
  alias  = "casey/guardduty-findings"
  #... key policy grants guardduty.amazonaws.com kms:GenerateDataKey
}

# Secure export bucket (SSE-KMS, public access blocked) with the GuardDuty bucket policy
module "findings_bucket" {
  source      = "git::https://github.com/microsoftexpert/terraform-aws-s3-bucket?ref=v1.0.0"
  bucket      = "casey-aws-guardduty-findings"
  kms_key_arn = module.findings_kms.arn
  #... attach the guardduty.amazonaws.com bucket policy (s3:PutObject + s3:GetBucketLocation)
}

# This module — detector + protection plans + encrypted export + trusted/threat lists
module "guardduty" {
  source = "git::https://github.com/microsoftexpert/terraform-aws-guardduty?ref=v1.0.0"

  publishing_destination = {
    destination_arn = "${module.findings_bucket.arn}/guardduty"
    kms_key_arn     = module.findings_kms.arn
  }

  threatintel_sets = {
    known-bad-actors = { location = "s3://${module.findings_bucket.id}/threat-list.txt", format = "TXT" }
  }

  filters = {
    archive-sandbox-noise = {
      action           = "ARCHIVE"
      rank             = 1
      finding_criteria = { "severity" = { less_than = "4" } }
    }
  }

  tags = { Environment = "prod", DataClass = "internal" }

  # Bucket/key policies must exist first — depend on them at the root if needed:
  # depends_on = [module.findings_bucket, module.findings_kms]
}
```
</details>

---

## 📥 Inputs

| Name | Type | Default | Description |
|---|---|---|---|
| `enable` | `bool` | `true` | Whether monitoring is enabled (secure baseline). `false` suspends monitoring (retains findings). |
| `finding_publishing_frequency` | `string` | `"FIFTEEN_MINUTES"` | Update-publishing cadence for existing findings: `FIFTEEN_MINUTES` / `ONE_HOUR` / `SIX_HOURS`. |
| `datasources` | `object({...})` | `{}` (all on) | Protection-plan toggles (S3 / EKS audit logs / Malware). `null` omits the deprecated block. |
| `filters` | `map(object({...}))` | `{}` | Finding filters keyed by name; `action` (`ARCHIVE`/`NOOP`), `rank`, `finding_criteria`, per-item `tags`. |
| `members` | `map(object({...}))` | `{}` | Member-account invitations (primary account only); `account_id`, `email`, `invite`. Not taggable. |
| `publishing_destination` | `object({...})` | `null` | Optional S3 findings export; `destination_arn` + `kms_key_arn` (KMS required). One per detector. |
| `ip_sets` | `map(object({...}))` | `{}` | Trusted-IP allow lists keyed by name (**max 1 per Region**); `location`, `format`, `activate`. |
| `threatintel_sets` | `map(object({...}))` | `{}` | Threat-intel deny lists keyed by name (**max 6 per Region**); `location`, `format`, `activate`. |
| `tags` | `map(string)` | `{}` | Tags for taggable resources; merge with `default_tags` (resource tags win). |
| `timeouts` | `object({...})` | `{}` | Create/update timeouts — apply to **member** operations only. |

See `variables.tf` for full heredoc schemas and validation rules.

---

## 🧾 Outputs

| Name | Description |
|---|---|
| `id` | Detector id. |
| `detector_id` | Detector id (explicit alias of `id`). |
| `arn` | Detector ARN (`arn:<partition>:guardduty:<region>:<account>:detector/<id>`). |
| `account_id` | Account that owns the detector. |
| `tags_all` | All tags incl. provider `default_tags` on the detector. |
| `filter_arns` | Map of filter name → filter ARN. |
| `member_account_ids` | Map of member label → account id. |
| `member_relationship_statuses` | Map of member label → relationship status. |
| `publishing_destination_id` / `publishing_destination_arn` | Publishing destination id / ARN (`null` when unconfigured). |
| `ip_set_ids` / `ip_set_arns` | Maps of IP set name → id / ARN. |
| `threatintel_set_ids` / `threatintel_set_arns` | Maps of threat-intel set name → id / ARN. |

---

## 🧠 Architecture Notes

- **ID format.** The detector `id` is a 32-character lowercase-hex string (e.g. `12abc34d567e8f901234567890abcdef`). Filters are addressed by `<detector-id>:<filter-name>`; IP/threat sets by `<detector-id>:<set-id>`; members by `<detector-id>:<member-account-id>`.
- **ARN format.** The detector ARN is `arn:<partition>:guardduty:<region>:<account-id>:detector/<detector-id>` — this is the **cross-resource reference type** (e.g. Security Hub integration). Filters, IP sets, threat-intel sets, and the publishing destination each expose their own ARN, surfaced as the per-collection ARN maps.
- **Force-new fields.** A filter's `name` (the map key) is FORCE-NEW — renaming a `filters` key destroys and recreates that filter. An IP/threat set's `name` (map key) and `format` are FORCE-NEW. The publishing destination's `destination_type` and a member's `account_id` are FORCE-NEW. The detector's `enable`, `finding_publishing_frequency`, and `datasources` are **mutable** in place.
- **`tags` ↔ `tags_all` ↔ `default_tags`.** `var.tags` flows to every **taggable** GuardDuty resource — the detector, filters, publishing destination, IP sets, and threat-intel sets. **`aws_guardduty_member` accepts no tags.** `tags_all` (on the detector) is the provider-computed merge of resource tags over provider `default_tags`, with **resource tags winning** on key conflict. Child collections additionally merge per-item tags over `var.tags` (per-item wins). `default_tags` is the caller's provider-block concern — **never** set here.
- **Ordering & eventual consistency.** Every child references `aws_guardduty_detector.this.id`, so the dependency graph guarantees the detector exists before any child and destroys children first. The publishing destination is validated against the live bucket/KMS policies at create time — if those policies aren't yet in place, `CreatePublishingDestination` fails; use a root-level `depends_on` so the bucket/key policies settle first. IAM/policy propagation can cause a transient failure that succeeds on retry.
- **Destroy ordering.** Reverses creation: filters, members, publishing destination, and IP/threat sets are removed before the detector. **Destroying the detector deletes all findings history** (after the 90-day retention window) — treat detector destroy as irreversible from an audit standpoint; prefer `enable = false` to pause.
- **us-east-1 globals.** N/A — GuardDuty is a **regional** service with no global-resource coupling. There is **no `region` variable**; the detector lives in the inherited provider's Region. For multi-Region coverage, use one module instance per Region via provider aliases (example 13).

---

## 🧱 Design Principles

Secure-by-default posture and every opt-out, explicitly:

| Posture | Default | Opt-out |
|---|---|---|
| Detector | enabled (`enable = true`) | `enable = false` — suspends monitoring (discouraged; retains findings) |
| Protection plans | S3 Protection, EKS audit logs, Malware Protection (EBS scan) all **ON** | set the relevant nested `enable = false`, or `datasources = null` to omit the block |
| Finding publishing frequency | `FIFTEEN_MINUTES` (fastest) | `ONE_HOUR` / `SIX_HOURS` |
| Findings export | export to an **SSE-KMS** S3 bucket (KMS key mandatory when configured) | omit `publishing_destination` |
| Suppression filters | none — no findings hidden | add `filters` to archive vetted, known-benign findings |
| Trusted IP lists | none — GuardDuty inspects all sources | add `ip_sets` (security decision; max 1) |

> The module bakes in *detection posture* (detector on, every plan on, fastest publishing, encrypted export when used) and deliberately leaves *what to suppress* (`filters`, `ip_sets`) to the caller — suppression is a reviewed security decision owned by the security team, never a convenience default.

Other principles:
- **One composite, one keystone.** The detector owns only the resources meaningless without it (filters, members, publishing, IP/threat sets). The findings **bucket** and **CMK** are deliberately out of scope (referenced by ARN) — shared governance resources owned by `terraform-aws-s3-bucket` and `terraform-aws-kms` — keeping blast radius to the GuardDuty service plane.
- **`for_each`, never `count`,** for every collection — keyed by stable caller strings so reorders don't churn the plan.
- **Primary outputs `id` + `arn`**, plus per-collection id/ARN maps and `tags_all`.

---

## 🚀 Runbook

```powershell
# Validate without backend or credentials
terraform init -backend=false
terraform validate
terraform fmt -check
```

> `plan` / `apply` require valid AWS credentials (profile / SSO / OIDC) resolved through the standard provider chain, a configured Region, and the IAM actions listed above. When using a `publishing_destination`, the findings bucket and CMK policies must already grant `guardduty.amazonaws.com` before the destination can be created.

> ⚠️ Always pin the module source with `?ref=v1.0.0` — never a branch.

---

## 🧪 Testing

- `terraform init -backend=false && terraform validate` — schema + reference integrity.
- `terraform fmt -check` — canonical formatting.
- `terraform plan` against a sandbox account to confirm the detector and any filters/members/publishing/lists materialize in the correct order.
- Assert `module.guardduty.id`, `arn`, `tags_all`, and (if configured) `publishing_destination_arn` / `ip_set_arns` / `threatintel_set_arns` in your root-module test harness.
- After apply, confirm in the console / CLI (`aws guardduty get-detector --detector-id <id>`) that `Status` is `ENABLED` and the protection plans report as enabled.

---

## 💬 Example Output

```text
module.guardduty.aws_guardduty_detector.this: Creation complete after 3s [id=12abc34d567e8f901234567890abcdef]
module.guardduty.aws_guardduty_filter.this["archive-sandbox-noise"]: Creation complete after 1s
module.guardduty.aws_guardduty_threatintelset.this["known-bad-actors"]: Creation complete after 4s
module.guardduty.aws_guardduty_publishing_destination.this["this"]: Creation complete after 2s

Outputs:
id = "12abc34d567e8f901234567890abcdef"
arn = "arn:aws:guardduty:us-east-1:123456789012:detector/12abc34d567e8f901234567890abcdef"
account_id = "123456789012"
publishing_destination_arn = "arn:aws:guardduty:us-east-1:123456789012:detector/12abc.../publishingDestination/abcd1234"
filter_arns = {
 "archive-sandbox-noise" = "arn:aws:guardduty:us-east-1:123456789012:detector/12abc.../filter/archive-sandbox-noise"
}
```

---

## 🔍 Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `BadRequestException: The request is rejected because a detector already exists` | A detector already exists in this account+Region (hard limit of 1) | Import the existing detector, or manage GuardDuty from a single module instance per Region |
| `BadRequestException` on `CreatePublishingDestination` | Bucket policy missing the `guardduty.amazonaws.com` grants, or KMS key policy denies GuardDuty | Grant `s3:PutObject` + `s3:GetBucketLocation` to GuardDuty on the bucket and `kms:GenerateDataKey` on the CMK; add a root `depends_on` |
| `publishing_destination` plan churns / `kms_key_arn` rejected | KMS key is mandatory and must be a valid CMK ARN | Supply `kms_key_arn` from `terraform-aws-kms` — GuardDuty enforces SSE-KMS on exports |
| Second trusted IP set fails to create | Only **1 trusted IP set** per account per Region (hard quota) | Keep `ip_sets` to a single entry; consolidate addresses into one list (≤ 2,000 entries) |
| `AccessDeniedException` creating the detector | Terraform identity lacks `guardduty:CreateDetector` or `iam:CreateServiceLinkedRole` | Grant the detector actions and SLR creation for `guardduty.amazonaws.com` |
| Member invitations stay `Invited`, never `Enabled` | Member account hasn't accepted, or this isn't the delegated-admin account | Accept in the member account, or use Organizations auto-enable; manage `members` only from the primary account |
| Filter renames recreate the filter every plan | Filter `name` (the map key) is FORCE-NEW | Keep map keys stable; change `action`/`rank`/`description` in place instead of renaming |
| Findings disappear after a destroy | Destroying the detector deletes findings history (90-day retention) | Use `enable = false` to pause instead of destroying; export findings first via `publishing_destination` |
| Tag drift on every plan | A tag also set by provider `default_tags` with a different value | Let resource tags win, or remove the overlap from `default_tags` |
| `ip_sets`/`threatintel_sets` won't create — list unreadable | The S3 object at `location` doesn't exist or GuardDuty can't read it | Upload the list first; ensure the object URI/format is correct (`TXT`/`STIX`/…) and ≤ 35 MB |

---

## 🔗 Related Docs

- [Amazon GuardDuty quotas](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_limits.html)
- [Exporting GuardDuty findings to an S3 bucket](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_exportfindings.html)
- [Customizing threat detection with trusted IP and threat lists](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_upload-lists.html)
- [Managing multiple accounts in GuardDuty (delegated administrator)](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_accounts.html)
- [Filtering and suppressing GuardDuty findings](https://docs.aws.amazon.com/guardduty/latest/ug/guardduty_filter-findings.html)
- Terraform: [`aws_guardduty_detector`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_detector) · [`aws_guardduty_filter`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_filter) · [`aws_guardduty_member`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_member) · [`aws_guardduty_publishing_destination`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_publishing_destination) · [`aws_guardduty_ipset`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_ipset) · [`aws_guardduty_threatintelset`](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/guardduty_threatintelset)
- Sibling modules: `terraform-aws-s3-bucket`, `terraform-aws-kms`, `terraform-aws-security-hub`, `terraform-aws-config`, `terraform-aws-eventbridge`
- Module internals: `SCOPE.md`

---

> 🧡 *"Infrastructure as Code should be standardized, consistent, and secure."*
