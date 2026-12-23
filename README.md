# agent-vm

A lightweight Fedora VM (from 2 GB disk and 1.5 GB RAM) where coding agents get full `sudo`, behind a small
firewall that keeps them out of your home network. It is for people who run agents such as Claude Code on
their own Linux computer and want them to install packages and run anything, without access to that computer
or to the router, NAS and other devices at home. The firewall runs on the host, not in the VM, so even root
inside the VM cannot switch it off.

## What the VM can reach

| From the VM | |
|---|---|
| Websites, package mirrors, HTTPS APIs (TCP 80 and 443) | allowed |
| DNS through the host, answered by [Quad9](https://quad9.net), with Google as backup; time sync (NTP) | allowed |
| Your router and other devices on the home network | blocked |
| Services on the host computer | blocked |
| Other VMs on the same network | blocked |
| Everything else on the internet: SSH on port 22, mail, other ports, ping, all IPv6 | blocked |

You can still connect from the host to the VM. Other devices cannot.

## What you need

- A Fedora computer (x86_64) with KVM. Built and tested on Fedora 45; other distributions are not supported.
- Memory: the example settings give the VM 4 GB. It has been tested with 1.5 GB, without graphical programs.
- Disk: about 2 GB after setup, a bit more with the graphics packages. It grows with use, up to 60 GB with the
  example settings. The download is 580 MB plus packages.
- `sudo` once, to install the firewall, the network and [OpenTofu](https://opentofu.org).

## Get started

Follow **[QUICKSTART.md](QUICKSTART.md)**: eight steps, mostly copy and paste. After that:

| To do this | Run on the host |
|---|---|
| Open the VM, then type `claude` | `./dev` |
| Clone a GitHub repo in the VM, with a key for only that repo | `./dev repo OWNER/REPO` |
| Open a web app from the VM at `http://localhost:8000` | `./dev port 8000` |
| Show a graphical program from the VM on your desktop | `./dev run PROGRAM` |
| Start over with a clean system; keeps only `~/projects` | `./dev rebuild` |

Claude Code is installed by default. For another agent, edit `tofu/setup/dev.sh`.

## What it does not protect against

- **Data can still leave.** The VM can reach every public web server, and DNS and NTP are possible ways out
  too. Only put code and credentials in the VM that you would trust the agent with.
- **Anything you log in to inside the VM** can be used by the agent, including your Claude login. Use
  keys and tokens limited to what it needs.
- **Forwarded windows are a way around the firewall.** `ssh -X` is the riskiest; see
  [Graphics](DEV-VM.md#graphics).
- **Shared folders and SPICE clipboard sharing** also bypass the firewall. They are off; leave them off.
- **Names in your host's `/etc/hosts`** can be looked up from the VM. Other DNS lookups go to Quad9 or
  Google, unencrypted, so your router's list of device names stays hidden.

For code you actively distrust, remove ports 80 and 443 and use a filtering proxy with a list of allowed sites.

## Changing things

- **VMs:** edit `tofu/terraform.tfvars`, then run `tofu apply` in `tofu/`. It shows the plan first.
  Removing a VM from the list deletes its system disk, but OpenTofu refuses to delete a projects disk.
- **DNS provider:** edit the two addresses in `host/restricted.xml`, shut down the VMs, then run
  `sudo ./setup-host.sh`. If Quad9 is blocked in your country, do this and put Google (`8.8.8.8`) first:
  the backup works without it, but every new lookup then waits about 5 seconds for Quad9.
- **Open ports:** edit the allowlist line in `host/vmfilter.nft`, then run `sudo ./setup-host.sh`.
- **An existing virt-manager VM:** set its network card to the network `restricted`, shut it down fully
  and start it again.
- **Uninstall:** remove the VMs ([how](DEV-VM.md#projects-disk)), then run `sudo ./setup-host.sh --remove`.

## Files

| Path | Purpose |
|---|---|
| [QUICKSTART.md](QUICKSTART.md) | Setup, step by step |
| [DEV-VM.md](DEV-VM.md) | The VM in detail: customising, GitHub keys, graphics, deleting it |
| [TESTING.md](TESTING.md) | What was tested, how to repeat it, pitfalls for contributors |
| `root-setup.sh` | The one `sudo` step: installs OpenTofu and waypipe, runs `setup-host.sh` |
| `setup-host.sh` | Installs, updates or removes the network and firewall |
| `host/` | The firewall rules, their systemd service and the libvirt network |
| `tofu/` | The VMs as OpenTofu code |
| `dev`, `dev-repo.sh` | The `dev` command and its GitHub key helper |
| `test/` | Firewall and reinstall tests |

## License

[MIT](LICENSE): use, change and share it freely; just keep the copyright notice.
