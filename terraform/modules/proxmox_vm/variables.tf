# terraform/modules/proxmox_vm/variables.tf

variable "vm_name" {
  type        = string
  description = "Name of the Virtual Machine"
}

variable "target_node" {
  type        = string
  description = "Proxmox node to deploy the VM to"
  default     = "pve" # Proxmox node name, change if you have multiple nodes
}

variable "vmid" {
  type        = number
  description = "The ID of the VM in Proxmox (e.g. 100). Leave 0 to auto-generate."
  default     = 0
}

variable "clone_template_id" {
  type        = number
  description = "The ID of the Cloud-Init template to clone from (e.g. 9000)"
}

variable "cpu" {
  type        = string
  description = "CPU configuration for the VM"
  default     = "host" # Use host CPU type for better performance
}

variable "cores" {
  type        = number
  description = "Number of CPU cores"
  default     = 2
}

variable "memory" {
  type        = number
  description = "Amount of RAM in Megabytes"
  default     = 2048
}

variable "ip_address" {
  type        = string
  description = "Static IP address with CIDR (e.g. 192.168.1.50/24)"
}

variable "gateway" {
  type        = string
  description = "Default gateway (e.g. 192.168.1.1)"
}

variable "bridge_name" {
  type        = string
  description = "Name of the network bridge (e.g. vmbr0)"
}

variable "ssh_public_key" {
  type        = string
  description = "Public SSH key to inject via Cloud-Init"
}

# --- Storage Settings ---

variable "storage_pool" {
  type        = string
  description = "The name of the Proxmox storage pool (e.g., local-lvm, local-zfs)"
  default     = "local-lvm" 
}

variable "os_disk_size" {
  type        = number
  description = "Size of the OS disk in Gigabytes"
  default     = 24
}

variable "data_disk_size" {
  type        = number
  description = "Size of the secondary data disk in Gigabytes (0 means no data disk)"
  default     = 0
}

variable "os_user" {
  type        = string
  description = "Default OS user created by Cloud-Init"
  default     = "ubuntu" # Fallback value if not specified
}