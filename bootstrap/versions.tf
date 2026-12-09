terraform {
  required_version = ">= 1.6.0"

  required_providers {
    alicloud = {
      source  = "aliyun/alicloud"
      version = "~> 2.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

# Credentials: ALICLOUD_ACCESS_KEY / ALICLOUD_SECRET_KEY, or an `aliyun configure` profile.
provider "alicloud" {
  region = var.region
}
