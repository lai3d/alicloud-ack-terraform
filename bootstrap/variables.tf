variable "region" {
  description = "Alibaba Cloud region for the state bucket and lock table."
  type        = string
  default     = "ap-southeast-1"
}

variable "name_prefix" {
  description = "Prefix for the OSS bucket and Tablestore instance; a random suffix is appended."
  type        = string
  default     = "tfstate"
}
