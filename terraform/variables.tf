variable "region" {
  description = "Alibaba Cloud region."
  type        = string
  default     = "ap-southeast-1"
}

variable "cluster_name" {
  description = "ACK cluster name; also used as a prefix for related resources."
  type        = string
  default     = "demo-ack"
}

variable "kubernetes_version" {
  description = "Kubernetes version. null = the latest version ACK offers."
  type        = string
  default     = null
}

variable "cluster_spec" {
  description = "ACK managed cluster edition: ack.pro.small (ACK Pro) or ack.standard (ACK Basic, where still offered)."
  type        = string
  default     = "ack.pro.small"
}

# ---------------------------------------------------------------- Network
variable "vpc_cidr" {
  type    = string
  default = "10.30.0.0/16"
}

variable "az_count" {
  description = "Number of zones to spread vSwitches and nodes across."
  type        = number
  default     = 3
}

variable "service_cidr" {
  description = "Kubernetes Service CIDR; must not overlap the VPC."
  type        = string
  default     = "172.21.0.0/20"
}

variable "api_server_public" {
  description = "Expose the API server through a public SLB/EIP (needed for kubectl from outside the VPC)."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------- Nodes
variable "instance_types" {
  description = "Node ECS instance types, in order of preference. The first one decides which zones are used."
  type        = list(string)
  default     = ["ecs.g7.large", "ecs.g6.large"]
}

variable "node_desired_size" {
  description = "Fixed node count when autoscaling is off."
  type        = number
  default     = 2
}

variable "autoscaling_enabled" {
  description = "Let ACK's node autoscaler manage the node pool between node_min_size and node_max_size."
  type        = bool
  default     = false
}

variable "node_min_size" {
  type    = number
  default = 1
}

variable "node_max_size" {
  type    = number
  default = 3
}

variable "node_disk_size" {
  description = "System disk size (GiB, ESSD)."
  type        = number
  default     = 40
}

variable "node_key_name" {
  description = "Optional ECS key pair for SSH to nodes. null = no SSH login (use Cloud Assistant / Workbench)."
  type        = string
  default     = null
}

# ---------------------------------------------------------------- Add-ons
variable "network_policy_enabled" {
  description = "Enforce Kubernetes NetworkPolicy in Terway."
  type        = bool
  default     = true
}

variable "monitoring_enabled" {
  description = "Install logtail-ds to ship container logs to Simple Log Service (SLS). SLS bills per GB ingested and stored."
  type        = bool
  default     = false
}

variable "tags" {
  type = map(string)
  default = {
    managed_by = "terraform"
  }
}
