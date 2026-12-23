#!/bin/bash
# Tests setup-host.sh for real: removes the restricted network + firewall, checks nothing is left,
# installs them again from this repo (which also updates outdated rules), checks the result.
# Shut down VMs on the network first; if one is running this stops before changing anything.
# Usage: sudo ./test/reinstall-test.sh      log: setup-state.log
set -euo pipefail
cd "$(dirname "$0")/.."
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
v() { virsh -c qemu:///system "$@"; }
fail=0
check() { # description command...
  if "${@:2}" >/dev/null 2>&1; then echo "PASS $1"; else echo "FAIL $1"; fail=1; fi; }
gone() { ! "$@"; }
# no "| grep -q": it stops reading early, virsh then dies of SIGPIPE and pipefail reports failure
net_is() { grep -Eq "^$1: +yes" <<<"$(LC_ALL=C v net-info restricted)"; }
uses_quad9() { grep -Fq "forwarder addr='9.9.9.9'" <<<"$(v net-dumpxml restricted)"; }
rules_have() { grep -Fq "$1" <<<"$(nft list table inet vmfilter)"; }

run() {
  date
  echo "== remove"
  ./setup-host.sh --remove
  check "network removed"         gone v net-info restricted
  check "bridge removed"          gone test -e /sys/class/net/virbr-restr
  check "firewall table removed"  gone nft list table inet vmfilter
  check "service removed"         gone systemctl cat vmfilter.service
  check "rules file removed"      gone test -e /etc/nftables/vmfilter.nft
  echo "== install"
  ./setup-host.sh
  check "network active"          net_is Active
  check "network autostarts"      net_is Autostart
  check "DNS goes to Quad9"       uses_quad9
  check "service active"          systemctl is-active vmfilter.service
  check "service enabled"         systemctl is-enabled vmfilter.service
  check "rules file up to date"   cmp host/vmfilter.nft /etc/nftables/vmfilter.nft
  check "web rule loaded"         rules_have "tcp dport { 80, 443 } accept"
  check "NTP rule loaded"         rules_have "udp dport 123 accept"
  echo "== live rules"
  nft list table inet vmfilter
  [ $fail = 0 ] && echo "ALL PASS" || { echo "SOME CHECKS FAILED"; return 1; }
}
# the log is written as your user, so it can be read and replaced without sudo
run 2>&1 | sudo -u "${SUDO_USER:-root}" tee setup-state.log
