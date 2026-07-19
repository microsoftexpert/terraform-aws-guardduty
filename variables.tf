###############################################################################
# tf_mod_aws_guardduty — variables
#
# Composite module for Amazon GuardDuty. The keystone is a single regional
# detector (aws_guardduty_detector.this); child collections (filters, members,
# IP sets, threat-intel sets) are for_each maps and the publishing destination
# is an optional single object. Secure-by-default: the detector is enabled, all
# supported protection plans are turned on, and the fastest finding-publishing
# frequency is selected.
###############################################################################

# --- Detector (keystone) configuration -------------------------------------

variable "enable" {
 description = <<EOT
Whether GuardDuty monitoring and feedback reporting is enabled for this Region.

Defaults to true (secure baseline — continuous threat detection on).
Setting this to false "suspends" GuardDuty (stops monitoring) while retaining
existing findings; it is NOT the same as destroying the detector, which deletes
all findings. Disabling is discouraged for PII/privacy-regulation workloads.
EOT
 type = bool
 default = true
}

variable "finding_publishing_frequency" {
 description = <<EOT
Frequency at which updated findings are exported to CloudWatch Events / the
publishing destination for SUBSEQUENT occurrences of an existing finding. New
findings are always published immediately.

Defaults to FIFTEEN_MINUTES (fastest — fastest detection-to-response loop,
preferred for a regulated FI). Valid values: FIFTEEN_MINUTES, ONE_HOUR,
SIX_HOURS. Note: for member accounts this value is dictated by the primary
account and cannot be modified here.
EOT
 type = string
 default = "FIFTEEN_MINUTES"

 validation {
 condition = contains(["FIFTEEN_MINUTES", "ONE_HOUR", "SIX_HOURS"], var.finding_publishing_frequency)
 error_message = "finding_publishing_frequency must be one of: FIFTEEN_MINUTES, ONE_HOUR, SIX_HOURS."
 }
}

variable "datasources" {
 description = <<EOT
Protection-plan / data-source configuration for the detector, rendered as the
detector's `datasources` block.

 {
 s3_logs = { enable = optional(bool, true) } # S3 Protection
 kubernetes = { audit_logs = { enable = optional(bool, true) } } # EKS audit-log monitoring
 malware_protection = { scan_ec2_instance_with_findings = { ebs_volumes = { enable = optional(bool, true) } } } # Malware Protection (EBS scan)
 }

Secure by default: with the default ({}), every supported protection plan is
ENABLED (each nested `enable` defaults to true). To opt a single plan out, set
its `enable = false`, e.g. `datasources = { kubernetes = { audit_logs = { enable = false } } }`.
To omit the (deprecated) `datasources` block entirely — for example when you
manage features out-of-band via aws_guardduty_detector_feature — set
`datasources = null`.

NOTE: the provider's `datasources` block is deprecated in favor of
aws_guardduty_detector_feature resources, but remains the supported in-detector
mechanism and is the scope of this module. Runtime Monitoring / EKS Runtime /
RDS Login / Lambda Network protection are not expressible via `datasources` and
must be managed separately if required.
EOT
 type = object({
 s3_logs = optional(object({
 enable = optional(bool, true)
 }), {})
 kubernetes = optional(object({
 audit_logs = optional(object({
 enable = optional(bool, true)
 }), {})
 }), {})
 malware_protection = optional(object({
 scan_ec2_instance_with_findings = optional(object({
 ebs_volumes = optional(object({
 enable = optional(bool, true)
 }), {})
 }), {})
 }), {})
 })
 default = {}
}

# --- Filters (suppression / archival rules) --------------------------------

variable "filters" {
 description = <<EOT
Map of GuardDuty finding filters keyed by a stable filter name (the map key is
used as the filter `name`). Each filter is one aws_guardduty_filter.

 filters = {
 "archive-known-benign" = {
 action = "ARCHIVE" # ARCHIVE (auto-archive matches) | NOOP (no action)
 rank = 1 # application order (1 = first)
 description = optional(string)
 finding_criteria = {
 # keyed by the GuardDuty finding field name; each value is the
 # comparison(s) to apply to that field.
 "severity" = { greater_than_or_equal = "7" }
 "region" = { equals = ["us-east-1"] }
 }
 tags = optional(map(string), {})
 }
 }

Secure by default: no filters are created (no findings hidden). Add ARCHIVE
filters only to suppress vetted, known-benign findings — never to mask genuine
risk. tags merge module-level var.tags with per-filter tags (per-filter wins).
EOT
 type = map(object({
 action = string
 rank = number
 description = optional(string)
 finding_criteria = map(object({
 equals = optional(list(string))
 not_equals = optional(list(string))
 greater_than = optional(string)
 greater_than_or_equal = optional(string)
 less_than = optional(string)
 less_than_or_equal = optional(string)
 }))
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for f in values(var.filters): contains(["ARCHIVE", "NOOP"], f.action)])
 error_message = "Each filter action must be one of: ARCHIVE, NOOP."
 }

 validation {
 condition = alltrue([for f in values(var.filters): length(f.finding_criteria) > 0])
 error_message = "Each filter must define at least one finding_criteria entry."
 }
}

# --- Member accounts (multi-account / org membership) ----------------------

variable "members" {
 description = <<EOT
Map of GuardDuty member accounts keyed by a stable label. Only valid in the
GuardDuty primary (delegated administrator) account; each entry is one
aws_guardduty_member associating a member account with THIS detector.

 members = {
 "audit" = {
 account_id = "123456789012"
 email = "security@example.com"
 invite = optional(bool, true) # send/refresh an invitation
 invitation_message = optional(string)
 disable_email_notification = optional(bool, false)
 }
 }

Defaults to {} (standalone detector — no members). `invite` defaults to true so
added accounts are actually invited. Members are NOT a taggable resource.
EOT
 type = map(object({
 account_id = string
 email = string
 invite = optional(bool, true)
 invitation_message = optional(string)
 disable_email_notification = optional(bool, false)
 }))
 default = {}

 validation {
 condition = alltrue([for m in values(var.members): can(regex("^[0-9]{12}$", m.account_id))])
 error_message = "Each member account_id must be a 12-digit AWS account ID."
 }
}

# --- Findings publishing destination (export to S3) ------------------------

variable "publishing_destination" {
 description = <<EOT
Optional findings export to an S3 bucket (aws_guardduty_publishing_destination).
Exactly one publishing destination is supported per detector.

 publishing_destination = {
 destination_arn = string # S3 bucket ARN (+ optional prefix) — from tf_mod_aws_s3_bucket
 kms_key_arn = string # KMS key ARN — from tf_mod_aws_kms (REQUIRED; GuardDuty enforces SSE-KMS)
 destination_type = optional(string, "S3") # only "S3" is currently supported
 tags = optional(map(string), {})
 }

Defaults to null (no export). When set, the target bucket policy must allow
guardduty.amazonaws.com to s3:PutObject/s3:GetBucketLocation and the KMS key
policy must allow guardduty.amazonaws.com to kms:GenerateDataKey, or creation
fails. Wire those grants in the bucket/key modules and use `depends_on` at the
root so the policies exist first.
EOT
 type = object({
 destination_arn = string
 kms_key_arn = string
 destination_type = optional(string, "S3")
 tags = optional(map(string), {})
 })
 default = null

 validation {
 condition = var.publishing_destination == null ? true: contains(["S3"], var.publishing_destination.destination_type)
 error_message = "publishing_destination.destination_type must be \"S3\" (the only currently supported value)."
 }
}

# --- Trusted IP sets (allow lists) -----------------------------------------

variable "ip_sets" {
 description = <<EOT
Map of trusted-IP allow lists keyed by a stable name (the map key is used as the
IP set `name`). Each entry is one aws_guardduty_ipset; IPs on a trusted list are
NOT flagged by GuardDuty. Only the primary account may manage IP sets.

 ip_sets = {
 "corp-egress" = {
 location = "https://s3.amazonaws.com/my-bucket/trusted-ips.txt" # S3 object URI — from tf_mod_aws_s3_bucket
 format = optional(string, "TXT") # TXT | STIX | OTX_CSV | ALIEN_VAULT | PROOF_POINT | FIRE_EYE
 activate = optional(bool, true) # start using the list immediately
 tags = optional(map(string), {})
 }
 }

Defaults to {} (no trusted lists — GuardDuty inspects all sources). Use trusted
lists sparingly: suppressing detection for an IP range is a security decision.
tags merge module-level var.tags with per-set tags (per-set wins).
EOT
 type = map(object({
 location = string
 format = optional(string, "TXT")
 activate = optional(bool, true)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for s in values(var.ip_sets): contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], s.format)])
 error_message = "Each ip_sets format must be one of: TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT, FIRE_EYE."
 }
}

# --- Threat-intel sets (deny lists) ----------------------------------------

variable "threatintel_sets" {
 description = <<EOT
Map of threat-intel deny lists keyed by a stable name (the map key is used as the
set `name`). Each entry is one aws_guardduty_threatintelset; IPs/domains on a
threat-intel list generate findings. Only the primary account may manage them.

 threatintel_sets = {
 "known-bad-actors" = {
 location = "https://s3.amazonaws.com/my-bucket/threat-list.txt" # S3 object URI — from tf_mod_aws_s3_bucket
 format = optional(string, "TXT") # TXT | STIX | OTX_CSV | ALIEN_VAULT | PROOF_POINT | FIRE_EYE
 activate = optional(bool, true) # start using the list immediately
 tags = optional(map(string), {})
 }
 }

Defaults to {} (no custom threat-intel lists — GuardDuty still uses AWS-managed
threat intelligence). tags merge module-level var.tags with per-set tags
(per-set wins).
EOT
 type = map(object({
 location = string
 format = optional(string, "TXT")
 activate = optional(bool, true)
 tags = optional(map(string), {})
 }))
 default = {}

 validation {
 condition = alltrue([for s in values(var.threatintel_sets): contains(["TXT", "STIX", "OTX_CSV", "ALIEN_VAULT", "PROOF_POINT", "FIRE_EYE"], s.format)])
 error_message = "Each threatintel_sets format must be one of: TXT, STIX, OTX_CSV, ALIEN_VAULT, PROOF_POINT, FIRE_EYE."
 }
}

# --- Universal tail: tags, then timeouts -----------------------------------

variable "tags" {
 description = <<EOT
A map of tags to assign to all taggable resources created by this module
(the detector, filters, publishing destination, IP sets, and threat-intel sets).
These merge with provider-level default_tags; resource tags win on key conflict.
Child collections additionally merge per-item tags over these (per-item wins).
The computed tags_all output reflects the merged set on the detector.
EOT
 type = map(string)
 default = {}
}

variable "timeouts" {
 description = <<EOT
Optional Terraform operation timeouts. These apply to GuardDuty MEMBER account
operations (the only sub-resource in this module that exposes timeouts); the
detector and other sub-resources have no configurable timeouts.
EOT
 type = object({
 create = optional(string)
 update = optional(string)
 })
 default = {}
}
