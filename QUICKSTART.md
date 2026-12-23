# Quick start

For a Fedora computer with KVM. Run everything on that computer, from the `VM-setup` folder.
The example VM uses 4 GB of memory and up to 60 GB of disk; change that in `tofu/terraform.tfvars`.

## Set up, once

**1. Get the files** (private repo, so your GitHub SSH key must be set up)

    git clone git@github.com:benutzerball/VM-setup.git && cd VM-setup

**2. Check that KVM works.** This should print a list of VMs, even if it is empty

    sudo virsh -c qemu:///system list --all

If `virsh` is missing: `sudo dnf install @virtualization`, restart the computer, try again.

**3. Install the network, firewall and tools**, then log out and in again

    sudo ./root-setup.sh --libvirt-group

`--libvirt-group` lets your user manage VMs without a password. That also means any program running
as you could become root. Without it you get password prompts instead; that way is not tested.

**4. Make an SSH key**, if you don't have this one yet

    [ -f ~/.ssh/id_ed25519 ] || ssh-keygen -t ed25519

**5. Put your key in the settings**

    sed "s|ssh-ed25519 AAAA.*host|$(cat ~/.ssh/id_ed25519.pub)|" tofu/terraform.tfvars.example > tofu/terraform.tfvars

**6. Create the VM** (downloads about 600 MB; answer `yes`)

    (cd tofu && ./get-image.sh && tofu init && tofu apply)

**7. Open the VM.** The first time, this waits a minute or so until setup is finished

    ./dev

**8. Log in to Claude**, inside the VM. Open the link on any device, then paste the code back

    claude auth login

If the link is hard to copy, leave with Ctrl+B, then D, and run `./dev ssh -t claude auth login`.

## Every day

| To do this | Run |
|---|---|
| Open the VM, then type `claude` | `./dev` |
| Leave it running in the background | Ctrl+B, then D |
| Clone a GitHub repo in the VM | `./dev repo OWNER/REPO` |
| Shut down | `virsh -c qemu:///system shutdown dev` |
| Start over; keeps only `~/projects` | `./dev rebuild` |

## Check that it works

Sudo in the VM, should print `root`:

    ./dev ssh sudo id -un

Firewall. Only `dns-via-host`, `ntp-123`, `web-80` and `web-443` should be `open`:

    ./dev ssh sh -s < test/guest-check.sh

More: `README.md` (network and firewall), `DEV-VM.md` (the VM, deleting it, game windows).
