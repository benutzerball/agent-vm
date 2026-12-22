#!/bin/sh
# Runs INSIDE a guest. Prints one "RESULT <name> <open|blocked>" line per check.
# Needs only sh, curl, ping and nslookup. Optional: HOST_IP, UPLINK_IP, PEER_IP, PROBE_PORT.
OUT=${OUT:-/dev/stdout}
r() { echo "RESULT $1 $2" > "$OUT"; }
tcp() { # name host port: did the TCP handshake complete?
  t=$(curl -s -m 6 --connect-timeout 4 -o /dev/null -w '%{time_connect}' "http://$2:$3/" 2>/dev/null)
  case "$t" in ''|0|0.0*[!0-9]*) r "$1" blocked;; *[1-9]*) r "$1" open;; *) r "$1" blocked;; esac; }
cmd() { n=$1; shift; if "$@" >/dev/null 2>&1; then r "$n" open; else r "$n" blocked; fi; }

cmd dns-via-host        nslookup example.com
tcp web-80              example.com 80
tcp web-443             example.com 443
tcp ssh-22              github.com 22
tcp smtp-587            smtp.gmail.com 587
tcp dot-853             1.1.1.1 853
tcp alt-http-8080       cloudflare.com 8080
tcp dns-tcp-external    1.1.1.1 53
cmd dns-udp-external    nslookup example.com 1.1.1.1
cmd ping-external       ping -c 2 -W 2 1.1.1.1
tcp lan-router-80       "${ROUTER_IP:-192.168.1.1}" 80
[ -n "$UPSTREAM_IP" ] && tcp lan-upstream-host-53 "$UPSTREAM_IP" 53
[ -n "$PEER_IP" ]     && tcp lan-peer             "$PEER_IP" "$PROBE_PORT"
[ -n "$HOST_IP" ]     && tcp host-service         "$HOST_IP" "$PROBE_PORT"
[ -n "$UPLINK_IP" ]   && tcp host-service-uplink-ip "$UPLINK_IP" "$PROBE_PORT"
[ -n "$HOST_IP" ]     && cmd ping-host            ping -c 2 -W 2 "$HOST_IP"
echo "RESULT-END" > "$OUT"
