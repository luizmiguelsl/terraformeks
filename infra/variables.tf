variable "region" {
  description = "AWS region for this standalone sandbox."
  type        = string
  default     = "us-east-2"
}

variable "name" {
  description = "Short environment name used in globally unique resource names."
  type        = string
  default     = "platform-portfolio"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{2,29}[a-z0-9]$", var.name))
    error_message = "Use 4–31 lowercase letters, digits or hyphens, beginning with a letter."
  }
}

variable "availability_zones" {
  description = "Exactly three Availability Zones in the selected region."
  type        = list(string)
  default     = ["us-east-2a", "us-east-2b", "us-east-2c"]

  validation {
    condition     = length(var.availability_zones) == 3 && length(toset(var.availability_zones)) == 3
    error_message = "Choose three distinct Availability Zones."
  }
}

variable "kubernetes_version" {
  description = "EKS Kubernetes minor version; check current AWS support before deployment."
  type        = string
  default     = "1.36"

  validation {
    condition     = can(regex("^1\\.[0-9]{2}$", var.kubernetes_version))
    error_message = "Provide an EKS Kubernetes minor version, e.g. 1.36."
  }
}

variable "admin_role_arn" {
  description = "Existing IAM role authorized for cluster administration. An IAM user is not accepted."
  type        = string

  validation {
    condition     = can(regex("^arn:aws(-[a-z-]+)?:iam::[0-9]{12}:role/.+$", var.admin_role_arn))
    error_message = "Provide the ARN of an existing IAM role, not an STS assumed-role session."
  }
}

variable "public_api_cidrs" {
  description = "Optional IPv4 allowlist for remote kubectl access. Empty means private-only API."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for cidr in var.public_api_cidrs : try(can(cidrnetmask(cidr)) && tonumber(split("/", cidr)[1]) >= 24, false)
    ])
    error_message = "Public API access must use narrow IPv4 CIDRs (/24 or smaller ranges), never open access."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway for a low-cost sandbox. Set false for per-AZ NAT in production."
  type        = bool
  default     = false
}

variable "spot_enabled" {
  description = "Provision a scale-to-zero capable supplementary Spot node group."
  type        = bool
  default     = false
}

variable "confirm_paid_sandbox" {
  description = "Set to true only after explicitly accepting AWS charges for a fresh sandbox."
  type        = bool
  default     = false

  validation {
    condition     = var.confirm_paid_sandbox
    error_message = "Cloud provisioning can incur charges. Set confirm_paid_sandbox=true explicitly after reviewing costs."
  }
}
