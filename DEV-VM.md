# Plan: headless dev VM

Status: **agreed direction, not built yet.** Goal: chat with Claude Code over SSH in a VM on the
`restricted` network, with graphics only when needed (e.g. testing a game by hand).

## Decisions

- New headless Fedora VM made with `tofu/`, on the user's real computer. The current GNOME VM stays
  as a fallback until the new one is proven.
- No desktop in the VM. In the current VM, GNOME, its terminal and the software updater hold over
  500 MB of 3.8 GB RAM, with more swapped out.
- Everything goes over SSH from host to VM, so no extra firewall ports are needed.
- Git from inside the VM uses HTTPS, because outbound port 22 is blocked.

## Chat

    ssh -t fedora@<vm-ip> tmux new -A -s main

Creates the tmux session or reconnects to it; Claude keeps running when the connection drops.

## Graphics

| Game | How to view it |
|---|---|
| Browser game | `ssh -L 8000:localhost:8000 fedora@<vm-ip>`, open `http://localhost:8000` on the host |
| 2D or light desktop game | `waypipe ssh fedora@<vm-ip> ./game` shows only that window |
| Heavy 3D | Run the build on the host, or add 3D acceleration to the VM. Both weaken isolation |

waypipe is needed on both sides, needs a Wayland desktop on the host, and carries no sound.
A forwarded window can read the host clipboard while it is focused.
None of the graphics options have been tested yet.

## To build

- [ ] Extend `tofu/` with first-boot setup through cloud-init: `tmux`, `git`, `waypipe`, Claude Code
- [ ] Size for this VM: 4 GB RAM, 30 GB disk (both adjustable)
- [ ] `dev` shortcut on the host for the SSH command above
- [ ] Test the first-boot setup behind the restricted firewall
- [ ] User: log in to Claude in the new VM, copy projects over

cloud-init runs on first boot only. Changing the setup script affects new VMs, not existing ones.
Do not put tokens or passwords in it: they end up in the OpenTofu state and the seed ISO.

## Open question

What kind of games: browser, 2D or 3D? This decides whether waypipe is enough.
