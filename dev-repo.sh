#!/bin/bash
# Runs INSIDE the dev VM; `dev repo OWNER/REPO` on the host sends it over SSH.
# One GitHub deploy key per repo, kept on the projects disk so it survives rebuilds.
#   key OWNER/REPO     create the key if missing, print the public half
#   check OWNER/REPO   does GitHub accept the key for this repo?
#   setup OWNER/REPO   clone to ~/projects/REPO, or switch an existing clone to the key
set -euo pipefail
main() {
  local repo=$2 keys=$HOME/projects/.deploy-keys
  local key=$keys/$repo dir=$HOME/projects/${repo#*/} url=git@github.com:$repo.git
  # Port 22 is blocked by the VM firewall; GitHub also answers SSH on 443.
  local ssh="ssh -i $key -o IdentitiesOnly=yes -o BatchMode=yes -o HostName=ssh.github.com -p 443"
  ssh+=" -o HostKeyAlias=github.com -o UserKnownHostsFile=$keys/known_hosts -o StrictHostKeyChecking=yes"
  mkdir -p "$(dirname "$key")"; chmod 700 "$keys"
  # GitHub's published host key, see https://api.github.com/meta
  echo 'github.com ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIOMqqnkVzrm0SdG6UOoqKLsabgH5C9okWi0dh2l9GKJl' > "$keys/known_hosts"
  case "$1" in
    key)
      [ -f "$key" ] || ssh-keygen -q -t ed25519 -N '' -C "$(uname -n):$repo" -f "$key"
      cat "$key.pub" ;;
    check) GIT_SSH_COMMAND=$ssh git ls-remote "$url" >/dev/null 2>&1 ;;
    setup)
      if [ -e "$dir" ]; then
        case "$(git -C "$dir" remote get-url origin 2>/dev/null)" in
          *github.com[:/]"$repo"|*github.com[:/]"$repo.git") ;;
          *) echo "$dir exists but is not a clone of $repo; move it away first" >&2; exit 1 ;;
        esac
        git -C "$dir" config core.sshCommand "$ssh"
        git -C "$dir" remote set-url origin "$url"
      else
        git clone -c core.sshCommand="$ssh" "$url" "$dir"
      fi
      echo "ready in the VM: $dir" ;;
  esac
}
main "$@"; exit
