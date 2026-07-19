###############################################################################
# tf_mod_aws_guardduty — outputs
#
# Primary outputs are id + arn (the cross-resource reference types) plus
# tags_all. Resource-specific maps (filters, members, IP/threat sets) are keyed
# by the same stable keys used on input for easy cross-referencing.
###############################################################################

# --- Detector (keystone) ---------------------------------------------------

output "id" {
 description = "The ID of the GuardDuty detector."
 value = aws_guardduty_detector.this.id
}

output "detector_id" {
 description = "The GuardDuty detector ID (explicit alias of `id`) — consumed by filters, members, publishing destination, and Security Hub integration."
 value = aws_guardduty_detector.this.id
}

output "arn" {
 description = "ARN of the GuardDuty detector (cross-resource reference type). Format: arn:<partition>:guardduty:<region>:<account-id>:detector/<detector-id>."
 value = aws_guardduty_detector.this.arn
}

output "account_id" {
 description = "AWS account ID that owns the GuardDuty detector."
 value = aws_guardduty_detector.this.account_id
}

output "tags_all" {
 description = "All tags on the detector, including those inherited from provider default_tags."
 value = aws_guardduty_detector.this.tags_all
}

# --- Filters ---------------------------------------------------------------

output "filter_arns" {
 description = "Map of filter name => filter ARN for every managed aws_guardduty_filter."
 value = { for k, v in aws_guardduty_filter.this: k => v.arn }
}

# --- Members ---------------------------------------------------------------

output "member_account_ids" {
 description = "Map of member label => member AWS account ID for every managed aws_guardduty_member."
 value = { for k, v in aws_guardduty_member.this: k => v.account_id }
}

output "member_relationship_statuses" {
 description = "Map of member label => relationship status (e.g. Invited, Enabled, Disabled) for every managed member."
 value = { for k, v in aws_guardduty_member.this: k => v.relationship_status }
}

# --- Publishing destination ------------------------------------------------

output "publishing_destination_id" {
 description = "Destination ID of the findings publishing destination, or null when none is configured."
 value = try(aws_guardduty_publishing_destination.this["this"].destination_id, null)
}

output "publishing_destination_arn" {
 description = "ARN of the findings publishing destination, or null when none is configured."
 value = try(aws_guardduty_publishing_destination.this["this"].arn, null)
}

# --- Trusted IP sets -------------------------------------------------------

output "ip_set_ids" {
 description = "Map of IP set name => IP set ID for every managed aws_guardduty_ipset."
 value = { for k, v in aws_guardduty_ipset.this: k => v.ip_set_id }
}

output "ip_set_arns" {
 description = "Map of IP set name => IP set ARN for every managed aws_guardduty_ipset."
 value = { for k, v in aws_guardduty_ipset.this: k => v.arn }
}

# --- Threat-intel sets -----------------------------------------------------

output "threatintel_set_ids" {
 description = "Map of threat-intel set name => set ID for every managed aws_guardduty_threatintelset."
 value = { for k, v in aws_guardduty_threatintelset.this: k => v.threat_intel_set_id }
}

output "threatintel_set_arns" {
 description = "Map of threat-intel set name => set ARN for every managed aws_guardduty_threatintelset."
 value = { for k, v in aws_guardduty_threatintelset.this: k => v.arn }
}
