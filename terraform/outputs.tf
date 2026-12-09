output "cluster_id" {
  value = alicloud_cs_managed_kubernetes.this.id
}

output "cluster_name" {
  value = alicloud_cs_managed_kubernetes.this.name
}

output "kubernetes_version" {
  value = alicloud_cs_managed_kubernetes.this.version
}

output "zones" {
  value = local.zones
}

output "nat_egress_ip" {
  description = "Public IP that nodes and pods use for outbound traffic."
  value       = alicloud_eip_address.nat.ip_address
}

output "rrsa_oidc_issuer_url" {
  value = try(alicloud_cs_managed_kubernetes.this.rrsa_metadata[0].rrsa_oidc_issuer_url, null)
}

output "get_credentials_command" {
  description = "Writes a kubeconfig for this cluster (needs the aliyun CLI and jq)."
  value       = "aliyun cs GET /k8s/${alicloud_cs_managed_kubernetes.this.id}/user_config | jq -r .config > ~/.kube/${var.cluster_name}.yaml && export KUBECONFIG=~/.kube/${var.cluster_name}.yaml"
}
