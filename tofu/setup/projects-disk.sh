#!/bin/bash
# Runs as root on first boot. Formats the projects disk only if it is completely blank.
set -euo pipefail
d=/dev/disk/by-id/virtio-projects m=/home/fedora/projects
udevadm settle
sig=$(wipefs -n "$d")     # a read error stops the script rather than looking like a blank disk
if [ -z "$sig" ]; then mkfs.ext4 -q -L projects "$d"; fresh=1; else fresh=0; fi
install -d -o fedora -g fedora "$m"
echo "LABEL=projects $m ext4 defaults,nofail 0 2" >> /etc/fstab
systemctl daemon-reload
mount "$m"
if [ $fresh = 1 ]; then chown fedora:fedora "$m"; restorecon "$m"; fi
