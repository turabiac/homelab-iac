# Homelab Infrastructure as Code

Personal homelab automation for Proxmox VE. Terraform provisions VMs; Ansible configures the OS and deploys containerized services. Configuration lives in Git, data on the NAS or on the VM disk. Both are backed up every night, except the Prometheus history.

This is not production infrastructure, but it follows the same patterns: modular IaC, idempotent playbooks, secrets outside Git, and a documented rebuild path.

## What This Demonstrates

- **Infrastructure provisioning** — reusable Terraform module for Proxmox QEMU VMs via cloud-init
- **Configuration management** — Ansible roles; every template was rendered and compared with the running machines on 2026-12-28
- **Container orchestration** — Docker Compose stacks for network and monitoring services
- **Operations** — Makefile-driven deploy/destroy and a full rebuild runbook

## Architecture

```mermaid
graph TB
    subgraph Control["Control node (e.g. infra-ansible01)"]
        MAKE["make deploy"]
    end

    subgraph Proxmox["Proxmox — pve01"]
        VM1["svc-docker01<br/>2 vCPU · 2 GB RAM<br/>192.168.8.20"]
        VM2["mon-stack01<br/>4 vCPU · 2 GB RAM<br/>192.168.8.40"]
    end

    subgraph DockerStack["svc-docker01 services"]
        AGH["AdGuard Home"]
        NPM["Nginx Proxy Manager"]
        HP["Homepage"]
        HB["Homebox"]
        PT["Promtail"]
    end

    subgraph MonStack["mon-stack01 services"]
        PROM["Prometheus"]
        GRAF["Grafana"]
        TEL["Telegraf"]
        LOKI["Loki · Promtail"]
        EXP["Node / NUT exporters"]
    end

    NAS["NAS — 192.168.8.30<br/>NFS appdata"]

    MAKE -->|Terraform| VM1 & VM2
    MAKE -->|Ansible| VM1 & VM2
    VM1 --> DockerStack
    VM2 --> MonStack
    VM1 & VM2 -->|NFS mounts| NAS
```

| Host | Proxmox VM | IP | Ansible group | Services |
|------|------------|-----|---------------|----------|
| Docker stack | `svc-docker01` | `192.168.8.20` | `docker_nodes` | AdGuard Home, Nginx Proxy Manager, Homepage, Homebox, Promtail |
| Monitoring | `mon-stack01` | `192.168.8.40` | `monitoring_nodes` | Prometheus, Grafana, Loki, Promtail, Telegraf, exporters |

Shared: Proxmox node `pve01`, Ubuntu 22.04 template VMID `9000`, automation user `svc-infra`, gateway `192.168.8.1`.

## Technology Stack

| Layer | Tools |
|-------|-------|
| Hypervisor | Proxmox VE |
| Provisioning | Terraform (`bpg/proxmox` ~0.60) |
| Configuration | Ansible |
| Runtime | Docker Engine + Compose v2 |
| Storage | NFS v3 (unRAID NAS) |
| Guest OS | Ubuntu 22.04 LTS (cloud-init template) |

## Prerequisites

- Proxmox VE with Ubuntu 22.04 template (VMID `9000`) and QEMU guest agent enabled
- Free VMIDs `200` and `300` on node `pve01`
- NFS exports on the NAS for `svc-docker01` and `mon-stack01` appdata paths
- On your control node: Terraform `>= 1.0`, Ansible `>= 2.12`, Make, Git, SSH client

## Quick Start

### 1. Clone and configure secrets

```bash
git clone https://github.com/turabiac/homelab-iac.git
cd homelab-iac

cp terraform/environments/production/secrets.auto.tfvars.example \
   terraform/environments/production/secrets.auto.tfvars
# Edit secrets.auto.tfvars with your Proxmox API URL, token, and SSH public key
```

Create a Proxmox API token under **Datacenter → Permissions → API Tokens**. The SSH public key must match the private key on your control node.

On the Ansible control node, create local-only secrets for the docker stack (not committed):

```bash
cp ansible/inventories/production/group_vars/docker_nodes/secrets.yml.example \
   ansible/inventories/production/group_vars/docker_nodes/secrets.yml
# Generate a pepper: openssl rand -base64 48 | tr -d '\n'
# Paste the value into secrets.yml as homebox_auth_api_key_pepper
chmod 600 ansible/inventories/production/group_vars/docker_nodes/secrets.yml
```

### 2. Deploy everything

```bash
make deploy
```

This runs `terraform apply` (both VMs) then `ansible-playbook playbooks/site.yml` (both stacks).

Expected runtime: ~5–10 minutes.

### 3. Verify

```bash
# Docker stack
ssh svc-infra@192.168.8.20 'docker ps --format "table {{.Names}}\t{{.Status}}"'

# Monitoring stack
ssh svc-infra@192.168.8.40 'docker ps --format "table {{.Names}}\t{{.Status}}"'
```

| Service | URL |
|---------|-----|
| AdGuard Home | `http://192.168.8.20:3000` |
| Nginx Proxy Manager | `http://192.168.8.20:81` |
| Homepage | `http://192.168.8.20:3005` |
| Homebox | `http://192.168.8.20:3100` |
| Grafana | `http://192.168.8.40:3000` (default credentials set in Ansible vars) |
| Prometheus | `http://192.168.8.40:9090` |

## Makefile Targets

| Target | Description |
|--------|-------------|
| `make deploy` | Terraform apply + full Ansible site playbook |
| `make deploy-no-auto-approve` | Same as deploy, but Terraform waits for plan approval |
| `make deploy-mon-stack` | Terraform apply + monitoring playbook only |
| `make test` | `terraform plan` + Ansible `--check --diff` (dry run) |
| `make destroy` | Tear down Proxmox VMs via Terraform |

## How It Works

**Stage 1 — Terraform** (`terraform/environments/production/`)

- Clones VMID `9000` into `svc-docker01` (200) and `mon-stack01` (300)
- Sets CPU, RAM, disk, static IP, and injects SSH key via cloud-init

**Stage 2 — Ansible** (`ansible/`)

- `docker-stack` role: NFS mount → Docker install → AdGuard / NPM / Homepage / Homebox / Promtail (log shipper to Loki)
  - Homepage keeps itself current with two systemd timers: `homepage-sync` adds every new Nginx Proxy Manager host to the dashboard, `homepage-update` installs new `v2` images weekly and rolls back a version that does not come up healthy
- `monitoring-stack` role: NFS mount → Docker install → Prometheus / Grafana / Loki / Promtail / Telegraf / exporters

Playbooks:

- `playbooks/site.yml` — both stacks (used by `make deploy`)
- `playbooks/docker-stack.yml` — docker nodes only
- `playbooks/mon-stack.yml` — monitoring nodes only

## Directory Structure

```
homelab-iac/
├── Makefile
├── README.md
├── runbook.md                          # Full destroy/rebuild procedure
├── docs/
│   └── mon-stack01-iac-guide.md        # Monitoring stack migration notes
├── terraform/
│   ├── environments/production/        # main.tf, provider, variables
│   └── modules/proxmox_vm/             # Reusable QEMU VM module
└── ansible/
    ├── ansible.cfg
    ├── playbooks/
    ├── inventories/production/
    │   ├── hosts.yml
    │   └── group_vars/
    └── roles/
        ├── docker-stack/               # AdGuard, NPM, Homepage, Homebox, Promtail
        └── monitoring-stack/           # Prometheus, Grafana, Loki, exporters
```

## Documentation

| Document | Purpose |
|----------|---------|
| [runbook.md](runbook.md) | Destroy, rebuild, verify, and troubleshoot the full stack |
| [docs/mon-stack01-iac-guide.md](docs/mon-stack01-iac-guide.md) | How the monitoring VM was brought under IaC |

For troubleshooting (SSH timeouts, NFS mounts, container failures), see the runbook — not duplicated here.

## Security Notes

**Never commit:**

- `secrets.auto.tfvars` or any `*.tfvars` with real values
- `group_vars/docker_nodes/secrets.yml` (use `secrets.yml.example` as a template)
- `terraform.tfstate` / `terraform.tfstate.backup`
- SSH private keys or Ansible Vault passwords

**Before making this repo public:**

1. Confirm secrets and state were never pushed to Git history
2. Rotate Proxmox API tokens if there is any doubt
3. Use placeholder values in documentation (see `secrets.auto.tfvars.example`)

Internal IPs (`192.168.8.x`) reflect a private homelab network. Replace with your own addressing when adapting this project.

## References

- [Proxmox VE Docs](https://pve.proxmox.com/pve-docs/)
- [bpg/terraform-provider-proxmox](https://github.com/bpg/terraform-provider-proxmox)
- [Ansible Documentation](https://docs.ansible.com/)
- [Homepage](https://gethomepage.dev/) · [AdGuard Home](https://adguard.com/en/adguard-home/) · [Nginx Proxy Manager](https://nginxproxymanager.com/)

## License

[MIT](LICENSE)

---

**Last updated:** 2026-12-28
