# Headless dev VM

Fedora 45 Cloud VM on the `restricted` network for Claude Code over SSH, with game windows shown on
the host when needed. Status: built and tested with a temporary VM (2026-12-22). Not yet set up on
the user's real computer.

## Set up (on the VM host)

    sudo ./root-setup.sh
    cd tofu && ./get-image.sh && tofu init
    cp terraform.tfvars.example terraform.tfvars    # add your SSH public key
    tofu apply
    ../dev                                          # then run: claude

Optional: `ln -s "$PWD/../dev" ~/.local/bin/dev`

## Daily use

| Command | Does |
|---|---|
| `dev` | Opens or returns to the tmux session. Detach with Ctrl+B, D; Claude keeps running |
| `dev run ./game` | Runs a graphical program in the VM, window appears on the host |
| `dev port 8000` | Browser games: open `http://localhost:8000` on the host |
| `dev ssh [CMD]` | Plain SSH |
| `dev repo OWNER/REPO` | Clones a GitHub repo to `~/projects/REPO` with its own deploy key |
| `dev rebuild` | New system disk, about 1.5 minutes. Keeps `~/projects`, **wipes everything else** |

`dev` starts the VM if it is off and waits for first-boot setup to finish.

## Customising

- `packages` in `terraform.tfvars`: dnf packages. `tofu/setup/dev.sh`: your own install steps.
- Both run on first boot only; use `dev rebuild` to apply changes.
- No tokens or passwords there: they end up in the OpenTofu state and on the seed ISO.
- Only `~/projects` survives a rebuild. The Claude login is in the home folder, so log in again.
- Outbound port 22 is blocked. Clone over HTTPS, or use `dev repo`, which uses SSH on port 443.

## Sudo and passwords

- `fedora` has passwordless sudo, so agents can use root. This is the Fedora Cloud image's default
  (cloud-init writes `/etc/sudoers.d/90-cloud-init-users`); adding a `users:` list to `user_data` in
  `main.tf` can remove it. Checked by booting the image with only an SSH key (2026-12-22).
- `fedora` and `root` have locked passwords and SSH accepts keys only. The virt-manager console
  therefore has no login; if SSH breaks, use `dev rebuild`.
- On purpose: a password the agent knows protects nothing. The VM and the firewall on its host are the
  boundary, so never rely on limits set inside the guest, and do not share host folders into it.
- Anything the agent can log in with is readable by it, root or not. Use git tokens limited to the
  repos needed, with an expiry date, or `dev repo` keys. Do not forward your SSH agent.

## GitHub keys, one per repo

`dev repo OWNER/REPO` creates a key inside the VM, prints the public half and the GitHub page to add
it on, waits, then clones. Tick "Allow write access" there if the agent should push. Running it again
is safe: it keeps the key, and switches an existing HTTPS clone of that repo to it.

- Private keys never leave the VM. They are in `~/projects/.deploy-keys/OWNER/REPO`, without a
  passphrase, so they survive `dev rebuild`. Each clone's `core.sshCommand` points at its key.
- A key opens one repo, but every agent in the VM can read all keys in it. To keep agents apart, use
  separate VMs; a repo can have one key per VM (the key comment starts with the VM name).
- To revoke: delete the key on GitHub (Settings > Deploy keys), then the two files in the VM.
- Deploy keys do not expire and cannot open pull requests or use `gh`; that needs a token.
- GitHub's host key is pinned in `dev-repo.sh`. If GitHub ever changes it, compare with
  https://api.github.com/meta and update it there.

Tested in a VM on the restricted network (2026-12-22): GitHub answers on 443 and refuses an unknown
key; clone, rerun and push work against a stand-in for GitHub. With a real key added on
GitHub (2026-12-23): clone, push, deleting a branch, repairing an HTTPS clone by running it again, and
fetching with the same key after `dev rebuild` all work.

## Projects disk

Separate disk, formatted only when completely blank. `prevent_destroy` makes OpenTofu refuse to delete
it, so `tofu destroy` also fails while it exists. It is not a backup: push to git.

To delete it on purpose:

    cd tofu
    tofu destroy -target='libvirt_domain.vm["dev"]'
    virsh -c qemu:///system vol-delete --pool restricted-vms dev-projects.qcow2
    tofu state rm 'libvirt_volume.projects["dev"]'

Then remove `dev` from `terraform.tfvars` and run `tofu apply`.

## Graphics

- waypipe needs a Wayland desktop on the host and carries no sound.
- A forwarded window can read the host clipboard while focused.
- Rendering is on the VM's CPU. Fine for 2D and light 3D; for heavy 3D run the build on the host.

## Test results (1.5 GB, 2 vCPU nested VM)

- First boot: about 65 s including Claude Code 2.1.355, all through the restricted firewall
- tmux session survives a killed connection
- 2D pygame window over waypipe: about 100 fps. Trivial OpenGL (clear screen, llvmpipe): 766 fps;
  a real 3D game will be far slower
- Rebuild: files written just before it are intact, the rest is wiped
- Firewall: same blocks as before. NTP was blocked by outdated live rules; it works since they were
  updated on 2026-12-23. After pulling changes to `host/`, rerun `sudo ./setup-host.sh`

Second run (2026-12-23), new VM made with `tofu apply`:

- Passwordless sudo works for `fedora` over plain SSH and inside tmux, where the agent runs;
  installing a package with `sudo dnf` works too
- `dev rebuild`: about 70 s until first-boot setup is done; projects and keys intact, home folder wiped
- `dev port` works; a service listening on the VM host is not reachable from the VM

- Logging in to Claude in the VM works without a browser there: `claude auth login` prints a link to
  open on any device, then asks for the code. Claude in the VM ran `sudo id` as root

Not tested: keyboard/mouse input to a forwarded game (skipped for now at the user's request).

## Pitfalls found (for the next agent)

- Keep the `destroy` block in `main.tf`. Without a clean shutdown a rebuild cut the power and left
  a just-written file on the projects disk empty. The provider marks it experimental.
- Keep `waypipe --no-gpu`. Without it waypipe fails in the VM on missing Vulkan.
- The Cloud image lacks Wayland client libraries; they are in the example package list.
- `cloud-init status --wait` can hang if started very early; `dev` checks `boot-finished` instead.
