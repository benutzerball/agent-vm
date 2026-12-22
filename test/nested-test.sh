#!/bin/bash
# A/B test of host/vmfilter.nft with real nested KVM guests. No root needed, host network untouched.
# A user+network namespace (via pasta) plays the VM host; a second namespace plays a LAN peer.
# Usage: nested-test.sh <cirros-disk.img> [workdir]
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)

if [ "${1:-}" = --inner ]; then   # runs as "root" inside the namespace
  mode=$2 img=$3 w=$4
  pids=(); trap 'kill "${pids[@]}" 2>/dev/null || true' EXIT
  uplink=$(ip -4 -o addr show scope global | awk '{sub("/.*","",$4); print $4; exit}')
  gw=$(ip -4 route show default | awk '{print $3; exit}')
  echo 1 > /proc/sys/net/ipv4/ip_forward
  ip link set lo up
  ip link add virbr-restr type bridge; ip addr add 192.168.150.1/24 dev virbr-restr; ip link set virbr-restr up
  ip tuntap add tap0 mode tap; ip link set tap0 master virbr-restr up
  unshare -n sleep 600 & peer=$!; pids+=($peer); sleep 0.5
  ip link add lan0 type veth peer name eth0 netns $peer
  ip addr add 10.99.0.1/24 dev lan0; ip link set lan0 up
  nsenter -t $peer -n sh -c 'ip addr add 10.99.0.2/24 dev eth0; ip link set eth0 up; ip route add default via 10.99.0.1'
  # stand-in for libvirt's NAT
  nft 'table ip nat { chain post { type nat hook postrouting priority 100; ip saddr 192.168.150.0/24 ip daddr != 192.168.150.0/24 masquerade; }; }'
  [ "$mode" = filtered ] && nft -f "$here/../host/vmfilter.nft"
  dnsmasq -d -C /dev/null --interface=virbr-restr --bind-interfaces --no-resolv --no-hosts --server="$gw" \
    --dhcp-range=192.168.150.10,192.168.150.100 --dhcp-host=52:54:00:aa:00:10,192.168.150.10 \
    --dhcp-leasefile="$w/leases" > "$w/dnsmasq.log" 2>&1 & pids+=($!)
  sleep 1; grep -q "failed to" "$w/dnsmasq.log" && { cat "$w/dnsmasq.log"; exit 1; }
  mkdir -p "$w/www"
  python3 -m http.server 8099 -d "$w/www" >/dev/null 2>&1 & pids+=($!)
  nsenter -t $peer -n python3 -m http.server 8099 -d "$w/www" >/dev/null 2>&1 & pids+=($!)
  mkdir -p "$w/seed"
  { echo '#!/bin/sh'; echo "OUT=/dev/ttyS0 HOST_IP=192.168.150.1 UPLINK_IP=$uplink UPSTREAM_IP=$gw PEER_IP=10.99.0.2 PROBE_PORT=8099"
    tail -n +2 "$here/guest-check.sh"; } > "$w/seed/user-data"
  echo "{\"instance-id\": \"t-$mode\"}" > "$w/seed/meta-data"
  genisoimage -quiet -o "$w/seed.iso" -V cidata -J -r "$w/seed"
  qemu-img create -q -f qcow2 -b "$img" -F qcow2 "$w/disk.qcow2"
  qemu-system-x86_64 -accel kvm -cpu host -m 256 -display none -monitor none -serial "file:$w/serial.log" \
    -drive file="$w/disk.qcow2",if=virtio -drive file="$w/seed.iso",media=cdrom \
    -netdev tap,id=n,ifname=tap0,script=no,downscript=no -device virtio-net-pci,netdev=n,mac=52:54:00:aa:00:10 \
    > "$w/qemu.log" 2>&1 & pids+=($!)
  for _ in $(seq 90); do grep -q RESULT-END "$w/serial.log" 2>/dev/null && break; sleep 1; done
  try() { "${@:2}" timeout 5 bash -c 'read -t4 -n4 b </dev/tcp/192.168.150.10/22; [ "$b" = SSH- ]' 2>/dev/null \
          && echo "RESULT $1 open" || echo "RESULT $1 blocked"; }
  { grep -ao 'RESULT [a-z0-9-]* [a-z]*' "$w/serial.log" || true
    try inbound-host-to-vm-ssh env; try inbound-lan-to-vm-ssh nsenter -t $peer -n; } > "$w/results"
  nft list ruleset > "$w/ruleset"
  exit 0
fi

img=$(realpath "$1"); w=${2:-$(mktemp -d)}; mkdir -p "$w"; w=$(realpath "$w")
for m in open filtered; do
  rm -rf "${w:?}/$m"; mkdir "$w/$m"
  pasta --config-net --no-map-gw -t none -u none -T none -U none -f -- bash "$here/nested-test.sh" --inner $m "$img" "$w/$m" > "$w/$m/run.log" 2>&1 &
done; wait
# expected result with the filter on; everything not listed must be blocked
allow=" dns-via-host ntp-123 web-80 web-443 inbound-host-to-vm-ssh "
fail=0; n=0
printf '%-26s %-11s %-9s %s\n' CHECK UNFILTERED FILTERED VERDICT
while read -r _ name base; do
  n=$((n+1)); got=$(awk -v n="$name" '$2==n{print $3}' "$w/filtered/results"); want=blocked
  [[ $allow == *" $name "* ]] && want=open
  v=PASS; [ "$got" = "$want" ] || v=FAIL
  # blocked in both runs proves nothing about the filter
  [ $v = PASS ] && [ $want = blocked ] && [ "$base" = blocked ] && v=INCONCLUSIVE
  [ $v = PASS ] || fail=1
  printf '%-26s %-11s %-9s %s\n' "$name" "$base" "${got:-missing}" $v
done < "$w/open/results"
[ $n -eq 19 ] || { echo "expected 19 checks, got $n"; fail=1; }
echo "logs: $w"; exit $fail
