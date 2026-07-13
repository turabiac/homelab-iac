# AGENTS.md

## Cursor Cloud specific instructions

This repo is **Infrastructure as Code** (Terraform + Ansible) that provisions Proxmox VMs
and configures them to run Dockerized homelab services (AdGuard Home, Nginx Proxy Manager,
Homepage, and a Prometheus/Grafana monitoring stack). See `README.md` and `runbook.md` for
the full workflow; `Makefile` has the canonical `test` / `deploy` / `destroy` targets.

### Important: there is no real infrastructure in this VM
The code targets a real homelab network (`192.168.8.0/24`: Proxmox `pve01`, NAS `192.168.8.30`,
hosts `192.168.8.20` / `192.168.8.40`). None of that exists in the Cloud VM, so you **cannot**
run a real `terraform apply` or `ansible-playbook playbooks/site.yml` against those hosts:
- `ansible-playbook ... --check` / deploy → `UNREACHABLE` (expected; hosts absent).
- `terraform plan` → **works fully offline**. The `bpg/proxmox` provider defers auth to
  apply-time, so `terraform plan` succeeds with dummy vars and plans the 2 VMs.

### Toolchain (installed in the snapshot)
- `terraform` and `shellcheck` via apt; `ansible` is the system package (`/usr/bin`).
- `ansible-lint` is installed via **pipx**, at `~/.local/bin/ansible-lint`. Ensure
  `~/.local/bin` is on `PATH` (`export PATH="$HOME/.local/bin:$PATH"`).
- Ansible collections: `community.docker` was upgraded to **5.2.1** (in `~/.ansible`, takes
  precedence over the broken system 3.7.0) and the `docker` Python SDK (`docker-py`) is
  pip-installed for `/usr/bin/python3`. The bundled system `community.docker` 3.7.0 fails
  with newer `requests` (`Not supported URL scheme http+docker`), hence the upgrade.

### Lint / test commands
- Terraform: `terraform -chdir=terraform/environments/production init` then `terraform validate`;
  `terraform fmt -check -recursive` (note: repo currently has pre-existing `fmt` diffs).
- Ansible: `ansible-playbook playbooks/<pb>.yml --syntax-check` and `ansible-lint`
  (run from `ansible/`; ansible-lint reports pre-existing style findings — the tool works).

### Running services locally (Docker-in-Docker caveats)
There is **no systemd** here, so Docker must be started manually:
`sudo dockerd` (run it in a tmux session so it persists). Docker is configured with
`fuse-overlayfs` and `containerd-snapshotter: false` (required for Docker 29 + fuse-overlayfs).

- **Nested cgroup limit (important):** the cgroup-v2 namespace root is permanently
  `domain threaded`, so the domain-only `memory`/`cpu` controllers are unavailable. Containers
  that set `mem_limit` or `deploy.resources.limits` (all the repo compose templates do) fail to
  **start** with `cannot enter cgroupv2 "/sys/fs/cgroup/docker" ... it is in threaded mode`.
  Plain/unlimited containers run fine. To bring a repo service stack up locally, add a
  `docker-compose.override.yml` next to the rendered compose that neutralizes the limits:
  `deploy.resources.limits.memory: "0"`, `cpus: "0"`, and `mem_limit: "0"` (strings). This only
  affects this nested VM; the limits apply normally on the real homelab VMs.
- The fastest end-to-end sanity check is to render the real templates in
  `ansible/roles/docker-stack/templates/<svc>/docker-compose.yml.j2` to `/opt/stacks/<svc>/`
  (via `ansible.builtin.template`) and bring them up with `community.docker.docker_compose_v2`,
  exactly like `roles/docker-stack/tasks/03-deploy-containers.yml` does.
- **Homepage** dashboard → `http://localhost:3005` is the easiest visual check; config lives in
  `/opt/docker/homepage/config/*.yaml` and is served via `/api/services` (Next.js, so raw HTML
  won't contain the config — check the API or a browser).
- **AdGuard** first run serves its setup wizard on container port **3000**, but the repo compose
  maps host `3000 -> container 80`, so the wizard is not reachable from the host until initial
  setup completes. The container itself runs fine (`docker logs adguardhome`).
