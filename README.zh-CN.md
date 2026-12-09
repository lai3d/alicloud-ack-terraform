# alicloud-ack-terraform

[English](README.md) | **简体中文**

[![terraform](https://github.com/lai3d/alicloud-ack-terraform/actions/workflows/terraform.yml/badge.svg)](https://github.com/lai3d/alicloud-ack-terraform/actions/workflows/terraform.yml)

用 Terraform 在阿里云上创建托管 Kubernetes 集群（**ACK Pro**），全部使用原生 `alicloud_*` 资源编写：

- 跨 3 个可用区的 VPC：节点交换机 + 独立的 Pod 交换机，一个增强型 NAT 网关做 SNAT
- ACK 托管集群（控制面由阿里云运维），kube-proxy 使用 IPVS 模式
- **Terway** 网络插件：Pod 从 Pod 交换机获得 VPC IP，支持 NetworkPolicy
- **RRSA**（RAM Roles for Service Accounts），让 Pod 访问阿里云 API
- 托管节点池（Alibaba Cloud Linux 3，`ecs.g7.large` × 2），开启自动修复；自动伸缩可选
- 云盘 / NAS / OSS CSI 驱动；可选把日志发送到日志服务 SLS（`monitoring_enabled`）
- 远程 state 存在 OSS，通过表格存储（Tablestore）表加锁

> **状态：** 已用 `terraform validate` 针对 `aliyun/alicloud` 2.x 校验通过，但还没有在真实账户上 apply 过。首次部署时，add-on 的名称或配置、实例规格的可用性可能需要调整。

姊妹仓库：[azure-aks-terraform](https://github.com/lai3d/azure-aks-terraform) (AKS) · [gcp-gke-terraform](https://github.com/lai3d/gcp-gke-terraform) (GKE) · [aws-eks-terraform](https://github.com/lai3d/aws-eks-terraform) (EKS) · [tencentcloud-tke-terraform](https://github.com/lai3d/tencentcloud-tke-terraform) (TKE) · [digitalocean-doks-terraform](https://github.com/lai3d/digitalocean-doks-terraform) (DOKS) · [oci-oke-terraform](https://github.com/lai3d/oci-oke-terraform) (OKE) · [kubeadm-on-aws](https://github.com/lai3d/kubeadm-on-aws) （自建，不用 EKS）。

## 目录结构

```
bootstrap/   # 一次性：存 state 的 OSS bucket + Tablestore 锁表（本地 state）
terraform/   # VPC、NAT、ACK 集群、节点池（state 存在 OSS）
```

## 前置条件

- [Terraform](https://developer.hashicorp.com/terraform/install) >= 1.6
- [aliyun CLI](https://www.alibabacloud.com/help/zh/cli/)（`brew install aliyun-cli`）和 `jq`，用于获取 kubeconfig
- kubectl
- 一个 RAM 用户的 AccessKey，需要有 VPC、NAT、EIP、ECS、ACK（CS）、OSS 和 Tablestore 的权限：

  ```bash
  export ALICLOUD_ACCESS_KEY=...
  export ALICLOUD_SECRET_KEY=...
  export ALICLOUD_REGION=ap-southeast-1
  aliyun configure      # 给 aliyun CLI 用
  ```

**在控制台做一次性的账户设置**（需要手动完成，这里无法自动化）：

1. 开通**容器服务 Kubernetes 版（ACK）**，并在控制台的快速授权提示中授予它的默认 RAM 角色（`AliyunCSDefaultRole`、`AliyunCSManagedKubernetesRole` 等）。
2. 如果还没开通，开通 **NAT 网关**、**OSS** 和**表格存储（Tablestore）**。

## 1. Bootstrap（每个账户一次）

```bash
cd bootstrap
terraform init
terraform apply
terraform output -raw backend_hcl > ../terraform/backend.hcl
```

这个 bucket 是私有的，开启了版本控制、加密和同城冗余（ZRS），并设置了 `prevent_destroy = true`。OSS backend 不支持用锁文件加锁，所以用一张 Tablestore 表（`terraform_lock`，主键 `LockID`）存放锁。bootstrap 自己的 state 保存在本地并被 gitignore，请保留好。

## 2. 集群

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # 按需修改
terraform init -backend-config=backend.hcl
terraform plan -out tfplan
terraform apply tfplan

eval "$(terraform output -raw get_credentials_command)"
kubectl get nodes
```

## 主要变量

| 变量 | 默认值 | 说明 |
|---|---|---|
| `region` | `ap-southeast-1` | 区域（新加坡） |
| `cluster_name` | `demo-ack` | 集群名，也是资源名前缀 |
| `kubernetes_version` | `null` | `null` 表示使用 ACK 提供的最新版本 |
| `cluster_spec` | `ack.pro.small` | ACK 版本类型 |
| `instance_types` | `["ecs.g7.large", "ecs.g6.large"]` | 节点规格，按优先级排列；第一个规格决定使用哪些可用区 |
| `node_desired_size` | `2` | 不开自动伸缩时的节点数 |
| `autoscaling_enabled` | `false` | 由 ACK 节点自动伸缩在 `node_min_size` 和 `node_max_size` 之间调整 |
| `api_server_public` | `true` | API Server 是否开放公网访问 |
| `network_policy_enabled` | `true` | Terway 是否执行 NetworkPolicy |
| `monitoring_enabled` | `false` | `logtail-ds` → 日志服务 SLS（按 GB 计费） |

## 需要知道的事

- **Pod 使用 VPC IP**（Terway），来自单独的 `/19` Pod 交换机。这和 AWS VPC CNI 类似，和 AKS、GKE 的 overlay 网络不同。
- **可用区自动选择**：取同时支持增强型 NAT *和*第一个实例规格的可用区。可以用 `terraform output zones` 查看。
- **API Server 通过一个 SLB 对外暴露**（有自己的公网 IP），前提是 `api_server_public = true`。这个 SLB 单独计费。
- **ACK 基础版（`ack.standard`）** 在很多区域已不能新建集群；ACK Pro 版有集群管理费。

## 费用

默认配置的大致量级：ACK Pro 集群管理费 + 2 台按量付费 `ecs.g7.large` + 增强型 NAT 网关（按小时 + 性能容量单位）+ EIP 流量 + API Server 的 SLB。大约**每天 8–12 美元**，具体以[价格计算器](https://www.alibabacloud.com/pricing-calculator)上你所在区域的价格为准。

## 销毁

先删掉集群里会创建云资源的对象：`Service type=LoadBalancer`（SLB/NLB）、Ingress 和 PVC（云盘）。Terraform 不知道这些资源，它们可能导致 VPC 或交换机删除失败。

```bash
kubectl get svc -A | grep LoadBalancer
kubectl get pvc -A
terraform destroy
```

State bucket 和 Tablestore 实例会保留下来（bucket 设置了 `prevent_destroy`）。要删除它们：先清空 bucket（包括所有版本），把 `prevent_destroy` 改为 `false`，再在 `bootstrap/` 里执行 `terraform destroy`。
