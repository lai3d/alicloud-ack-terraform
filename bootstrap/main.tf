# One-time bootstrap: OSS bucket for Terraform state + Tablestore table for
# state locking (the OSS backend locks through Tablestore, not a lock file).
# This module keeps its own (small) state locally.

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
  numeric = true
}

# ---------------------------------------------------------------- OSS bucket
resource "alicloud_oss_bucket" "state" {
  bucket          = "${var.name_prefix}-${random_string.suffix.result}"
  redundancy_type = "ZRS"

  lifecycle {
    prevent_destroy = true
  }
}

resource "alicloud_oss_bucket_acl" "state" {
  bucket = alicloud_oss_bucket.state.bucket
  acl    = "private"
}

resource "alicloud_oss_bucket_public_access_block" "state" {
  bucket              = alicloud_oss_bucket.state.bucket
  block_public_access = true
}

resource "alicloud_oss_bucket_versioning" "state" {
  bucket = alicloud_oss_bucket.state.bucket
  status = "Enabled"
}

resource "alicloud_oss_bucket_server_side_encryption" "state" {
  bucket        = alicloud_oss_bucket.state.bucket
  sse_algorithm = "AES256"
}

# ---------------------------------------------------------------- Tablestore lock table
resource "alicloud_ots_instance" "lock" {
  name          = "${var.name_prefix}-${random_string.suffix.result}" # 3-16 chars
  description   = "Terraform state locks"
  instance_type = "Capacity"
}

resource "alicloud_ots_table" "lock" {
  instance_name = alicloud_ots_instance.lock.name
  table_name    = "terraform_lock"
  max_version   = 1
  time_to_live  = -1

  primary_key {
    name = "LockID"
    type = "String"
  }
}
