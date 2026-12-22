# Restricted VM network (Fedora + KVM)

VMs on the libvirt network `restricted` can reach public servers on TCP 80/443 and use the
host's DNS. Everything else they start is dropped, including LAN and VM-host access. The rules run
on the VM host, so root inside the guest cannot remove them.

## Files

| Path | Purpose |
|---|---|
| `root-setup.sh` | One sudo run: OpenTofu + `setup-host.sh`; optional `--libvirt-group` |
| `setup-host.sh` | Installs or updates everything on the VM host; `--remove` undoes it |
| `host/restricted.xml` | libvirt NAT network, 192.168.150.0/24, bridge `virbr-restr` |
| `host/vmfilter.nft` | The firewall; edit the allowlist line to open ports |
| `host/vmfilter.service` | Loads the firewall at boot, before libvirt's networks |
| `test/nested-test.sh` | A/B test with nested VMs; no root, no change to host networking |
| `test/guest-check.sh` | Checks to run inside any guest |

## Use

On the VM host (not inside the VM to be restricted):

    sudo ./setup-host.sh

In virt-manager, set the VM's NIC to network `restricted`, then fully shut it down and start it.

A separate systemd unit is used because stopping or reloading Fedora's `nftables.service` can
flush other rules, including firewalld's.

## Test results (2026-12-22)

`test/nested-test.sh <cirros-0.6.3-x86_64-disk.img>` (image from download.cirros-cloud.net), 18/18 pass, ~75 s:

| Check | Unfiltered | Filtered |
|---|---|---|
| DNS via host, web 80, web 443 | open | open |
| SSH 22, SMTP 587, DoT 853, 8080 to internet | open | blocked |
| External DNS (UDP and TCP), ping | open | blocked |
| Home router :80, upstream VM host :53, simulated LAN peer | open | blocked |
| Service on VM host (both its addresses), ping host | open | blocked |
| New connection VM host -> VM :22 | open | open |
| New connection LAN peer -> VM :22 | open | blocked |

The test uses the real `vmfilter.nft` and KVM guests, but a network namespace plays the VM host,
with plain nftables NAT and dnsmasq standing in for libvirt. Separately, real libvirt accepted and
started `restricted.xml`.

Not tested yet:
- `setup-host.sh` end to end (needs sudo), including boot order and coexistence with firewalld
- VM-to-VM isolation (`<port isolated='yes'/>`)

## Limits

- 443 is open to every public server, so data can still leave. To contain untrusted code, remove
  80/443 and use a filtering proxy with a domain allowlist.
- DNS can carry data out, and the host resolver may reveal LAN hostnames.
- Shared folders and SPICE clipboard bypass the network entirely; leave them off.

## Notes for the next agent

- sudo needs a password here. `virsh -c qemu:///system` raises a polkit prompt for the user; ask first.
- The rig needs pasta's `-T none -U none`, otherwise it mirrors host port 53 and dnsmasq fails.
- CirrOS needs JSON meta-data.
- Next step: VM definitions as code. Proposed: OpenTofu with the dmacvicar/libvirt provider
  (0.9.x). Not installed; needs the user's approval.
