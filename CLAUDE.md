# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## What this is

Two Terraform root modules for a managed ACK (Alibaba Cloud Container Service for Kubernetes) cluster, written with plain `alicloud_*` resources to mirror the sibling repos (`terraform-azure-aks`, `gcp-gke-terraform`, `aws-eks-terraform`). Provider `aliyun/alicloud ~> 2.0`. **Not yet applied to a live account** — treat add-on names/configs as unverified until a real apply.

- `bootstrap/` — OSS state bucket (`prevent_destroy`) + Tablestore instance/table for locks. Local state.
- `terraform/` — VPC, vSwitches, NAT, ACK cluster, node pool. `oss` backend, partial config; `bucket`/`region`/`tablestore_endpoint`/`tablestore_table` in gitignored `terraform/backend.hcl`.

## Commands

```bash
terraform fmt -recursive                                  # CI runs fmt -check -recursive -diff from the repo root
(cd bootstrap && terraform init -backend=false && terraform validate)
(cd terraform && terraform init -backend=false && terraform validate)

# Real deploy (ALICLOUD_ACCESS_KEY / ALICLOUD_SECRET_KEY required)
(cd bootstrap && terraform apply && terraform output -raw backend_hcl > ../terraform/backend.hcl)
cd terraform && terraform init -backend-config=backend.hcl && terraform plan -out tfplan && terraform apply tfplan
```

CI (`.github/workflows/terraform.yml`): `fmt` job + `validate` matrix over both directories. Nothing in CI talks to Alibaba Cloud.

## Architecture notes

- **Check the provider schema, not memory.** Many `alicloud` attributes are renamed/deprecated (e.g. node pool `name` → `node_pool_name`, cluster `worker_vswitch_ids` → `vswitch_ids`, `alicloud_oss_bucket.acl` → `alicloud_oss_bucket_acl`). `terraform providers schema -json` after `init` is the source of truth. The OSS backend does **not** support `use_lockfile`; locking is Tablestore-only.
- **Zones** = intersection of `alicloud_enhanced_nat_available_zones` and zones offering `instance_types[0]`, sorted, first `az_count`. Changing `instance_types[0]` can change zones and therefore recreate vSwitches.
- **Terway** gives pods VPC IPs from `alicloud_vswitch.pods` (/19 per zone); nodes live in `alicloud_vswitch.nodes` (/20). Both sets get SNAT entries on the single Enhanced NAT gateway. The cluster has `new_nat_gateway = false` because NAT is managed in `network.tf`, and `depends_on` the SNAT entries so nodes have egress at bootstrap.
- **Add-ons** are declared as `addons` blocks on the cluster (`terway-eniip`, `csi-plugin`, `csi-provisioner`, `nginx-ingress-controller` disabled, optional `logtail-ds`). Changing these may force cluster replacement — check the plan.
- **Node pool:** `desired_size` is used only when `autoscaling_enabled = false`; otherwise a `scaling_config` block hands the range to ACK's autoscaler. `management` enables auto-repair.
- **RRSA** (`enable_rrsa`) is the pod-identity mechanism; issuer URL is output as `rrsa_oidc_issuer_url`.
- **Teardown:** LoadBalancer Services / Ingress / PVCs create SLBs and disks outside Terraform; delete them before `terraform destroy`.

## Conventions

- Docs are English by default with a Simplified Chinese twin (`README.md` ↔ `README.zh-CN.md`, `docs/*.md` ↔ `docs/*.zh-CN.md`), cross-linked by a language switcher on line 3. Update both.
- New user-facing variables go into `terraform/terraform.tfvars.example` and both READMEs' variable tables.
- Repo is public: never commit AccessKeys, account IDs, bucket names, `backend.hcl`, state or plan files.
