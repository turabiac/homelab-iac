# Runbook: Infrastructure Rebuild

This runbook describes how to **destroy and fully rebuild** the homelab VMs and their configuration from scratch. All commands assume you run them from the **repository root** (`homelab-iac/`).

## Target Topology

| Host | VM name (Proxmox) | IP | Ansible group | Role |
|------|-------------------|-----|---------------|------|
| Docker stack | `svc-docker01` | `192.168.8.20` | `docker_nodes` | AdGuard, NPM, Homepage, Homebox, Promtail |
| Monitoring stack | `mon-stack01` | `192.168.8.40` | `monitoring_nodes` | Prometheus, Grafana, Loki, exporters |

Shared dependencies:

| Component | Value |
|-----------|-------|
| Proxmox node | `pve01` |
| Cloud-init template | VMID `9000` (Ubuntu 22.04) |
| Gateway | `192.168.8.1/24` |
| NAS | `192.168.8.30` |
| Automation user | `svc-infra` (SSH key auth) |

## 1. Prerequisites

Before starting, confirm the following on your **control node** (e.g. `infra-ansible01`):

### Software

- **Terraform** `>= 1.0`
- **Ansible** `>= 2.12`
- **Make**, **Git**, and an SSH client
- Repository cloned locally:

```bash
git clone <your-repo-url> homelab-iac
cd homelab-iac
```

### Proxmox

- Proxmox VE is online and reachable on port `8006`
- Node `pve01` has enough resources and free VMIDs `200` and `300`
- Ubuntu 22.04 template **VMID 9000** exists with QEMU guest agent enabled
- Storage pool `local-lvm` has space for two 32 GB disks

### Network & Storage

- Control node can reach `192.168.8.0/24`
- NAS at `192.168.8.30` is online with NFS exports:
  - `192.168.8.30:/mnt/cache/appdata/svc-docker01` → mounted at `/opt/docker` on `svc-docker01`
  - `192.168.8.30:/mnt/cache/appdata/mon-stack01` → mounted at `/opt/docker/mon-stack01` on `mon-stack01`

### Credentials

Create `terraform/environments/production/secrets.auto.tfvars` (git-ignored). Example:

```hcl
proxmox_api_url   = "https://192.168.8.99:8006/"
proxmox_api_token = "user@pam!tokenname=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
ssh_public_key    = "ssh-ed25519 AAAA... your-public-key"
```

Requirements:

- **Proxmox API token** with privileges to clone VMs, allocate resources, and manage QEMU guests
- **SSH public key** matching the private key on the control node (typically `~/.ssh/id_ed25519`)
- The private key must allow login as `svc-infra` on newly provisioned VMs

> **Note:** Ansible already has `host_key_checking = False` in `ansible/ansible.cfg`. Manual `ssh` commands from your workstation may still fail if an IP was reused; see [Troubleshooting](#5-troubleshooting--common-issues).

---

## 2. Rebuild (Recommended — Makefile)

From the repo root:

```bash
# 1. Tear down existing VMs (interactive — review the plan before confirming)
make destroy

# 2. Provision VMs and deploy configuration
make deploy
```

What `make deploy` does:

1. `terraform init` + `terraform apply -auto-approve` in `terraform/environments/production/`
2. `ansible-playbook playbooks/site.yml` in `ansible/`

Dry-run before applying changes:

```bash
make test
```

Apply Terraform without auto-approve (review plan first):

```bash
make deploy-no-auto-approve
```

**Expected Terraform output:**

```text
Apply complete! Resources: 2 added, 0 changed, 0 destroyed.
```

---

## 3. Rebuild (Manual Steps)

Use this if you prefer explicit control over each stage. **Start every block from the repo root.**

### 3.1 Destroy existing infrastructure

```bash
cd terraform/environments/production
terraform init
terraform destroy
cd ../../..
```

Review the destroy plan carefully. Confirm only the intended VMs (`svc-docker01`, `mon-stack01`) are removed.

### 3.2 Provision VMs with Terraform

```bash
cd terraform/environments/production
terraform init
terraform plan
terraform apply -auto-approve
cd ../../..
```

Wait until both VMs are running in the Proxmox UI before continuing. `site.yml` waits up to 5 minutes for SSH, but a failed cloud-init or wrong template will still cause Ansible to fail.

### 3.3 Configure with Ansible

```bash
cd ansible

# Preview changes (no modifications)
ansible-playbook playbooks/site.yml --check --diff

# Apply configuration
ansible-playbook playbooks/site.yml

cd ..
```

### 3.4 Idempotency verification

Run the playbook a second time. A converged system should report no changes. If a task still does, fix the task: a change on every run hides a real one.


```bash
cd ansible
ansible-playbook playbooks/site.yml
cd ..
```

**Expected PLAY RECAP (second run):**

```text
svc_docker01               : ok=XX   changed=0    unreachable=0    failed=0
mon_stack01                : ok=XX   changed=0    unreachable=0    failed=0
```

---

## 4. Verification

### 4.1 Network & OS layer

From the repo root:

```bash
cd ansible
ansible all -m ping
cd ..
```

Expected: `pong` for both hosts.

Manual SSH check:

```bash
ssh svc-infra@192.168.8.20 'hostname && uptime'
ssh svc-infra@192.168.8.40 'hostname && uptime'
```

### 4.2 Storage layer

```bash
ssh svc-infra@192.168.8.20 'mount | grep /opt/docker'
ssh svc-infra@192.168.8.40 'mount | grep mon-stack01'
```

Expected NFS mounts:

- `192.168.8.30:/mnt/cache/appdata/svc-docker01` on `/opt/docker`
- `192.168.8.30:/mnt/cache/appdata/mon-stack01` on `/opt/docker/mon-stack01`

### 4.3 Docker services (svc-docker01)

```bash
ssh svc-infra@192.168.8.20 'docker ps --format "table {{.Names}}\t{{.Status}}"'
```

Expected containers include: `adguardhome`, `nginx-proxy-manager`, `homepage`, `homebox`, `promtail`.

Quick HTTP checks (from a machine on the same network):

```bash
curl -s -o /dev/null -w "%{http_code}\n" http://192.168.8.20:3000   # AdGuard Home
curl -s -o /dev/null -w "%{http_code}\n" http://192.168.8.20:81     # Nginx Proxy Manager
curl -s -o /dev/null -w "%{http_code}\n" http://192.168.8.20:3005   # Homepage
curl -s -o /dev/null -w "%{http_code}\n" http://192.168.8.20:3100   # Homebox
```

#### Homepage automation

Homepage edits its own service list and updates its own image. Both run on `svc-docker01`:

```bash
systemctl list-timers 'homepage-*'
sudo homepage-sync --dry-run                      # show what would be added or removed
sudo systemctl start homepage-update              # look for a new version now
journalctl -u homepage-sync -u homepage-update
```

- Handwritten entries in `/opt/docker/homepage/config/services.yaml` are never touched. To keep a host off the page, add `# hide: example.lab.local` to that file.
- The image follows the `v2` tag. A move to `v3` is a manual change of the compose template.

### 4.4 Monitoring stack (mon-stack01)

```bash
ssh svc-infra@192.168.8.40 'docker ps --format "table {{.Names}}\t{{.Status}}"'
```

Expected containers include: `prometheus`, `grafana`, `loki`, `promtail`, `telegraf`, `node-exporter`, `nut-exporter`.

Application checks:

- Open **Grafana** at `https://grafana.lab.local/` (via NPM / DNS)
- Confirm Prometheus targets are **UP** (Proxmox, NAS, NUT UPS exporters)
- Verify NAS-related metrics and dashboards show recent data

Prometheus target check (on the monitoring VM):

```bash
ssh svc-infra@192.168.8.40 'curl -s http://127.0.0.1:9090/api/v1/targets | grep -o "\"health\":\"[^\"]*\"" | sort | uniq -c'
```

Expected: targets reporting `"health":"up"`.

---

## 5. Troubleshooting & Common Issues

### SSH host key verification failed (manual SSH only)

**Symptom:** `WARNING: REMOTE HOST IDENTIFICATION HAS CHANGED` when using `ssh` directly.

**Cause:** A VM was recreated at an IP that already exists in `~/.ssh/known_hosts`.

**Fix:**

```bash
ssh-keygen -R 192.168.8.20
ssh-keygen -R 192.168.8.40
```

Ansible is unaffected — `host_key_checking = False` is already set in `ansible/ansible.cfg`.

### Ansible unreachable / connection timeout

1. Confirm VMs are running in Proxmox
2. Ping the target: `ping -c 3 192.168.8.20`
3. Test SSH with verbose output: `ssh -v svc-infra@192.168.8.20`
4. Verify `ssh_public_key` in `secrets.auto.tfvars` matches your control node's private key
5. Confirm template VMID `9000` exists and cloud-init injected the user correctly

### Terraform authentication fails

1. Verify token format: `user@realm!tokenname=uuid`
2. Test API access:

```bash
curl -k -H "Authorization: PVEAPIToken=USER@REALM!TOKENID=UUID" \
  https://<proxmox-ip>:8006/api2/json/nodes
```

### NAS mount missing or Grafana has no data

**Symptom:** Playbook fails at mount tasks, or Grafana/Prometheus containers start but show no data.

**Diagnosis:**

```bash
# From svc-docker01
ssh svc-infra@192.168.8.20 'df -h /opt/docker && mount | grep nfs'

# From mon-stack01
ssh svc-infra@192.168.8.40 'df -h /opt/docker/mon-stack01 && mount | grep nfs'
```

**Checks on NAS (`192.168.8.30`):**

- Export paths exist: `/mnt/cache/appdata/svc-docker01` and `/mnt/cache/appdata/mon-stack01`
- NFS is running and the VM subnets are allowed
- Test from VM: `showmount -e 192.168.8.30`

**Re-apply configuration** (after fixing NAS):

```bash
cd ansible && ansible-playbook playbooks/site.yml && cd ..
```

### Containers not running

```bash
ssh svc-infra@192.168.8.20 'docker ps -a'
ssh svc-infra@192.168.8.40 'docker ps -a'
```

Inspect logs for failed containers:

```bash
ssh svc-infra@192.168.8.40 'docker logs grafana --tail 50'
```

Re-run Ansible to converge state:

```bash
cd ansible && ansible-playbook playbooks/site.yml && cd ..
```

---

## 6. Exit Strategy

| Action | Data impact |
|--------|-------------|
| `make destroy` / `terraform destroy` | VMs and local disks removed |
| NFS appdata on NAS | **Preserved** — configs, Grafana DB, Prometheus and Loki data survive rebuild |
| Docker volumes on the VM disk (Homebox, AdGuard statistics) | **Lost** with the VM. Take a backup first, see [Homebox data](#homebox-data) |
| Re-run `make deploy` | Idempotent; safe to run multiple times after fixing root cause |

**Rollback:** If a rebuild fails mid-way, fix the underlying issue (NAS, API token, template), then re-run `make deploy`. No need to destroy again unless Terraform state and Proxmox are out of sync.

**Backup before destructive rebuild (optional):**

```bash
rsync -av svc-infra@192.168.8.20:/opt/docker/ ./backup/svc-docker01/
rsync -av svc-infra@192.168.8.40:/opt/docker/mon-stack01/ ./backup/mon-stack01/
```

Or snapshot the NAS `appdata` share from unRAID before running `make destroy`.

### Homebox data

The Homebox inventory is in the Docker volume `homebox_data` on the disk of `svc-docker01`, not on the NAS. `/opt/docker/homebox/data` on the NAS is an old copy from October 2026; do not restore from it.

Before a rebuild, save the volume; after `make deploy`, put it back:

```bash
# before
ssh svc-infra@192.168.8.20 'docker stop homebox && docker run --rm -v homebox_data:/d alpine tar -C /d -czf - .' > homebox_data.tgz
# after
ssh svc-infra@192.168.8.20 'docker stop homebox && docker run --rm -i -v homebox_data:/d alpine tar -C /d -xzf - && docker start homebox' < homebox_data.tgz
```

If the VM is already gone, take the same folder (`/var/lib/docker/volumes/homebox_data/_data`) from the last Proxmox Backup Server backup of VM 200.
