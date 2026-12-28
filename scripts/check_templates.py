"""Renders every template with the inventory's variables and checks that the result is valid. Needs jinja2 and pyyaml."""
import pathlib
import sys

import jinja2
import yaml

ANSIBLE = pathlib.Path(__file__).resolve().parent.parent / "ansible"
GROUP = ANSIBLE / "inventories/production/group_vars"


def load(path):
    return yaml.safe_load(path.read_text(encoding="utf-8")) or {}


shared = load(GROUP / "all.yml")
ROLES = {
    "docker-stack": {**shared, **load(GROUP / "docker_nodes/main.yml"), **load(GROUP / "docker_nodes/secrets.yml.example")},
    "monitoring-stack": {**load(ANSIBLE / "roles/monitoring-stack/defaults/main.yml"), **shared, **load(GROUP / "monitoring_nodes.yml")},
}
SERVICES = {"docker-stack": "docker_stack_services", "monitoring-stack": "monitoring_services"}

env = jinja2.Environment(undefined=jinja2.StrictUndefined, trim_blocks=True, keep_trailing_newline=True)
env.filters["quote"] = lambda s: "'" + str(s) + "'"
bad = count = 0
for role, variables in ROLES.items():
    folder = ANSIBLE / "roles" / role / "templates"
    missing = [s for s in variables[SERVICES[role]] if not (folder / s / "docker-compose.yml.j2").exists()]
    for name in missing:
        bad += 1
        print(f"FAIL {role}: no compose template for {name}")
    for path in sorted(folder.rglob("*.j2")):
        count += 1
        try:
            text = env.from_string(path.read_text(encoding="utf-8")).render(variables)
            if ".y" in path.name:
                data = yaml.safe_load(text)
                assert isinstance(data, dict), "not a mapping"
                assert path.name != "docker-compose.yml.j2" or data["services"], "no services"
        except Exception as e:
            bad += 1
            print(f"FAIL {path.relative_to(ANSIBLE)}: {e}")
print(f"{count} templates, {bad} problems")
sys.exit(1 if bad else 0)
