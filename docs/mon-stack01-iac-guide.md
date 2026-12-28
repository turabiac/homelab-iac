# mon-stack01 — Infrastructure as Code Migration Guide

This document explains how to turn your manually-built **mon-stack01** monitoring VM into an idempotent, GitOps-managed stack using the same Terraform + Ansible pattern already used for `svc-docker01`.

---

## The big picture (two layers)

Think of IaC as two separate jobs that must never be mixed:

| Layer | Tool | Owns | Does NOT own |
|-------|------|------|--------------|
| **Infrastructure** | Terraform | VM exists, CPU/RAM, disk, IP, SSH key | Packages, Docker, containers |
| **Configuration** | Ansible | Docker install, NFS mount, compose files, configs | Proxmox VM lifecycle |

```mermaid
flowchart LR
    subgraph Git["Git repo (homelab-iac)"]
        TF["terraform/"]
        ANS["ansible/"]
    end

    subgraph Control["infra-ansible01"]
        MAKE["make deploy-mon-stack"]
    end

    subgraph Proxmox["pve01"]
        VM["mon-stack01 VM"]
    end

    subgraph VM["Inside mon-stack01"]
        DOCKER["Docker Engine"]
        PROM["Prometheus"]
        GRAF["Grafana"]
        TEL["Telegraf"]
        NUT["nut-exporter"]
    end

    TF -->|"terraform apply"| VM
    ANS -->|"ansible-playbook"| VM
    MAKE --> TF
    MAKE --> ANS
    VM --> DOCKER
    DOCKER --> PROM & GRAF & TEL & NUT
```

**Why split them?** Terraform tracks *what exists* in Proxmox state. Ansible tracks *what is configured* on the OS. If you tried to do everything in one tool, you'd lose clarity on rollback and drift detection.

---

## What "idempotent" means (plain English)

> Run the same command twice → end state is identical, nothing breaks.

| Action | First run | Second run |
|--------|-----------|------------|
| `terraform apply` | Creates VM | "No changes" (VM already matches code) |
| `ansible-playbook` | Installs Docker, starts containers | "ok" / "changed: 0" (already correct) |
| Manual `docker compose up` | Works once | May duplicate networks, miss config drift |

**Your exit strategy:** If mon-stack01 dies, you run `make deploy-mon-stack` from `infra-ansible01`. Terraform recreates the VM shell; Ansible reinstalls Docker and redeploys containers; NFS data (Grafana dashboards, Prometheus TSDB config) survives on the NAS.

---

## Step 0 — Audit the live VM (do this first)

Before writing any code, document what exists today. SSH to mon-stack01:

```bash
# What containers are running?
docker ps --format 'table {{.Names}}\t{{.Image}}\t{{.Ports}}'

# Where are compose files?
find /opt -name 'docker-compose*.yml' 2>/dev/null

# Where is persistent data?
docker inspect grafana prometheus telegraf 2>/dev/null | grep -A3 Mounts
df -h | grep -E '/opt|/mnt'

# VM resources (for Terraform)
nproc && free -h && lsblk
```

Save this output in Git as `docs/mon-stack01-audit.md`. This becomes the source of truth for templates.

---

## Step 1 — Terraform: define the VM (skeleton)

Add a second module block in `terraform/environments/production/main.tf`, mirroring `svc-docker01`:

```hcl
module "mon_stack_node" {
  source            = "../../modules/proxmox_vm"

  target_node       = "pve01"
  vm_name           = "mon-stack01"
  os_user           = "svc-infra"
  vmid              = 210          # pick unused VMID — check Proxmox UI
  clone_template_id = 9000
  cpu               = "host"
  cores             = 4            # monitoring needs more RAM/CPU than docker01
  memory            = 2048
  bridge_name       = "vmbr0"
  ip_address        = "192.168.8.22/24"   # use your real IP
  gateway           = "192.168.8.1"
  ssh_public_key    = var.ssh_public_key    # move key to variable, not inline
  storage_pool      = "local-lvm"
  os_disk_size      = 32
  data_disk_size    = 50           # optional: local TSDB if not on NFS
}
```

**Important for existing VM:** If mon-stack01 already exists, use `terraform import` instead of `apply` to adopt it into state — otherwise Terraform will try to create a duplicate. We will do this together once you confirm the VMID and IP.

---

## Step 2 — Ansible inventory

Add a new host group in `ansible/inventories/production/hosts.yml`:

```yaml
monitoring_nodes:
  hosts:
    mon_stack01:
      ansible_host: 192.168.8.22   # your real IP
      ansible_user: svc-infra
```

And variables in `ansible/inventories/production/group_vars/monitoring_nodes.yml`:

```yaml
nas_server: "192.168.8.30"
nas_export_path: "/mnt/cache/appdata"
docker_data_mount: "/opt/docker/mon-stack01"
monitoring_timezone: "Europe/Istanbul"

monitoring_services:
  - prometheus
  - grafana
  - telegraf
  - nut-exporter
```

No hardcoded secrets here — use Ansible Vault for Grafana admin password, API keys, etc.

---

## Step 3 — Ansible role structure

New role: `ansible/roles/monitoring-stack/`

```
monitoring-stack/
├── tasks/
│   ├── main.yml
│   ├── 01-nas-mount.yml
│   ├── 02-docker-install.yml
│   ├── 03-deploy-containers.yml
│   └── 04-configure-prometheus.yml
├── templates/
│   ├── prometheus/
│   │   ├── docker-compose.yml.j2
│   │   └── prometheus.yml.j2
│   ├── grafana/
│   │   └── docker-compose.yml.j2
│   ├── telegraf/
│   │   ├── docker-compose.yml.j2
│   │   └── telegraf.conf.j2
│   └── nut-exporter/
│       └── docker-compose.yml.j2
├── handlers/
│   └── main.yml
└── defaults/
    └── main.yml
```

This mirrors your working `docker` role for `svc-docker01` — same patterns, different services.

---

## Step 4 — How each Ansible task stays idempotent

### NAS mount (`01-nas-mount.yml`)
Uses `ansible.posix.mount` with `state: mounted`. If already mounted → no change.

### Docker install (`02-docker-install.yml`)
Reuse tasks from `roles/docker/tasks/02-docker-install.yml` via:
```yaml
- import_role:
    name: docker
    tasks_from: 02-docker-install.yml
```
Or extract shared logic into a `common` role later.

### Deploy containers (`03-deploy-containers.yml`)
```yaml
- name: Deploy monitoring stack compose files
  ansible.builtin.template:
    src: "{{ item }}/docker-compose.yml.j2"
    dest: "/opt/stacks/{{ item }}/docker-compose.yml"
  loop: "{{ monitoring_services }}"

- name: Ensure monitoring containers are running
  community.docker.docker_compose_v2:
    project_src: "/opt/stacks/{{ item }}"
    state: present
  loop: "{{ monitoring_services }}"
```

`state: present` = containers running. Re-running does not restart unless the compose file changed.

### Prometheus config (`04-configure-prometheus.yml`)
Template `prometheus.yml.j2` with scrape targets as variables. When targets change in Git, Ansible updates the file and notifies a handler to reload Prometheus (not full restart).

---

## Step 5 — Separate config from data (critical for observability)

| Type | Lives in Git (templates) | Lives on NAS (persistent) |
|------|--------------------------|---------------------------|
| docker-compose.yml | ✅ `/opt/stacks/` (deployed by Ansible) | — |
| prometheus.yml scrape config | ✅ templated | — |
| Prometheus TSDB (metrics DB) | ❌ never in Git | ✅ NFS volume |
| Grafana SQLite/DB | ❌ | ✅ NFS volume |
| Grafana dashboards (exported JSON) | ✅ optional in Git | ✅ or provision via API |
| Secrets (passwords, API tokens) | ✅ Ansible Vault only | ❌ |

**Rule:** Git = desired state. NAS = historical data you cannot lose.

---

## Step 6 — Playbook and Makefile target

`ansible/playbooks/mon-stack.yml`:
```yaml
- hosts: monitoring_nodes
  become: yes
  roles:
    - monitoring-stack
```

`Makefile` addition:
```makefile
deploy-mon-stack:
	cd terraform/environments/production && terraform init && terraform apply -auto-approve
	cd ansible && ansible-playbook playbooks/mon-stack.yml
```

One command from `infra-ansible01` rebuilds the entire observability node.

---

## Step 7 — Migration strategy (existing VM → IaC)

Do **not** destroy the live VM on day one. Use this phased approach:

### Phase A — Document (1 session)
1. Audit live VM (Step 0)
2. Copy existing compose files into `templates/` as `.j2`
3. Commit to Git

### Phase B — Ansible only (safe)
1. Run `ansible-playbook playbooks/mon-stack.yml --check --diff`
2. Review what would change
3. Run without `--check` — Ansible converges live VM to match Git
4. Verify Grafana/Prometheus still work

### Phase C — Import VM into Terraform
1. `terraform import module.mon_stack_node.proxmox_virtual_environment_vm.this <vmid>`
2. `terraform plan` — should show zero or minimal drift
3. Fix any drift in `.tf` files until plan is clean

### Phase D — GitOps enforcement
1. Any change → edit Git → run playbook
2. Never SSH to edit compose files manually again
3. Optional: GitHub Actions or cron on ansible01 for drift detection

---

## What we need from you next

To implement the actual templates (not just scaffolding), provide:

1. **mon-stack01 IP address** and **Proxmox VMID**
2. Output of the audit commands from Step 0
3. Whether Prometheus data lives on local disk or NFS
4. How Telegraf is deployed (container vs host agent)
5. UPS connection details for nut-exporter (NUT server host/IP)

---

## Rollback / disaster recovery

| Scenario | Action |
|----------|--------|
| Bad Ansible change | `git revert` + re-run playbook |
| VM corrupted | `terraform apply` (recreates VM) + playbook (restores services) + NFS data intact |
| Lost Prometheus metrics | Restore TSDB from PBS backup or accept metrics gap |
| Lost Grafana dashboards | Re-provision from JSON in Git, or restore Grafana DB from NAS backup |

**Backup priority for this VM:** Grafana config + Prometheus scrape config in Git; TSDB and Grafana DB on NAS included in unRAID/PBS backup schedule.
