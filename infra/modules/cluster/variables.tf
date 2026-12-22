variable "name" {
  type = string
}

variable "kubernetes_version" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "private_subnet_ids" {
  type = list(string)
}

variable "admin_role_arn" {
  type = string
}

variable "public_api_cidrs" {
  type = list(string)
}

variable "spot_enabled" {
  type = bool
}
