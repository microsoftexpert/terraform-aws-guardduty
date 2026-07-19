terraform {
 required_version = ">= 1.12.0"

 required_providers {
 aws = {
 source = "hashicorp/aws"
 version = ">= 6.0, < 7.0"
 }
 }
}

# No provider "aws" {} block is declared inside this module.
#
# GuardDuty is a regional service: the detector and all of its child resources
# (filters, members, publishing destination, IP/threat-intel sets) are created
# in the Region of the inherited provider. The caller configures region,
# credentials, default_tags, and assume_role at the root module / pipeline level
# and this module inherits that provider.
#
# GuardDuty allows exactly ONE detector per account per Region. To manage
# GuardDuty in multiple Regions, instantiate this module once per Region using
# provider aliases passed via `providers = { aws = aws.<region_alias> }`.
