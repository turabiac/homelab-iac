# monitoring-stack Ansible Role

Idempotent configuration for **mon-stack01** — the homelab observability node.

## Services managed by this role

| Service | Purpose |
|---------|---------|
| Prometheus | Metrics database and scrape engine |
| Grafana | Dashboards and visualization |
| Telegraf | Host/container metrics collector |
| nut-exporter | UPS metrics (Network UPS Tools) |
| Alertmanager | *(optional)* Alert routing |
| node-exporter | *(optional)* Linux host metrics |

## Role task flow

```
01-nas-mount.yml      → NFS mount for persistent config/data
02-docker-install.yml → Docker Engine (or depend on docker role)
03-deploy-containers.yml → Render compose templates + docker compose up
04-configure-prometheus.yml → Scrape targets, retention, rules
```

## Usage

```bash
cd ansible
ansible-playbook playbooks/mon-stack.yml
```

## Data persistence (planned)

```
/opt/docker/mon-stack01/
├── prometheus/data/
├── prometheus/config/
├── grafana/
├── alertmanager/
└── telegraf/
```

Compose files live on the OS disk at `/opt/stacks/<service>/` (stateless).
Stateful data lives on NFS (survives VM rebuild).
