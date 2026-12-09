resource "alicloud_cs_managed_kubernetes" "this" {
  name         = var.cluster_name
  cluster_spec = var.cluster_spec
  version      = var.kubernetes_version

  vswitch_ids     = alicloud_vswitch.nodes[*].id
  pod_vswitch_ids = alicloud_vswitch.pods[*].id # Terway: pods get VPC IPs from these vSwitches
  service_cidr    = var.service_cidr
  proxy_mode      = "ipvs"

  new_nat_gateway              = false # egress NAT is managed in network.tf
  slb_internet_enabled         = var.api_server_public
  is_enterprise_security_group = true

  # RAM Roles for Service Accounts: pods assume RAM roles via OIDC
  # (Alibaba Cloud's counterpart of AKS Workload Identity / EKS Pod Identity).
  enable_rrsa = true

  deletion_protection = false

  addons {
    name = "terway-eniip"
    config = jsonencode({
      IPVlan        = "false"
      NetworkPolicy = tostring(var.network_policy_enabled)
      ENITrunking   = "false"
    })
  }

  addons {
    name = "csi-plugin"
  }

  addons {
    name = "csi-provisioner"
  }

  # ACK installs an NGINX ingress controller by default; leave ingress to the user.
  addons {
    name     = "nginx-ingress-controller"
    disabled = true
  }

  dynamic "addons" {
    for_each = var.monitoring_enabled ? [1] : []
    content {
      name   = "logtail-ds"
      config = jsonencode({ IngressDashboardEnabled = "false" })
    }
  }

  tags = var.tags

  depends_on = [alicloud_snat_entry.this]
}

resource "alicloud_cs_kubernetes_node_pool" "default" {
  cluster_id     = alicloud_cs_managed_kubernetes.this.id
  node_pool_name = "default"
  vswitch_ids    = alicloud_vswitch.nodes[*].id

  instance_types       = var.instance_types
  instance_charge_type = "PostPaid"
  image_type           = "AliyunLinux3"
  system_disk_category = "cloud_essd"
  system_disk_size     = var.node_disk_size
  key_name             = var.node_key_name

  # Fixed size, or a min/max range handed to ACK's node autoscaler.
  desired_size = var.autoscaling_enabled ? null : var.node_desired_size

  dynamic "scaling_config" {
    for_each = var.autoscaling_enabled ? [1] : []
    content {
      enable   = true
      min_size = var.node_min_size
      max_size = var.node_max_size
    }
  }

  management {
    enable          = true
    auto_repair     = true
    max_unavailable = 1
  }

  tags = var.tags
}
