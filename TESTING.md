# Testing

For contributors. All results are from Fedora 45, 2026-12-22 and 2026-12-23.

| Test | What it does |
|---|---|
| `./dev ssh sh -s < test/guest-check.sh` | Checks from inside a VM what is open and blocked |
| `test/nested-test.sh <cirros-0.6.3-x86_64-disk.img>` | Compares VMs with and without the firewall. No root, host network untouched. Image from download.cirros-cloud.net |
| `sudo ./test/reinstall-test.sh` | Removes and reinstalls network and firewall, checks both. Shut down VMs on the network first |

## Firewall

`nested-test.sh`, 19/19 pass, about 75 s:

| Check | Unfiltered | Filtered |
|---|---|---|
| DNS via host, NTP, web 80, web 443 | open | open |
| SSH 22, SMTP 587, DoT 853, 8080 to internet | open | blocked |
| External DNS (UDP and TCP), ping | open | blocked |
| Home router :80, upstream VM host :53, simulated LAN peer | open | blocked |
| Service on VM host (both its addresses), ping host | open | blocked |
| New connection VM host -> VM :22 | open | open |
| New connection LAN peer -> VM :22 | open | blocked |

It uses the real `vmfilter.nft` and KVM guests, but a network namespace plays the VM host, with plain
nftables NAT and dnsmasq standing in for libvirt.

With real libvirt and firewalld, two VMs made with `tofu apply`:

- `guest-check.sh` gives the same results in both (the LAN peer was not repeated). NTP was blocked by
  outdated live rules at first, and works since they were updated.
- VM to VM, SSH and ping: blocked, while the host could reach SSH on both.
- After a restart of the host, the firewall was loaded before libvirt created the network.
- An existing VM moved from an ordinary NAT network to `restricted`: everything was open before, only
  web and DNS after.
- `reinstall-test.sh`: all 13 checks pass; `--remove` leaves nothing behind.
- DNS goes to Quad9: from a VM, `on.quad9.net` gives 216.21.3.77 (other resolvers give another address),
  Quad9's test domain `isitblocked.org` is refused, and names of devices on the home network are not found.
- DNS backup: with Quad9 up, 40 of 40 lookups went to Quad9 and none to Google. With an unreachable address in
  its place, lookups from a VM were answered by Google after 5.3 s each; repeated names come from the cache.
- Upgrading with `setup-host.sh` from the version without Quad9: refuses while a VM is attached and leaves the
  network running, works once none is, and a second run does not restart the network.
- The upgrade and the 13-check run were done in a Fedora VM with its own libvirt, on another subnet and
  without firewalld.

## Dev VM

- `QUICKSTART.md` was followed on a real computer and worked as written (2026-12-23).
- X11 forwarding works: `xeyes` in the VM showed its window on that computer once `xauth` was installed.
- `dnf`, passwordless sudo (plain SSH and inside tmux) and logging in to Claude without a browser work.
  Claude in the VM ran `sudo id` as root.
- `dev rebuild`: about 70 s. Projects and keys intact, home folder wiped.
- `dev repo` with a real GitHub deploy key: clone, push, deleting a branch, repairing an HTTPS clone, and
  fetching after a rebuild.
- tmux survives a killed connection. `dev port` works.
- 2D pygame window over waypipe: about 100 fps. Trivial OpenGL (clear screen, llvmpipe): 766 fps; a real
  3D game will be far slower.
- Size with only `tmux`, `git` and Claude Code: 579 MB base image plus 1.4 GB system disk, 1.5 GB memory.

Not tested: keyboard and mouse in a forwarded game, and setup without `--libvirt-group`.

## Pitfalls

- Keep the `destroy` block in `main.tf`. Without a clean shutdown a rebuild cut the power and left a
  just-written file on the projects disk empty. The provider marks it experimental.
- Keep `waypipe --no-gpu`. Without it waypipe fails in the VM on missing Vulkan.
- The Cloud image lacks Wayland client libraries; they are in the example package list.
- `cloud-init status --wait` can hang if started very early; `dev` checks `boot-finished` instead.
- Keep it at two DNS servers in `restricted.xml`. libvirt makes dnsmasq try them strictly in order, one per
  client retry. With two unreachable servers before Google, lookups failed after 10 s without reaching it.
- The firewall has its own systemd unit because stopping or reloading Fedora's `nftables.service` can
  flush other rules, including firewalld's.
- `nested-test.sh` needs pasta's `-T none -U none`, otherwise it mirrors host port 53 and dnsmasq fails.
  CirrOS needs JSON meta-data.
- Do not use `cmd | grep -q` with `pipefail`; see the comment in `setup-host.sh`.
