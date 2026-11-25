terraform {
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  #   terraform init -backend-config="bucket=lakeview-tfstate-<dev account id>"
  backend "s3" {
    key          = "linux-ops/dev.tfstate"
    region       = "us-east-2"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      Project     = "lakeview-reporting"
      Environment = "dev"
      Owner       = "infrastructure-team"
      ManagedBy   = "terraform"
    }
  }
}
