.PHONY: test deploy deploy-no-auto-approve destroy

test:
	cd terraform/environments/production && terraform init && terraform plan
	cd ansible && ansible-playbook playbooks/site.yml --check --diff

deploy:
	cd terraform/environments/production && terraform init && terraform apply -auto-approve
	cd ansible && ansible-playbook playbooks/site.yml

deploy-no-auto-approve:
	cd terraform/environments/production && terraform init && terraform apply
	cd ansible && ansible-playbook playbooks/site.yml

destroy:
	# Tear down the infrastructure
	cd terraform/environments/production && terraform destroy