#!/usr/bin/env bash
set -euo pipefail

MACHINE="${1:-pi}"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

if ! orb list | grep -qw "$MACHINE"; then
  orb create --isolated ubuntu:24.04 "$MACHINE"
  orb start "$MACHINE"
fi

# Push SSH keys and git credentials from host into the isolated VM.
if [ -d "${HOME}/.ssh" ]; then
  COPYFILE_DISABLE=1 tar -C "${HOME}/.ssh" -cf - . 2>/dev/null | orb -m "$MACHINE" bash -c '
    mkdir -p "${HOME}/.ssh" && chmod 700 "${HOME}/.ssh"
    tar -C "${HOME}/.ssh" -xf -
    find "${HOME}/.ssh" -type d -exec chmod 700 {} + 2>/dev/null || true
    find "${HOME}/.ssh" -type f -exec chmod 600 {} + 2>/dev/null || true
    find "${HOME}/.ssh" -type f \( -name "*.pub" -o -name "known_hosts*" -o -name "config" \) -exec chmod 644 {} + 2>/dev/null || true
  '
fi
if [ -f "${HOME}/.gitconfig" ]; then
  cat "${HOME}/.gitconfig" | orb -m "$MACHINE" bash -c 'cat > "${HOME}/.gitconfig"'
fi
if [ -f "${HOME}/.git-credentials" ]; then
  cat "${HOME}/.git-credentials" | orb -m "$MACHINE" bash -c 'cat > "${HOME}/.git-credentials" && chmod 600 "${HOME}/.git-credentials"'
fi
if [ -f "${HOME}/.claude.json" ]; then
  cat "${HOME}/.claude.json" | orb -m "$MACHINE" bash -c 'cat > "${HOME}/.claude.json" && chmod 600 "${HOME}/.claude.json"'
fi

# Transfer pi-env files and run installer inside VM.
COPYFILE_DISABLE=1 tar --exclude='secrets.env' -C "${ENV_DIR}" -cf - . 2>/dev/null | orb -m "$MACHINE" bash -c '
  mkdir -p /tmp/pi-env
  tar -C /tmp/pi-env -xf -
  bash /tmp/pi-env/scripts/install.sh
'

# Guarantee a complete git identity; user.name may be absent from the host config.
GIT_NAME="$(git config --global user.name 2>/dev/null || id -F)"
GIT_EMAIL="$(git config --global user.email 2>/dev/null || true)"
GIT_NAME="${GIT_NAME}" GIT_EMAIL="${GIT_EMAIL}" ORBENV=GIT_NAME:GIT_EMAIL orb -m "$MACHINE" bash -c '
  git config --global user.name "${GIT_NAME}"
  [ -n "${GIT_EMAIL}" ] && git config --global user.email "${GIT_EMAIL}"
'

echo "Provisioned ${MACHINE} (isolated). Start a shell with: orb -m ${MACHINE}"
echo "Connect with VS Code: Remote - SSH -> ${MACHINE}@orb"
echo "Then run: pi"
