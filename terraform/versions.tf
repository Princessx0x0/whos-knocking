terraform {
  required_version = ">= 1.6"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = "eu-north-1" # fixed by your AWS project

  # Every resource gets these tags, so you can always find (and bill-check) what Terraform made.
  default_tags {
    tags = {
      Project   = "whos-knocking"
      ManagedBy = "terraform"
    }
  }
}
