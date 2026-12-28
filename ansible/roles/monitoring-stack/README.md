# monitoring-stack Ansible Role

Idempotent configuration for **mon-stack01** — the homelab observability node.

## Services managed by this role

| Service | Purpose |
|---------|---------|
| Prometheus | Metrics database and scrape engine |
| Grafana | Dashboards and visualization |
| Telegraf | Host/container metrics collector |
| nut-exporter | UPS metrics (Network UPS Tools) |
| node-exporter | Linux host metrics |
| Loki | Log store |
| Promtail | Ships this machine's journal to Loki |

## Role task flow

```
01-nas-mount.yml      → NFS mount for persistent config/data
02-docker-install.yml → Docker Engine
03-deploy-configs.yml → Prometheus targets and rules, Telegraf, Loki, Promtail
04-deploy-containers.yml → Render compose templates + docker compose up
```

## Usage

```bash
cd ansible
ansible-playbook playbooks/mon-stack.yml
```

## Data persistence

```
/opt/docker/mon-stack01/
├── prometheus/data/
├── prometheus/config/
├── grafana/
├── loki/
└── telegraf/
```

Compose files live on the OS disk at `/opt/stacks/<service>/` (stateless).
Stateful data lives on NFS (survives VM rebuild).
