# Zones that support both Enhanced NAT and the preferred node instance type.
data "alicloud_enhanced_nat_available_zones" "this" {}

data "alicloud_zones" "nodes" {
  available_instance_type     = var.instance_types[0]
  available_resource_creation = "VSwitch"
}

locals {
  zones = slice(
    sort(setintersection(
      data.alicloud_enhanced_nat_available_zones.this.ids,
      data.alicloud_zones.nodes.ids,
    )),
    0, var.az_count
  )

  # Terway gives pods IPs from dedicated pod vSwitches (like the AWS VPC CNI),
  # so pod vSwitches are larger than node vSwitches.
  node_cidrs = [for i, _ in local.zones : cidrsubnet(var.vpc_cidr, 4, i)]     # /20: 10.30.0.0, .16, .32
  pod_cidrs  = [for i, _ in local.zones : cidrsubnet(var.vpc_cidr, 3, i + 2)] # /19: 10.30.64.0, .96, .128
}

resource "alicloud_vpc" "this" {
  vpc_name   = "${var.cluster_name}-vpc"
  cidr_block = var.vpc_cidr
  tags       = var.tags
}

resource "alicloud_vswitch" "nodes" {
  count = length(local.zones)

  vswitch_name = "${var.cluster_name}-nodes-${local.zones[count.index]}"
  vpc_id       = alicloud_vpc.this.id
  zone_id      = local.zones[count.index]
  cidr_block   = local.node_cidrs[count.index]
  tags         = var.tags
}

resource "alicloud_vswitch" "pods" {
  count = length(local.zones)

  vswitch_name = "${var.cluster_name}-pods-${local.zones[count.index]}"
  vpc_id       = alicloud_vpc.this.id
  zone_id      = local.zones[count.index]
  cidr_block   = local.pod_cidrs[count.index]
  tags         = var.tags
}

# ---------------------------------------------------------------- Internet egress
# Nodes and pods have no public IPs; outbound traffic goes through one Enhanced
# NAT gateway (SNAT). Managed here instead of letting ACK create it
# (new_nat_gateway = false on the cluster).
resource "alicloud_nat_gateway" "this" {
  vpc_id           = alicloud_vpc.this.id
  vswitch_id       = alicloud_vswitch.nodes[0].id
  nat_gateway_name = "${var.cluster_name}-nat"
  nat_type         = "Enhanced"
  payment_type     = "PayAsYouGo"
  network_type     = "internet"
  tags             = var.tags
}

resource "alicloud_eip_address" "nat" {
  address_name         = "${var.cluster_name}-nat"
  payment_type         = "PayAsYouGo"
  internet_charge_type = "PayByTraffic"
  bandwidth            = "100"
  tags                 = var.tags
}

resource "alicloud_eip_association" "nat" {
  allocation_id = alicloud_eip_address.nat.id
  instance_id   = alicloud_nat_gateway.this.id
  instance_type = "Nat"
}

resource "alicloud_snat_entry" "this" {
  for_each = {
    for vsw in concat(alicloud_vswitch.nodes, alicloud_vswitch.pods) : vsw.vswitch_name => vsw.id
  }

  snat_table_id     = alicloud_nat_gateway.this.snat_table_ids
  source_vswitch_id = each.value
  snat_ip           = alicloud_eip_address.nat.ip_address

  depends_on = [alicloud_eip_association.nat]
}
