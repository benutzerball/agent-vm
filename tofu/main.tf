# VMs on the "restricted" network. The network and its firewall belong to ../setup-host.sh
# (needs root), so `tofu destroy` can never remove the firewall under a running VM.

resource "libvirt_pool" "vms" {
  name   = "restricted-vms"
  type   = "dir"
  target = { path = "/var/lib/libvirt/images/restricted-vms" }
}

resource "libvirt_volume" "base" {
  name   = "base.qcow2"
  pool   = libvirt_pool.vms.name
  target = { format = { type = "qcow2" } }
  create = { content = { url = abspath(var.image) } }
}

resource "libvirt_volume" "disk" {
  for_each = var.vms
  name     = "${each.key}.qcow2"
  pool     = libvirt_pool.vms.name
  capacity = each.value.disk_gib * 1024 * 1024 * 1024
  target   = { format = { type = "qcow2" } }
  backing_store = {
    path   = libvirt_volume.base.path
    format = { type = "qcow2" }
  }
}

# prevent_destroy: OpenTofu refuses any plan that would delete a projects disk.
resource "libvirt_volume" "projects" {
  for_each = { for k, v in var.vms : k => v if v.projects_gib > 0 }
  name     = "${each.key}-projects.qcow2"
  pool     = libvirt_pool.vms.name
  capacity = each.value.projects_gib * 1024 * 1024 * 1024
  target   = { format = { type = "qcow2" } }
  lifecycle { prevent_destroy = true }
}

# First-boot setup. No secrets here: this ends up in the state file and on the seed ISO.
resource "libvirt_cloudinit_disk" "seed" {
  for_each  = var.vms
  name      = "${each.key}-seed"
  meta_data = yamlencode({ instance-id = each.key, local-hostname = each.key })
  user_data = "#cloud-config\n${yamlencode({
    ssh_authorized_keys = [var.ssh_public_key]
    packages            = each.value.packages
    write_files = concat(
      each.value.projects_gib > 0 ? [{
        path = "/opt/vm-setup/projects-disk.sh", permissions = "0755", content = file("${path.module}/setup/projects-disk.sh")
      }] : [],
      each.value.setup != null ? [{
        path = "/opt/vm-setup/setup.sh", permissions = "0755", content = file("${path.module}/${each.value.setup}")
      }] : [],
    )
    runcmd = concat(
      each.value.projects_gib > 0 ? [["/opt/vm-setup/projects-disk.sh"]] : [],
      each.value.setup != null ? [["runuser", "-l", "fedora", "-c", "/opt/vm-setup/setup.sh"]] : [],
    )
  })}"
}

resource "libvirt_volume" "seed" {
  for_each = var.vms
  name     = "${each.key}-seed.iso"
  pool     = libvirt_pool.vms.name
  create   = { content = { url = libvirt_cloudinit_disk.seed[each.key].path } }
}

resource "libvirt_domain" "vm" {
  for_each    = var.vms
  name        = each.key
  type        = "kvm"
  memory      = each.value.memory_mib
  memory_unit = "MiB"
  vcpu        = each.value.vcpus
  autostart   = each.value.autostart
  running     = true

  # Shut down cleanly before a rebuild or removal. Without this the VM loses power and files
  # written in the last seconds are lost, including on the projects disk.
  destroy = { graceful = true, shutdown = { timeout = 90 } }

  os       = { type = "hvm", type_arch = "x86_64", type_machine = "q35", boot_devices = [{ dev = "hd" }] }
  cpu      = { mode = "host-passthrough" }
  features = { acpi = true }

  devices = {
    disks = concat([
      {
        source = { volume = { pool = libvirt_pool.vms.name, volume = libvirt_volume.disk[each.key].name } }
        driver = { name = "qemu", type = "qcow2" }
        target = { dev = "vda", bus = "virtio" }
      },
      {
        device    = "cdrom"
        read_only = true
        source    = { volume = { pool = libvirt_pool.vms.name, volume = libvirt_volume.seed[each.key].name } }
        target    = { dev = "sda", bus = "sata" }
      },
      ], each.value.projects_gib > 0 ? [{
        source = { volume = { pool = libvirt_pool.vms.name, volume = libvirt_volume.projects[each.key].name } }
        driver = { name = "qemu", type = "qcow2" }
        target = { dev = "vdb", bus = "virtio" }
        serial = "projects"
    }] : [])
    interfaces = [{
      model       = { type = "virtio" }
      source      = { network = { network = "restricted" } }
      wait_for_ip = { source = "lease", timeout = 120 }
    }]
    serials  = [{ target = { port = 0 } }]
    consoles = [{ target = { type = "serial", port = 0 } }]
    # Console for virt-manager. VNC without a guest agent, so no shared clipboard.
    graphics = [{ vnc = { auto_port = true, listen = "127.0.0.1" } }]
    videos   = [{ model = { type = "virtio" } }]
    rngs     = [{ model = "virtio", backend = { random = "/dev/urandom" } }]
  }
}

data "libvirt_domain_interface_addresses" "vm" {
  for_each = var.vms
  domain   = libvirt_domain.vm[each.key].name
  source   = "lease"
}

output "ips" {
  value = { for k, d in data.libvirt_domain_interface_addresses.vm : k => try(d.interfaces[0].addrs[0].addr, null) }
}
