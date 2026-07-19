###############################################################################
# tf_mod_aws_guardduty — main
#
# Keystone: aws_guardduty_detector.this (one detector per account per Region).
# Child resources reference the detector by id, which establishes the implicit
# create/destroy ordering. All taggable resources receive var.tags; child
# collections additionally merge per-item tags (per-item wins).
###############################################################################

# --- Detector (keystone) ---------------------------------------------------

resource "aws_guardduty_detector" "this" {
 enable = var.enable
 finding_publishing_frequency = var.finding_publishing_frequency

 # Protection plans / data sources. Rendered only when var.datasources is set
 # (set it to null to omit the deprecated block entirely). With the default
 # ({}) every plan is enabled (each nested `enable` defaults to true).
 dynamic "datasources" {
 for_each = var.datasources != null ? [var.datasources]: []
 content {
 dynamic "s3_logs" {
 for_each = try(datasources.value.s3_logs, null) != null ? [datasources.value.s3_logs]: []
 content {
 enable = try(s3_logs.value.enable, true)
 }
 }

 dynamic "kubernetes" {
 for_each = try(datasources.value.kubernetes, null) != null ? [datasources.value.kubernetes]: []
 content {
 audit_logs {
 enable = try(kubernetes.value.audit_logs.enable, true)
 }
 }
 }

 dynamic "malware_protection" {
 for_each = try(datasources.value.malware_protection, null) != null ? [datasources.value.malware_protection]: []
 content {
 scan_ec2_instance_with_findings {
 ebs_volumes {
 enable = try(malware_protection.value.scan_ec2_instance_with_findings.ebs_volumes.enable, true)
 }
 }
 }
 }
 }
 }

 tags = var.tags
}

# --- Filters (suppression / archival rules) --------------------------------

resource "aws_guardduty_filter" "this" {
 for_each = var.filters

 detector_id = aws_guardduty_detector.this.id
 name = each.key
 action = each.value.action
 rank = each.value.rank
 description = try(each.value.description, null)

 finding_criteria {
 dynamic "criterion" {
 for_each = each.value.finding_criteria
 content {
 field = criterion.key
 equals = try(criterion.value.equals, null)
 not_equals = try(criterion.value.not_equals, null)
 greater_than = try(criterion.value.greater_than, null)
 greater_than_or_equal = try(criterion.value.greater_than_or_equal, null)
 less_than = try(criterion.value.less_than, null)
 less_than_or_equal = try(criterion.value.less_than_or_equal, null)
 }
 }
 }

 tags = merge(var.tags, try(each.value.tags, {}))
}

# --- Member accounts (multi-account / org membership) ----------------------

resource "aws_guardduty_member" "this" {
 for_each = var.members

 detector_id = aws_guardduty_detector.this.id
 account_id = each.value.account_id
 email = each.value.email
 invite = try(each.value.invite, true)
 invitation_message = try(each.value.invitation_message, null)
 disable_email_notification = try(each.value.disable_email_notification, false)

 dynamic "timeouts" {
 for_each = (try(var.timeouts.create, null) != null || try(var.timeouts.update, null) != null) ? [var.timeouts]: []
 content {
 create = try(timeouts.value.create, null)
 update = try(timeouts.value.update, null)
 }
 }
}

# --- Findings publishing destination (export to S3) ------------------------

resource "aws_guardduty_publishing_destination" "this" {
 for_each = var.publishing_destination != null ? { this = var.publishing_destination }: {}

 detector_id = aws_guardduty_detector.this.id
 destination_arn = each.value.destination_arn
 kms_key_arn = each.value.kms_key_arn
 destination_type = try(each.value.destination_type, "S3")

 tags = merge(var.tags, try(each.value.tags, {}))
}

# --- Trusted IP sets (allow lists) -----------------------------------------

resource "aws_guardduty_ipset" "this" {
 for_each = var.ip_sets

 detector_id = aws_guardduty_detector.this.id
 name = each.key
 location = each.value.location
 format = try(each.value.format, "TXT")
 activate = try(each.value.activate, true)

 tags = merge(var.tags, try(each.value.tags, {}))
}

# --- Threat-intel sets (deny lists) ----------------------------------------

resource "aws_guardduty_threatintelset" "this" {
 for_each = var.threatintel_sets

 detector_id = aws_guardduty_detector.this.id
 name = each.key
 location = each.value.location
 format = try(each.value.format, "TXT")
 activate = try(each.value.activate, true)

 tags = merge(var.tags, try(each.value.tags, {}))
}
