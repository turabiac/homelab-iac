# terraform/environments/production/main.tf

module "docker_node" {
  source            = "../../modules/proxmox_vm" 
  
  target_node       = "pve01" # Proxmox node to deploy the VM to
  vm_name           = "svc-docker01"
  os_user           = "svc-infra"
  vmid              = 200
  clone_template_id = 9000
  cpu               = "host"      # Use host CPU type for better performance
  cores             = 2
  memory            = 2048
  bridge_name      = "vmbr0"     # Proxmox bridge for network connectivity
  ip_address        = "192.168.8.20/24"
  gateway           = "192.168.8.1"
  ssh_public_key    = var.ssh_public_key
  
  # --- New Storage Parameters ---
  storage_pool      = "local-lvm" # Proxmox storage pool for VM disks
  os_disk_size      = 32          # OS Disk for the VM (in GB)
  data_disk_size    = 0          # Secondary Data Disk for Docker volumes (set to 0 to skip creation)
}

module "mon_stack_node" {
  source            = "../../modules/proxmox_vm"

  target_node       = "pve01"
  vm_name           = "mon-stack01"
  os_user           = "svc-infra"
  vmid              = 300          # pick unused VMID — check Proxmox UI
  clone_template_id = 9000
  cpu               = "host"
  cores             = 4            # monitoring needs more RAM/CPU than docker01
  memory            = 4096
  bridge_name       = "vmbr0"
  ip_address        = "192.168.8.40/24"   # use your real IP
  gateway           = "192.168.8.1"
  ssh_public_key    = var.ssh_public_key    # move key to variable, not inline
  storage_pool      = "local-lvm"
  os_disk_size      = 32
  data_disk_size    = 0           # optional: local TSDB if not on NFS
}