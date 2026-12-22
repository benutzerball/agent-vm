#!/bin/sh
# Runs INSIDE a guest. Prints one "RESULT <name> <open|blocked|skipped>" line per check.
# Needs sh, curl, ping, and nslookup/nc or python3.
# Optional: HOST_IP, UPLINK_IP, UPSTREAM_IP, PEER_IP, PROBE_PORT, VM_PEER_IP.
OUT=${OUT:-/dev/stdout}
r() { echo "RESULT $1 $2" >> "$OUT"; }
has() { command -v "$1" >/dev/null 2>&1; }
tcp() { # name host port: did the TCP handshake complete?
  has curl || { r "$1" skipped; return; }
  t=$(curl -s -m 6 --connect-timeout 4 -o /dev/null -w '%{time_connect}' "http://$2:$3/" 2>/dev/null)
  case "$t" in *[1-9]*) r "$1" open;; *) r "$1" blocked;; esac; }
cmd() { n=$1; shift; has "$1" || { r "$n" skipped; return; }
  if "$@" >/dev/null 2>&1; then r "$n" open; else r "$n" blocked; fi; }
dns() { # name [server]: UDP lookup
  if has nslookup; then n=$1; shift; cmd "$n" nslookup example.com "$@"
  elif [ -z "$2" ]; then cmd "$1" python3 -c 'import socket; socket.gethostbyname("example.com")'
  else cmd "$1" python3 -c 'import socket,sys
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.settimeout(4)
s.sendto(b"\x12\x34\1\0\0\1\0\0\0\0\0\0\7example\3com\0\0\1\0\1",(sys.argv[1],53)); s.recv(1500)' "$2"; fi; }

ntp() { # name server: did a real NTP reply come back?
  if has python3; then cmd "$1" python3 -c 'import socket,sys
s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM); s.settimeout(4)
s.sendto(b"\x1b"+bytes(47),(sys.argv[1],123)); assert len(s.recv(100))>=48' "$2"
  elif has nc; then
    n=$({ printf '\033'; dd if=/dev/zero bs=47 count=1 2>/dev/null; sleep 3; } | nc -u -w 3 "$2" 123 2>/dev/null | wc -c)
    if [ "$n" -ge 48 ]; then r "$1" open; else r "$1" blocked; fi
  else r "$1" skipped; fi; }

dns dns-via-host
ntp ntp-123             time.cloudflare.com
tcp web-80              example.com 80
tcp web-443             example.com 443
tcp ssh-22              github.com 22
tcp smtp-587            smtp.gmail.com 587
tcp dot-853             1.1.1.1 853
tcp alt-http-8080       cloudflare.com 8080
tcp dns-tcp-external    1.1.1.1 53
dns dns-udp-external    1.1.1.1
cmd ping-external       ping -c 2 -W 2 1.1.1.1
tcp lan-router-80       "${ROUTER_IP:-192.168.1.1}" 80
[ -n "$UPSTREAM_IP" ] && tcp lan-upstream-host-53 "$UPSTREAM_IP" 53
[ -n "$PEER_IP" ]     && tcp lan-peer             "$PEER_IP" "$PROBE_PORT"
[ -n "$HOST_IP" ]     && tcp host-service         "$HOST_IP" "$PROBE_PORT"
[ -n "$UPLINK_IP" ]   && tcp host-service-uplink-ip "$UPLINK_IP" "$PROBE_PORT"
[ -n "$HOST_IP" ]     && cmd ping-host            ping -c 2 -W 2 "$HOST_IP"
[ -n "$VM_PEER_IP" ]  && tcp vm-to-vm-ssh         "$VM_PEER_IP" 22
[ -n "$VM_PEER_IP" ]  && cmd vm-to-vm-ping        ping -c 2 -W 2 "$VM_PEER_IP"
echo "RESULT-END" >> "$OUT"
