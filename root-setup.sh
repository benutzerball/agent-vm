#!/bin/bash
# Everything that needs root, in one go. Read it, then run:
#   sudo ./root-setup.sh                   install OpenTofu + waypipe, set up the restricted network + firewall
#   sudo ./root-setup.sh --libvirt-group   same, and let your user manage VMs without password prompts
#
# --libvirt-group is optional: members of "libvirt" can effectively become root on this machine,
# and so can anything running as your user, including coding agents. Fine for a throwaway VM,
# think twice on your real host. Undo: sudo gpasswd -d <user> libvirt
set -euo pipefail
cd "$(dirname "$0")"
group=0
case "${1:-}" in
  '') ;;
  --libvirt-group) group=1 ;;
  *) echo "usage: sudo $0 [--libvirt-group]" >&2; exit 2 ;;
esac
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
user=${SUDO_USER:-}
[ -n "$user" ] && [ "$user" != root ] || { echo "run via sudo from your normal user" >&2; exit 1; }

echo "== 1/3 OpenTofu, and waypipe for showing VM windows here"
pkgs=()
command -v tofu >/dev/null || pkgs+=(opentofu)
command -v waypipe >/dev/null || pkgs+=(waypipe)
if [ ${#pkgs[@]} = 0 ]; then echo "already installed"; else dnf install "${pkgs[@]}"; fi

echo "== 2/3 restricted network and firewall"
./setup-host.sh

echo "== 3/3 libvirt access"
if [ $group = 1 ]; then usermod -aG libvirt "$user"; echo "$user added to group libvirt"
else echo "skipped (libvirt will keep asking for your password)"; fi

# State that only root can read, saved so it can be checked without sudo
{ date; systemctl is-enabled vmfilter.service; systemctl is-active vmfilter.service firewalld.service || true
  virsh -c qemu:///system net-list --all; nft list ruleset; } | sudo -u "$user" tee setup-state.log >/dev/null
echo "done. State saved to $PWD/setup-state.log"
