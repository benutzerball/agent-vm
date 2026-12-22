#!/bin/bash
# Runs once on first boot as user fedora (sudo works). Add your own install steps here.
# Only web, DNS and NTP are reachable: use HTTPS, not SSH, for git clones.
set -euo pipefail
curl -fsSL https://claude.ai/install.sh | bash
