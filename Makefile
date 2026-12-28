.PHONY: test deploy deploy-no-auto-approve deploy-mon-stack destroy

test:
	cd terraform/environments/production && terraform init && terraform plan
	cd ansible && ansible-playbook playbooks/site.yml --check --diff

deploy:
	cd terraform/environments/production && terraform init && terraform apply -auto-approve
	cd ansible && ansible-playbook playbooks/site.yml

deploy-no-auto-approve:
	cd terraform/environments/production && terraform init && terraform apply
	cd ansible && ansible-playbook playbooks/site.yml

deploy-mon-stack:
	cd terraform/environments/production && terraform init && terraform apply -auto-approve
	cd ansible && ansible-playbook playbooks/mon-stack.yml

deploy-mon-stack-no-auto-approve:
	cd terraform/environments/production && terraform init && terraform apply
	cd ansible && ansible-playbook playbooks/mon-stack.yml

destroy:
	# Tear down the infrastructure
	cd terraform/environments/production && terraform destroy

bundle-context:
	@echo "Bundling codebase into XML format for LLM audit..."
	@find . -type f \( -name "*.tf" -o -name "*.yml" -o -name "*.j2" -o -name "*.cfg" -o -name "Makefile" \) \
		! -path "*/.*" \
		! -name "*.tfstate*" ! -name "*secrets*" \
		-exec sh -c 'for f; do echo "\n<file path=\"$$f\">"; cat "$$f"; echo "</file>"; done' _ {} + > codebase_audit.xml
	@echo "Done! File created: codebase_audit.xml"
