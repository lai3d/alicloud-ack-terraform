output "bucket_name" {
  value = alicloud_oss_bucket.state.bucket
}

output "backend_hcl" {
  description = "Contents for ../terraform/backend.hcl"
  value       = <<-EOT
    bucket              = "${alicloud_oss_bucket.state.bucket}"
    region              = "${var.region}"
    tablestore_endpoint = "https://${alicloud_ots_instance.lock.name}.${var.region}.ots.aliyuncs.com"
    tablestore_table    = "${alicloud_ots_table.lock.table_name}"
  EOT
}
