# Restricted VM network (Fedora + KVM)

VMs on the libvirt network `restricted` can reach public servers on TCP 80/443 and NTP (UDP 123), and use the
host's DNS. Everything else they start is dropped, including LAN and VM-host access. The rules run
on the VM host, so root inside the guest cannot remove them.

## Files

| Path | Purpose |
|---|---|
| `root-setup.sh` | One sudo run: OpenTofu, waypipe and `setup-host.sh`; optional `--libvirt-group` |
| `setup-host.sh` | Installs or updates everything on the VM host; `--remove` undoes it |
| `host/restricted.xml` | libvirt NAT network, 192.168.150.0/24, bridge `virbr-restr` |
| `host/vmfilter.nft` | The firewall; edit the allowlist line to open ports |
| `host/vmfilter.service` | Loads the firewall at boot, before libvirt's networks |
| `tofu/` | VMs as code (OpenTofu, dmacvicar/libvirt provider) |
| `DEV-VM.md` | The headless dev VM: use, rebuilds, graphics, test results |
| `dev` | Host command for the dev VM: chat, game windows, ports, rebuild |
| `dev-repo.sh` | Runs inside the VM for `dev repo`: per-repo GitHub deploy keys |
| `test/nested-test.sh` | A/B test with nested VMs; no root, no change to host networking |
| `test/reinstall-test.sh` | sudo; removes and reinstalls network + firewall, checks both, updates old rules |
| `test/guest-check.sh` | Checks to run inside any guest |

## Use

Run on the VM host, not inside the VM to be restricted.

1. Once: `sudo ./root-setup.sh` (network, firewall, OpenTofu)
2. Once: `cd tofu && ./get-image.sh && tofu init` (Fedora 45 cloud image, checksum verified)
3. `cp terraform.tfvars.example terraform.tfvars`, then set your SSH public key and VM list
4. `tofu apply` prints each VM's IP; log in with `ssh fedora@<ip>`, or `../dev` for the dev VM

Add or remove VMs by editing `vms` and running `tofu apply` again; it shows the plan first.
Removing a VM from the list deletes its system disk; if it has a projects disk, OpenTofu refuses
(see `DEV-VM.md`). `tofu destroy` removes all VMs in the list but
leaves the network and firewall. The VMs show up in virt-manager as usual.

For an existing virt-manager VM: set its NIC to network `restricted`, fully shut down, start.

A separate systemd unit is used because stopping or reloading Fedora's `nftables.service` can
flush other rules, including firewalld's.

## Test results (2026-12-22)

`test/nested-test.sh <cirros-0.6.3-x86_64-disk.img>` (image from download.cirros-cloud.net), 19/19 pass, ~75 s:

| Check | Unfiltered | Filtered |
|---|---|---|
| DNS via host, NTP, web 80, web 443 | open | open |
| SSH 22, SMTP 587, DoT 853, 8080 to internet | open | blocked |
| External DNS (UDP and TCP), ping | open | blocked |
| Home router :80, upstream VM host :53, simulated LAN peer | open | blocked |
| Service on VM host (both its addresses), ping host | open | blocked |
| New connection VM host -> VM :22 | open | open |
| New connection LAN peer -> VM :22 | open | blocked |

The test uses the real `vmfilter.nft` and KVM guests, but a network namespace plays the VM host,
with plain nftables NAT and dnsmasq standing in for libvirt. Separately, real libvirt accepted and
started `restricted.xml`.

### Real libvirt + firewalld (2026-12-22)

After `root-setup.sh`, two Fedora 45 VMs were created with `tofu apply` (52 s) and
`test/guest-check.sh` was run in both. Same results as the Filtered column (the simulated LAN
peer was not repeated), plus:

- VM to VM, SSH and ping: blocked, while the host could reach SSH on both
- `dnf` metadata queries work from inside a VM
- a second `tofu plan` reports no changes

That run predates the NTP rule; see the next section.

### Boot and existing VMs (2026-12-23)

- After a restart of the VM host, `vmfilter.service` loaded the rules about 3 minutes before libvirt
  created `virbr-restr`; the filter was working in a VM started afterwards.
- An existing VM moved from an ordinary NAT network to `restricted` (NIC changed, full shutdown,
  start): everything in `guest-check.sh` was open before; only web and DNS were open after.
- `sudo ./test/reinstall-test.sh`: `setup-host.sh --remove` leaves nothing behind, and installing again
  works. That run reported "network active" and "network autostarts" as failed. Both were fine; the
  check itself was wrong (`virsh | grep -q` with `pipefail`) and is fixed. The fixed checks pass when
  run without root; the whole script has not been rerun since.
- After that reinstall NTP works from a VM (chrony synchronised) and the other blocks still hold.

## Limits

- 443 is open to every public server, so data can still leave. To contain untrusted code, remove
  80/443 and use a filtering proxy with a domain allowlist.
- DNS can carry data out, and the host resolver may reveal LAN hostnames.
- Shared folders and SPICE clipboard bypass the network entirely; leave them off.
- NTP is allowed to any public server on UDP 123, another small path data could leave by.

## Notes for the next agent

- sudo needs a password here; put root steps in a script for the user. The user is in group
  `libvirt`, so `virsh -c qemu:///system` works without prompts.
- The rig needs pasta's `-T none -U none`, otherwise it mirrors host port 53 and dnsmasq fails.
- CirrOS needs JSON meta-data.
- This VM has 4 GB RAM; two 768 MB test VMs already push it into swap.
