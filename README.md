# Homelab Infrastructure as Code

A production-ready Infrastructure as Code solution for deploying and managing a modern homelab environment on Proxmox virtualization platform. This project combines Terraform for infrastructure provisioning and Ansible for configuration management to deliver a fully automated deployment pipeline.

## Table of Contents

- [Overview](#overview)
- [Architecture](#architecture)
- [Technology Stack](#technology-stack)
- [Features](#features)
- [Prerequisites](#prerequisites)
- [Quick Start Guide](#quick-start-guide)
- [Detailed Deployment Instructions](#detailed-deployment-instructions)
- [Post-Deployment Configuration](#post-deployment-configuration)
- [Directory Structure](#directory-structure)
- [Troubleshooting](#troubleshooting)
- [Contributing Guidelines](#contributing-guidelines)

## Overview

This Infrastructure as Code project automates the complete deployment of a homelab environment including:

- **Virtual Machine Provisioning**: Automated VM creation on Proxmox infrastructure
- **Docker Container Orchestration**: Seamless containerized application deployment
- **Network Services**: DNS filtering, reverse proxy, and dashboard services
- **Storage Management**: Persistent data storage via NFS with automatic volume expansion
- **Configuration Management**: Idempotent Ansible playbooks ensuring consistent state

The project follows enterprise best practices including infrastructure modularity, declarative configuration, and a fully automated deployment pipeline.

## Architecture

```mermaid
graph TB
    subgraph "Proxmox Cluster"
        PVE01["Proxmox Node: pve01"]
    end
    
    subgraph "Virtual Machines"
        VM01["VM: svc-docker01<br/>4 vCPU | 4GB RAM<br/>32GB OS Disk"]
    end
    
    subgraph "Containerized Services"
        DNS["AdGuard Home<br/>DNS/Ad Blocking<br/>Port 53"]
        NPM["Nginx Proxy Manager<br/>Reverse Proxy<br/>Ports 80,81,443"]
        HP["Homepage<br/>Dashboard<br/>Port 3005"]
    end
    
    subgraph "Storage Layer"
        NAS["NAS Server<br/>192.168.8.30<br/>/mnt/user/appdata"]
    end
    
    subgraph "Deployment Tools"
        TF["Terraform<br/>VM Provisioning"]
        ANS["Ansible<br/>Configuration Management"]
    end
    
    TF -->|Creates| PVE01
    PVE01 -->|Hosts| VM01
    ANS -->|Configures| VM01
    VM01 -->|Runs| DNS
    VM01 -->|Runs| NPM
    VM01 -->|Runs| HP
    VM01 -->|Mounts NFS| NAS
    DNS & NPM & HP -->|Share Network| VM01
```

### Infrastructure Components

**Compute Layer:**
- Single Proxmox node deployment target (`pve01`)
- VM template-based provisioning for rapid deployment
- Dedicated automation service account (`svc-infra`)

**Network Architecture:**
- Private network segment: `192.168.8.0/24`
- Gateway: `192.168.8.1`
- VM Static IP: `192.168.8.20/24`
- NAS Server: `192.168.8.30`

**Storage Architecture:**
- OS Disk: 32GB (local-lvm storage pool)
- Data Disk: Optional secondary volume for Docker data
- NFS Mount: Persistent application data storage
- LVM with automatic filesystem expansion

**Service Architecture:**
- All services containerized with Docker Compose
- Shared Docker bridge network (`npm_default`) for service communication
- Local volume for stateful data (SQLite databases)
- NFS-backed volumes for persistent configuration

## Technology Stack

| Component | Technology | Version | Purpose |
|-----------|-----------|---------|---------|
| **Hypervisor** | Proxmox VE | - | Virtualization platform |
| **IaC Provisioning** | Terraform | ~0.60.0 (bpg/proxmox) | Infrastructure provisioning |
| **Configuration Management** | Ansible | Latest | System configuration and deployment |
| **Container Runtime** | Docker Engine | Latest | Container orchestration |
| **Compose Orchestration** | Docker Compose v2 | Latest | Multi-container application management |
| **DNS Service** | AdGuard Home | Latest | DNS filtering and ad blocking |
| **Reverse Proxy** | Nginx Proxy Manager | Latest | HTTP/HTTPS reverse proxy and SSL management |
| **Dashboard** | Homepage | v0.8.9 | Homelab dashboard and service aggregator |
| **Storage Protocol** | NFS v3 | - | Network file system for persistent storage |
| **VM Template OS** | Ubuntu 22.04 LTS | - | Guest OS for VMs |

## Features

✅ **Fully Automated Deployment** - Single command deploys entire infrastructure  
✅ **Infrastructure Modularity** - Reusable Terraform modules for VM provisioning  
✅ **Persistent Storage** - NAS integration with automatic volume expansion  
✅ **Service Orchestration** - Docker Compose-based containerized services  
✅ **DNS Filtering** - AdGuard Home for network-wide ad blocking  
✅ **Reverse Proxy** - Nginx Proxy Manager with Let's Encrypt SSL support  
✅ **Centralized Dashboard** - Homepage aggregating all services  
✅ **Idempotent Configuration** - Safe to run playbooks multiple times  
✅ **SSH Key Authentication** - Secure automation without passwords  
✅ **Scalable Architecture** - Easy to add new VMs and services  

## Prerequisites

### System Requirements

- **Proxmox VE 7.x or 8.x**: Installed and configured with network connectivity
- **VM Template**: Ubuntu 22.04 LTS template with ID `9000` on Proxmox
- **NAS Server**: Accessible NFS export at `192.168.8.30:/mnt/user/appdata`
- **Network Access**: SSH access to Proxmox API endpoint

### Local Machine Requirements

- **Terraform**: `>= 1.0`
- **Ansible**: `>= 2.12`
- **SSH Client**: For key management and connectivity
- **Linux/Mac or WSL2**: Recommended for running Makefile commands

### Credentials and Secrets

#### Terraform Variables

Create or update `terraform/environments/production/secrets.auto.tfvars`:

```hcl
proxmox_api_url   = "https://192.168.x.x:8006/"
proxmox_api_token = "user@pam!tokenname=xxxxxxxx-xxxx-xxxx-xxxx-xxxxxxxxxxxx"
```

**Obtaining API Token:**
1. Login to Proxmox Web UI
2. Navigate to: Datacenter → Permissions → API Tokens
3. Create new token with appropriate privileges
4. Copy the full token in format: `user@realm!tokenname=uuid`

#### Ansible SSH Key

The SSH public key configured in [terraform/environments/production/main.tf](terraform/environments/production/main.tf) must be placed in your SSH directory:

```bash
ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIF3zcKg2H3T0GimIu4bRvCzSivhwfCpa/k4Ds3ImM1Ne ansible-master-key
```

## Quick Start Guide

### 1. Clone and Initialize

```bash
cd /path/to/homelab-iac
```

### 2. Configure Terraform Secrets

```bash
cat > terraform/environments/production/secrets.auto.tfvars << EOF
proxmox_api_url   = "https://your-proxmox-ip:8006/"
proxmox_api_token = "your-api-token@pam!tokenname=uuid"
EOF
```

### 3. Deploy Everything

```bash
make deploy
```

This single command will:
1. ✓ Initialize Terraform
2. ✓ Provision VM on Proxmox
3. ✓ Configure host system with Ansible
4. ✓ Deploy containerized services
5. ✓ Mount NFS storage

**Expected Timeline**: 5-10 minutes (depending on network and Proxmox performance)

### 4. Verify Deployment

```bash
# Check service status
ssh svc-infra@192.168.8.20 'docker ps'

# Verify NFS mount
ssh svc-infra@192.168.8.20 'df -h | grep /opt/docker'

# Test services
curl http://192.168.8.20:3000    # AdGuard Home UI
curl http://192.168.8.20:81      # Nginx Proxy Manager UI
curl http://192.168.8.20:3005    # Homepage
```

## Detailed Deployment Instructions

### Deployment Workflow

The deployment process is orchestrated through Terraform and Ansible in a two-stage approach:

#### Stage 1: Infrastructure Provisioning (Terraform)

**Location**: `terraform/environments/production/`

```bash
cd terraform/environments/production
terraform init      # Initialize Terraform working directory
terraform plan      # Review infrastructure changes
terraform apply     # Deploy infrastructure to Proxmox
```

**What Happens:**
- Proxmox provider authenticates with API
- VM cloned from template ID `9000`
- VM configured with specified compute resources
- OS disk provisioned (32GB)
- Network interface attached to vmbr0
- Proxmox agent enabled for IP discovery
- SSH public key injected for Ansible access

#### Stage 2: Configuration Management (Ansible)

**Location**: `ansible/`

```bash
cd ansible
ansible-playbook playbooks/site.yml
```

**Workflow Steps:**

1. **Pre-flight Checks**
   - Waits for SSH daemon on new VM (up to 5 minutes)
   - Gathers system facts (hardware, OS details)

2. **NFS Storage Mounting** (`roles/docker/tasks/01-nas-mount.yml`)
   - Installs `nfs-common` package
   - Creates `/opt/docker` mount point
   - Mounts NAS share with optimized options
   - Performs LVM expansion if additional disk attached

3. **Docker Installation** (`roles/docker/tasks/02-docker-install.yml`)
   - Adds Docker official GPG key
   - Configures Docker repository
   - Installs Docker Engine and Compose plugin
   - Creates shared Docker network (`npm_default`)
   - Frees port 53 for AdGuard DNS

4. **Service Deployment** (`roles/docker/tasks/03-deploy-containers.yml`)
   - Creates stack directories (`/opt/stacks/`)
   - Renders Docker Compose templates
   - Deploys AdGuard Home, Nginx Proxy Manager, Homepage
   - Brings all containers to running state

### Advanced Deployment Options

#### Dry-run (Planning Only)

```bash
make deploy-no-auto-approve
```

This pauses before infrastructure changes, allowing review of `terraform plan` output.

#### Manual Stage-by-Stage Deployment

```bash
# Stage 1 only
cd terraform/environments/production && terraform apply -auto-approve

# Stage 2 only (after VM is running)
cd ansible && ansible-playbook playbooks/site.yml
```

#### Scaling - Add Another Docker VM

1. Add module to `terraform/environments/production/main.tf`:

```hcl
module "svc_docker02" {
  source            = "../../modules/proxmox_vm"
  target_node       = "pve01"
  vm_name           = "svc-docker02"
  os_user           = "svc-infra"
  vmid              = 201
  clone_template_id = 9000
  cpu               = "host"
  cores             = 4
  memory            = 4096
  ip_address        = "192.168.8.21/24"
  gateway           = "192.168.8.1"
  ssh_public_key    = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5..."
  storage_pool      = "local-lvm"
  os_disk_size      = 32
  data_disk_size    = 0
}
```

2. Add host to `ansible/inventories/production/hosts.yml`:

```yaml
docker_nodes:
  hosts:
    svc_docker01:
      ansible_host: 192.168.8.20
    svc_docker02:
      ansible_host: 192.168.8.21
```

3. Redeploy:

```bash
make deploy
```

## Post-Deployment Configuration

### Initial Service Access

After successful deployment, services are available at:

| Service | URL | Default Port | Purpose |
|---------|-----|-------------|---------|
| **AdGuard Home** | `http://192.168.8.20:3000` | 3000 | DNS configuration and filtering |
| **Nginx Proxy Manager** | `http://192.168.8.20:81` | 81 | Reverse proxy and SSL management |
| **Homepage** | `http://192.168.8.20:3005` | 3005 | Service dashboard |
| **DNS Server** | `192.168.8.20:53` | 53 (TCP/UDP) | Network DNS service |

### Service Configuration

#### AdGuard Home

1. Access: `http://192.168.8.20:3000`
2. Initial setup wizard
3. Configure DNS upstream servers
4. Add filtering lists
5. Whitelist/blacklist domains as needed

#### Nginx Proxy Manager

1. Access: `http://192.168.8.20:81`
2. Default credentials: `admin@example.com` / `changeme`
3. Configure proxy hosts for your services
4. Enable SSL certificates via Let's Encrypt
5. Set up access lists and rate limiting

#### Homepage

1. Access: `http://192.168.8.20:3005`
2. Configure via `/opt/docker/homepage/config/`
3. Add service bookmarks and shortcuts
4. Customize appearance and widgets

### Data Persistence

All persistent data is stored in two locations:

**NFS-backed volumes** (survives VM recreation):
```
/opt/docker/adguardhome/conf/     → AdGuard Home config
/opt/docker/nginx-proxy-manager/  → NPM data & Let's Encrypt certs
/opt/docker/homepage/config/      → Homepage configuration
```

**Local Docker volumes** (tied to VM):
```
adguard_work                       → AdGuard Home SQLite database
```

### Backup Strategy

For data protection:

```bash
# Backup NAS-mounted configuration
rsync -av svc-infra@192.168.8.20:/opt/docker /backup/homelab-config

# Backup Docker volumes (requires active VM)
ssh svc-infra@192.168.8.20 'docker run --rm \
  -v adguard_work:/data \
  -v /backup:/backup \
  ubuntu tar czf /backup/adguard_work.tar.gz /data'
```

## Directory Structure

```
homelab-iac/
├── Makefile                          # Deployment orchestration
├── README.md                         # This file
├── terraform/
│   ├── environments/
│   │   └── production/
│   │       ├── main.tf              # VM module instantiation
│   │       ├── provider.tf          # Proxmox provider configuration
│   │       ├── variables.tf         # Variable definitions (API URL, token)
│   │       ├── secrets.auto.tfvars  # Sensitive credentials (git-ignored)
│   │       ├── terraform.tfstate    # State file (local backend)
│   │       └── terraform.tfstate.backup
│   └── modules/
│       ├── proxmox_vm/
│       │   ├── main.tf              # VM resource definition
│       │   ├── variables.tf         # Module input variables
│       │   └── outputs.tf           # Module output values
│       └── proxmox_lxc/             # LXC container module (optional)
├── ansible/
│   ├── ansible.cfg                  # Ansible configuration
│   ├── terraform.tfstate            # Referenced state for dynamic inventory
│   ├── playbooks/
│   │   └── site.yml                 # Main playbook targeting docker_nodes
│   ├── inventories/
│   │   └── production/
│   │       ├── hosts.yml            # Host inventory
│   │       └── group_vars/
│   │           ├── all.yml          # Variables for all hosts
│   │           └── docker_nodes.yml # Docker-specific variables
│   └── roles/
│       ├── common/                  # Common configuration role (optional)
│       ├── docker/
│       │   ├── tasks/
│       │   │   ├── main.yml         # Task orchestration
│       │   │   ├── 01-nas-mount.yml # NFS mount and LVM expansion
│       │   │   ├── 02-docker-install.yml    # Docker Engine setup
│       │   │   └── 03-deploy-containers.yml # Service deployment
│       │   └── templates/
│       │       ├── adguardhome/
│       │       │   └── docker-compose.yml.j2
│       │       ├── nginx-proxy-manager/
│       │       │   └── docker-compose.yml.j2
│       │       └── homepage/
│       │           └── docker-compose.yml.j2
│       └── pbs/                     # Proxmox Backup Server role (optional)
```

### Key Files Explained

| File | Purpose |
|------|---------|
| `Makefile` | Provides `deploy` and `destroy` targets for CI/CD integration |
| `terraform/environments/production/main.tf` | Instantiates the `proxmox_vm` module with production settings |
| `terraform/modules/proxmox_vm/main.tf` | Reusable module for provisioning VMs across multiple environments |
| `ansible/playbooks/site.yml` | Entry point for configuration management |
| `ansible/roles/docker/tasks/` | Modular tasks for NFS, Docker, and service deployment |
| `ansible/roles/docker/templates/` | Jinja2-templated Docker Compose files |

## Troubleshooting

### Deployment Issues

#### Terraform Authentication Fails

**Error**: `401 Unauthorized`

**Solution**:
1. Verify API token format: `user@realm!tokenname=uuid`
2. Confirm token has appropriate privileges:
   - Sys.Audit
   - Nodes.View
   - VMs.Allocate
   - VMs.Clone
3. Check Proxmox firewall allows port 8006
4. Test connectivity:
   ```bash
   curl -k -H "Authorization: PVEAPIToken=user@realm!tokenname=uuid" \
     https://proxmox-ip:8006/api2/json/nodes
   ```

#### VM Creation Timeout

**Error**: `Error waiting for VM to reach expected state`

**Solution**:
1. Verify template ID `9000` exists: `pvesh get /nodes/pve01/qemu`
2. Ensure sufficient disk space in `local-lvm` storage
3. Check Proxmox node `pve01` is online and not in maintenance
4. Increase timeout in Terraform provider configuration

#### Terraform State Issues

**Error**: `Error reading local state backup`

**Solution**:
```bash
# Refresh state
cd terraform/environments/production
terraform refresh

# If corrupted, restore from backup
cp terraform.tfstate.backup terraform.tfstate
```

### Ansible Issues

#### SSH Connection Timeout

**Error**: `SSH connection timeout`

**Solution**:
1. Verify VM is running: SSH to Proxmox node
2. Check SSH port 22 is open: `nmap -p 22 192.168.8.20`
3. Verify SSH key authentication configured:
   ```bash
   ssh -i ~/.ssh/id_ed25519 svc-infra@192.168.8.20 'whoami'
   ```
4. Increase timeout in `ansible/playbooks/site.yml`:
   ```yaml
   timeout: 600  # 10 minutes
   ```

#### NFS Mount Fails

**Error**: `mount.nfs: No such file or directory`

**Solution**:
1. Verify NAS is accessible: `ssh svc-infra@192.168.8.20 'ping 192.168.8.30'`
2. Check NAS export exists:
   ```bash
   ssh root@192.168.8.30 'exportfs'
   ```
3. Verify path permissions: `ls -la /mnt/user/appdata/svc-docker01`
4. Test NFS manually:
   ```bash
   ssh svc-infra@192.168.8.20 'sudo mount -t nfs 192.168.8.30:/mnt/user/appdata /mnt/test'
   ```

#### Docker Service Fails to Start

**Error**: `docker daemon failed to start`

**Solution**:
1. Check Docker installation: `ssh svc-infra@192.168.8.20 'docker --version'`
2. Verify disk space: `ssh svc-infra@192.168.8.20 'df -h /'`
3. Check Docker logs: `ssh svc-infra@192.168.8.20 'sudo journalctl -u docker -n 50'`
4. Restart Docker: `ssh svc-infra@192.168.8.20 'sudo systemctl restart docker'`

#### Port Already in Use

**Error**: `bind: address already in use`

**Solution**:
1. Check listening ports: `ssh svc-infra@192.168.8.20 'sudo ss -tlnp'`
2. Modify port mappings in Docker Compose templates
3. Restart containers:
   ```bash
   ssh svc-infra@192.168.8.20 'docker restart adguardhome npm homepage'
   ```

### Service Issues

#### Services Not Accessible

**Diagnosis**:
```bash
# Check container status
ssh svc-infra@192.168.8.20 'docker ps'

# Check network connectivity
ssh svc-infra@192.168.8.20 'docker network inspect npm_default'

# View container logs
ssh svc-infra@192.168.8.20 'docker logs adguardhome'
```

#### DNS Not Resolving

**Solution**:
1. Verify AdGuard is running: `ssh svc-infra@192.168.8.20 'docker logs adguardhome'`
2. Test DNS resolution:
   ```bash
   nslookup google.com 192.168.8.20
   ```
3. Check systemd-resolved configuration:
   ```bash
   ssh svc-infra@192.168.8.20 'sudo cat /etc/systemd/resolved.conf | grep DNSStubListener'
   ```

#### Reverse Proxy Not Working

**Solution**:
1. Access Nginx Proxy Manager UI at `http://192.168.8.20:81`
2. Verify proxy hosts are added
3. Check backend service connectivity from NPM container:
   ```bash
   ssh svc-infra@192.168.8.20 \
     'docker exec nginx-proxy-manager curl http://adguardhome:80'
   ```
4. Review Nginx logs:
   ```bash
   ssh svc-infra@192.168.8.20 'docker logs nginx-proxy-manager'
   ```

### Cleanup and Rollback

#### Destroy Infrastructure

```bash
make destroy
# Or manually:
cd terraform/environments/production && terraform destroy
```

**This will:**
- ✓ Destroy the VM on Proxmox
- ✓ Remove all Docker containers
- ⚠️ NAS-mounted data remains (safe for recovery)

#### Reapply Configuration (Idempotent)

```bash
# Safe to run multiple times
cd ansible && ansible-playbook playbooks/site.yml
```

## Contributing Guidelines

### Code Style and Standards

- **Terraform**: Follow Terraform style guide (use `terraform fmt`)
- **Ansible**: Follow Ansible best practices (use `ansible-lint`)
- **Shell Scripts**: Use `shellcheck` for validation
- **Markdown**: Follow GitHub Flavored Markdown

### Adding New Services

1. **Create Docker Compose template**:
   ```bash
   mkdir -p ansible/roles/docker/templates/my-service
   vi ansible/roles/docker/templates/my-service/docker-compose.yml.j2
   ```

2. **Update deployment task**:
   ```yaml
   # In ansible/roles/docker/tasks/03-deploy-containers.yml
   - name: Deploy my-service
     community.docker.docker_compose_v2:
       project_src: "/opt/stacks/my-service"
       state: present
   ```

3. **Add to loop in task**:
   ```yaml
   loop:
     - adguardhome
     - nginx-proxy-manager
     - homepage
     - my-service  # Add here
   ```

4. **Test locally**:
   ```bash
   make deploy-no-auto-approve
   # Review plan before applying
   ```

### Adding New VM Types

1. **Create new module** (if needed):
   ```bash
   mkdir -p terraform/modules/proxmox_vm_custom
   cp terraform/modules/proxmox_vm/* terraform/modules/proxmox_vm_custom/
   ```

2. **Instantiate in production configuration**:
   ```hcl
   # In terraform/environments/production/main.tf
   module "svc_custom01" {
     source = "../../modules/proxmox_vm_custom"
     # ... configuration
   }
   ```

3. **Add to Ansible inventory**:
   ```yaml
   # In ansible/inventories/production/hosts.yml
   all:
     children:
       docker_nodes:
         hosts:
           svc_docker01:
             ansible_host: 192.168.8.20
       custom_nodes:  # Add new group
         hosts:
           svc_custom01:
             ansible_host: 192.168.8.30
   ```

4. **Create corresponding role** (if needed):
   ```bash
   mkdir -p ansible/roles/custom-role/tasks
   ```

### Version Control Best Practices

- **Do NOT commit**:
  - `secrets.auto.tfvars` (add to `.gitignore`)
  - `terraform.tfstate*` (use remote backend for production)
  - `.terraform/` directory
  - SSH private keys
  - Container registry credentials

- **Do commit**:
  - All Terraform and Ansible source files
  - `terraform.tfvars.example` (template with placeholder values)
  - Documentation and comments
  - `.gitignore` rules

### Testing Changes

```bash
# Validate Terraform syntax
cd terraform/environments/production && terraform validate

# Format Terraform code
terraform fmt -recursive

# Dry-run Ansible playbook
cd ansible && ansible-playbook playbooks/site.yml --check

# Run Ansible linter
ansible-lint playbooks/site.yml

# Syntax check shell tasks
shellcheck ansible/roles/docker/tasks/01-nas-mount.yml
```

### Submitting Changes

1. Create feature branch: `git checkout -b feature/my-improvement`
2. Make changes and validate
3. Commit with clear messages: `git commit -m "feat: add new service"`
4. Push: `git push origin feature/my-improvement`
5. Create pull request with detailed description

---

## Support and Documentation

For additional help:

- **Proxmox Documentation**: https://pve.proxmox.com/pve-docs/
- **Terraform Proxmox Provider**: https://github.com/bpg/terraform-provider-proxmox
- **Ansible Documentation**: https://docs.ansible.com/
- **Docker Documentation**: https://docs.docker.com/
- **AdGuard Home**: https://adguard.com/en/adguard-home/
- **Nginx Proxy Manager**: https://nginxproxymanager.com/
- **Homepage**: https://gethomepage.dev/

---

**Last Updated**: 2026-07-11  
**Maintained By**: Infrastructure Team  
**License**: See LICENSE file for details
