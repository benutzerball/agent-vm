# The dev VM

A Fedora 45 Cloud VM without a desktop, used over SSH. Windows of graphical programs can be shown on the
host. To set it up, follow [QUICKSTART.md](QUICKSTART.md).

To run `dev` from any folder: `ln -s "$PWD/dev" ~/.local/bin/dev`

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
  `main.tf` can remove it.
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

Rendering is on the VM's CPU. That is fine for 2D and light 3D; for heavy 3D run the build on the host.

**Wayland, with waypipe (preferred).** `dev run PROGRAM`. Needs a Wayland desktop on the host and the graphics
packages from `terraform.tfvars.example` in the VM. No sound. A forwarded window can read the host clipboard
while focused.

**X11, with SSH.** For programs that only support X11. Install `xauth` in the VM once, then start the
program from a terminal on the host:

    ./dev ssh sudo dnf install -y xorg-x11-xauth xeyes
    ./dev ssh -X xeyes

`xeyes` is only a test program. To keep `xauth` after a rebuild, add `xorg-x11-xauth` to `packages`.

Use `-X` only with programs you trust, and close them when done. On Fedora it gives the VM full access to the
host's X11 display while connected: anything in the VM, including an agent, may read what you type in other
X11 windows, take pictures of them or send them input. The firewall does not see this traffic.
