# terraform/modules/proxmox_vm/main.tf

terraform {
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.60.0"
    }
  }
}

resource "proxmox_virtual_environment_vm" "this" {
  name      = var.vm_name
  node_name = var.target_node
  vm_id     = var.vmid != 0 ? var.vmid : null
  started   = true

  clone {
    vm_id = var.clone_template_id
    full  = true
  }

  # 1. Essential for Ansible to find the IP via Proxmox API
  agent {
    enabled = true
  }

  cpu {
    cores = var.cores
    type = var.cpu
  }

  memory {
    dedicated = var.memory
  }

  # 2. Attach to the default Proxmox bridge
  network_device {
    bridge = var.bridge_name
  }

  # 3. OS Disk (scsi0) - Cloned from template and resized
  disk {
    datastore_id = var.storage_pool
    interface    = "scsi0"
    size         = var.os_disk_size
    ssd          = true
    discard      = "on"
    iothread     = true
  }

  # 4. Optional Data Disk (scsi1) - Only created if data_disk_size > 0
  dynamic "disk" {
    for_each = var.data_disk_size > 0 ? [1] : []
    content {
      datastore_id = var.storage_pool
      interface    = "scsi1"
      size         = var.data_disk_size
      ssd          = false
      discard      = "on"
      iothread     = true
    }
  }

  initialization {
    ip_config {
      ipv4 {
        address = var.ip_address
        gateway = var.gateway
      }
    }
    user_account {
      username = var.os_user
      keys     = [var.ssh_public_key]
    }
  }
}