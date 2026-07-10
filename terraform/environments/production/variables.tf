# environments/production/variables.tf

variable "proxmox_api_url" {
  type        = string
  description = "Proxmox API endpoint URL (e.g., https://x.x.x.x:8006/)"
}

variable "proxmox_api_token" {
  type        = string
  description = "Proxmox API token in format: user@realm!tokenid=uuid"
  sensitive   = true
}