terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

data "aws_partition" "current" {}

locals {
  node_defaults = {
    ami_type       = "AL2023_x86_64_STANDARD"
    instance_types = ["m6i.large", "m6a.large", "m7i.large"]
    metadata_options = {
      http_endpoint               = "enabled"
      http_tokens                 = "required"
      http_put_response_hop_limit = 1
    }
    block_device_mappings = {
      root = {
        device_name = "/dev/xvda"
        ebs = {
          encrypted             = true
          delete_on_termination = true
          volume_type           = "gp3"
          volume_size           = 30
        }
      }
    }
    update_config = {
      max_unavailable_percentage = 33
    }
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "21.31.0"

  name               = var.name
  kubernetes_version = var.kubernetes_version

  vpc_id     = var.vpc_id
  subnet_ids = var.private_subnet_ids

  endpoint_private_access      = true
  endpoint_public_access       = length(var.public_api_cidrs) > 0
  endpoint_public_access_cidrs = length(var.public_api_cidrs) > 0 ? var.public_api_cidrs : null

  authentication_mode                      = "API"
  enable_cluster_creator_admin_permissions = false
  access_entries = {
    admin = {
      principal_arn = var.admin_role_arn
      policy_associations = {
        cluster_admin = {
          policy_arn = "arn:${data.aws_partition.current.partition}:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
          access_scope = {
            type = "cluster"
          }
        }
      }
    }
  }

  upgrade_policy = {
    support_type = "STANDARD"
  }

  enabled_log_types                      = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  cloudwatch_log_group_retention_in_days = 14
  enable_irsa                            = false

  addons = {
    vpc-cni = {
      before_compute = true
    }
    eks-pod-identity-agent = {
      before_compute = true
    }
    coredns    = {}
    kube-proxy = {}
  }

  eks_managed_node_groups = merge({
    general = merge(local.node_defaults, {
      min_size      = 2
      desired_size  = 2
      max_size      = 5
      capacity_type = "ON_DEMAND"
      labels        = { workload = "general" }
    })
    }, var.spot_enabled ? {
    burst = merge(local.node_defaults, {
      min_size      = 0
      desired_size  = 0
      max_size      = 5
      capacity_type = "SPOT"
      labels        = { workload = "interruptible" }
      taints = {
        interruptible = {
          key    = "capacity"
          value  = "spot"
          effect = "NO_SCHEDULE"
        }
      }
    })
  } : {})
}
