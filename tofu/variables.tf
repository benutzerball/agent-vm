variable "libvirt_uri" {
  type    = string
  default = "qemu:///system"
}

variable "image" {
  description = "Base cloud image (qcow2), fetched by get-image.sh"
  type        = string
  default     = "images/fedora.qcow2"
}

variable "ssh_public_key" {
  description = "Public key text allowed to log in as user 'fedora'"
  type        = string
}

variable "vms" {
  description = "VMs to create on the restricted network, keyed by name"
  type = map(object({
    memory_mib = optional(number, 2048)
    vcpus      = optional(number, 2)
    disk_gib   = optional(number, 20)
    autostart  = optional(bool, false)
  }))
}
