# alicloud-ack-terraform

**English** | [简体中文](README.zh-CN.md)

[![terraform](https://github.com/lai3d/alicloud-ack-terraform/actions/workflows/terraform.yml/badge.svg)](https://github.com/lai3d/alicloud-ack-terraform/actions/workflows/terraform.yml)

Terraform config for a managed Kubernetes cluster on Alibaba Cloud (**ACK Pro**), written with plain `alicloud_*` resources:

- VPC across 3 zones: node vSwitches + dedicated pod vSwitches, one Enhanced NAT gateway with SNAT
- ACK managed cluster (control plane run by Alibaba Cloud), IPVS kube-proxy
- **Terway** CNI: pods get VPC IPs from the pod vSwitches, with NetworkPolicy
- **RRSA** (RAM Roles for Service Accounts) for pod access to Alibaba Cloud APIs
- Managed node pool (Alibaba Cloud Linux 3, `ecs.g7.large` × 2) with auto-repair; optional autoscaling
- Disk/NAS/OSS CSI drivers; optional log shipping to Simple Log Service (`monitoring_enabled`)
- Remote state in OSS, locked through a Tablestore table

> **Status:** validated with `terraform validate` against `aliyun/alicloud` 2.x, but not yet applied to a live account. Add-on names/configs and instance availability may need adjusting on first deployment.

Sibling repos: [azure-aks-terraform](https://github.com/lai3d/azure-aks-terraform) (AKS) · [gcp-gke-terraform](https://github.com/lai3d/gcp-gke-terraform) (GKE) · [aws-eks-terraform](https://github.com/lai3d/aws-eks-terraform) (EKS) · [tencentcloud-tke-terraform](https://github.com/lai3d/tencentcloud-tke-terraform) (TKE) · [digitalocean-doks-terraform](https://github.com/lai3d/digitalocean-doks-terraform) (DOKS) · [oci-oke-terraform](https://github.com/lai3d/oci-oke-terraform) (OKE) · [kubeadm-on-aws](https://github.com/lai3d/kubeadm-on-aws) (self-managed, no EKS).

## Layout

```
bootstrap/   # one-time: OSS bucket for state + Tablestore lock table (local state)
terraform/   # VPC, NAT, ACK cluster, node pool (state in OSS)
```

## Prerequisites

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.6
- [aliyun CLI](https://www.alibabacloud.com/help/en/cli/) (`brew install aliyun-cli`) and `jq` — used to fetch the kubeconfig
- kubectl
- An AccessKey for a RAM user with permissions for VPC, NAT, EIP, ECS, ACK (CS), OSS and Tablestore:

  ```bash
  export ALICLOUD_ACCESS_KEY=...
  export ALICLOUD_SECRET_KEY=...
  export ALICLOUD_REGION=ap-southeast-1
  aliyun configure      # for the aliyun CLI
  ```

**One-time account setup in the console** (manual; not automatable here):

1. Activate **Container Service for Kubernetes (ACK)** and grant its default RAM roles (`AliyunCSDefaultRole`, `AliyunCSManagedKubernetesRole`, …) via the console's quick-authorization prompt.
2. Activate **NAT Gateway**, **OSS** and **Tablestore** if they aren't already.

## 1. Bootstrap (once per account)

```bash
cd bootstrap
terraform init
terraform apply
terraform output -raw backend_hcl > ../terraform/backend.hcl
```

The bucket is private, versioned, encrypted, zone-redundant and has `prevent_destroy = true`. The OSS backend can't lock with a lock file, so a Tablestore table (`terraform_lock`, primary key `LockID`) holds the locks. The bootstrap state is local and git-ignored — keep it.

## 2. Cluster

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # adjust as needed
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan

eval "$(terraform output -raw get_credentials_command)"
kubectl get nodes
```

## Main variables

| Variable | Default | Description |
|---|---|---|
| `region` | `ap-southeast-1` | Region (Singapore) |
| `cluster_name` | `demo-ack` | Cluster name and resource name prefix |
| `kubernetes_version` | `null` | `null` = latest version ACK offers |
| `cluster_spec` | `ack.pro.small` | ACK edition |
| `instance_types` | `["ecs.g7.large", "ecs.g6.large"]` | Node types in order of preference; the first decides the zones |
| `node_desired_size` | `2` | Node count when autoscaling is off |
| `autoscaling_enabled` | `false` | ACK node autoscaler between `node_min_size` and `node_max_size` |
| `api_server_public` | `true` | Public endpoint for the API server |
| `network_policy_enabled` | `true` | NetworkPolicy in Terway |
| `monitoring_enabled` | `false` | `logtail-ds` → Simple Log Service (billed per GB) |

## Things to know

- **Pods use VPC IPs** (Terway), from separate `/19` pod vSwitches — similar to the AWS VPC CNI, unlike the AKS/GKE overlays.
- **Zones are picked automatically**: zones that support Enhanced NAT *and* the first instance type. Check `terraform output zones`.
- **The API server is exposed through an SLB** (and its own public IP) when `api_server_public = true`; that SLB is billed separately.
- **ACK Basic (`ack.standard`)** is being retired for new clusters in many regions; ACK Pro has a cluster management fee.

## Cost

Rough order of magnitude with defaults: ACK Pro cluster fee + 2 × `ecs.g7.large` pay-as-you-go + Enhanced NAT gateway (hourly + capacity units) + EIP traffic + API server SLB. Expect on the order of **USD 8–12/day**; check the [pricing calculator](https://www.alibabacloud.com/pricing-calculator) for your region.

## Teardown

Delete in-cluster objects that created cloud resources first — `Service type=LoadBalancer` (SLB/NLB), Ingress, and PVCs (cloud disks) — Terraform doesn't know about them and they can block VPC/vSwitch deletion.

```bash
kubectl get svc -A | grep LoadBalancer
kubectl get pvc -A
terraform destroy
```

The state bucket and Tablestore instance survive (`prevent_destroy` on the bucket). To remove them: empty the bucket (all versions), set `prevent_destroy = false`, then `terraform destroy` in `bootstrap/`.
