terraform {
  required_version = ">= 1.6.0"

  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 2.0"
    }
  }

  # Remote state in the OSS bucket created by ../bootstrap, locked through a
  # Tablestore table. bucket / region / tablestore_* come from backend.hcl:
  #   terraform init -backend-config=backend.hcl
  backend "oss" {
    prefix  = "ack"
    key     = "terraform.tfstate"
    encrypt = true
  }
}

# Credentials: ALICLOUD_ACCESS_KEY / ALICLOUD_SECRET_KEY, or an `aliyun configure` profile.
provider "alicloud" {
  region = var.region
}
