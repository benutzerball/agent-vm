#!/bin/bash
# Downloads the Fedora Cloud image and verifies its published SHA256.
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p images; cd images
base=https://dl.fedoraproject.org/pub/fedora/linux/releases/45/Cloud/x86_64/images
img=Fedora-Cloud-Base-Generic-45-1.4.x86_64.qcow2
[ -f fedora.qcow2 ] && { echo "images/fedora.qcow2 already present"; exit 0; }
curl -fsSL "$base/Fedora-Cloud-45-1.4-x86_64-CHECKSUM" -o CHECKSUM
curl -fL --no-progress-meter "$base/$img" -o "$img"
grep "^SHA256 ($img)" CHECKSUM | sha256sum -c -
mv "$img" fedora.qcow2
