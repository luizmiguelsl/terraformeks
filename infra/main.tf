provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = "terraformeks"
      Environment = "portfolio"
      ManagedBy   = "terraform"
    }
  }
}

module "network" {
  source = "./modules/network"

  name               = var.name
  availability_zones = var.availability_zones
  single_nat_gateway = var.single_nat_gateway
}

module "cluster" {
  source = "./modules/cluster"

  name               = var.name
  kubernetes_version = var.kubernetes_version
  vpc_id             = module.network.vpc_id
  private_subnet_ids = module.network.private_subnets
  admin_role_arn     = var.admin_role_arn
  public_api_cidrs   = var.public_api_cidrs
  spot_enabled       = var.spot_enabled
}

module "artifact_store" {
  source = "./modules/artifact_store"

  name         = var.name
  region       = var.region
  cluster_name = module.cluster.name
}
