.PHONY: deploy destroy

deploy:
	# Provision the infrastructure
	cd terraform/environments/production && terraform init && terraform apply -auto-approve
	# Let Ansible handle the SSH connection polling automatically
	cd ansible && ansible-playbook playbooks/site.yml

deploy-no-auto-approve:
	# Provision the infrastructure
	cd terraform/environments/production && terraform init && terraform apply
	# Let Ansible handle the SSH connection polling automatically
	cd ansible && ansible-playbook playbooks/site.yml

destroy:
	# Tear down the infrastructure
	cd terraform/environments/production && terraform destroy