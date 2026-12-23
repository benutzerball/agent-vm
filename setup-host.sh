#!/bin/bash
# Installs the restricted VM network + firewall on a Fedora KVM host. Safe to re-run.
# Usage: sudo ./setup-host.sh            install or update
#        sudo ./setup-host.sh --remove   undo (shut down VMs on the network first)
set -euo pipefail
cd "$(dirname "$0")/host"
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
for t in nft virsh systemctl; do command -v $t >/dev/null || { echo "missing: $t" >&2; exit 1; }; done
v() { virsh -c qemu:///system "$@"; }
exists() { v net-info restricted >/dev/null 2>&1; }
# no "| grep -q": it stops reading early, virsh then dies of SIGPIPE and pipefail reports failure
active() { grep -qx restricted <<<"$(v net-list --name)"; }

if [ "${1:-}" = --remove ]; then
  # network goes first, so no VM is ever left on it without the firewall
  if exists; then
    if active; then
      [ -z "$(ls /sys/class/net/virbr-restr/brif 2>/dev/null)" ] || { echo "VMs still attached; shut them down first" >&2; exit 1; }
      v net-destroy restricted
    fi
    v net-undefine restricted
  fi
  systemctl disable --now vmfilter.service 2>/dev/null || true
  nft delete table inet vmfilter 2>/dev/null || true
  rm -f /etc/systemd/system/vmfilter.service /etc/nftables/vmfilter.nft
  systemctl daemon-reload; echo removed; exit 0
fi

if ! exists && [ -n "$(ip -4 route show 192.168.150.0/24)" ]; then
  echo "192.168.150.0/24 is already in use here; change it in host/restricted.xml" >&2; exit 1
fi
nft -c -f vmfilter.nft            # syntax check before touching anything
install -D -m 644 vmfilter.nft /etc/nftables/vmfilter.nft
install -m 644 vmfilter.service /etc/systemd/system/vmfilter.service
restorecon /etc/nftables/vmfilter.nft /etc/systemd/system/vmfilter.service 2>/dev/null || true
systemctl daemon-reload
systemctl enable vmfilter.service
systemctl restart vmfilter.service
nft list table inet vmfilter >/dev/null   # firewall must be live before the network starts
exists || v net-define restricted.xml
v net-autostart restricted
active || v net-start restricted
echo "ready: attach VMs with network=restricted, then run test/guest-check.sh inside one"
