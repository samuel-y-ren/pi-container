#!/usr/bin/env bash
set -euo pipefail

ENV_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
source "${ENV_DIR}/versions.env"

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
  SUDO="sudo"
fi

# Install node from NodeSource if missing or older than NODE_MAJOR.
node_major=""
if command -v node >/dev/null 2>&1; then
  node_major="$(node -v 2>/dev/null | sed -E 's/^v?([0-9]+).*/\1/')"
fi
if [ -z "${node_major}" ] || [ "${node_major}" -lt "${NODE_MAJOR}" ]; then
  curl -fsSL "https://deb.nodesource.com/setup_${NODE_MAJOR}.x" | ${SUDO} bash -
  ${SUDO} apt-get install -y nodejs
fi

# Base packages.
${SUDO} apt-get update
${SUDO} apt-get install -y git ripgrep fd-find ca-certificates curl jq
${SUDO} apt-get clean

# Remove any git wrapper left by older provision runs.
${SUDO} rm -f /usr/local/bin/git

# pi harness.
${SUDO} npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}"

# Claude Code (used by the claude-bridge).
if [ "${INSTALL_CLAUDE_CODE}" = "1" ] && ! command -v claude >/dev/null 2>&1; then
  ${SUDO} npm install -g @anthropic-ai/claude-code
fi

# Config directories.
mkdir -p "${HOME}/.pi/agent/extensions" "${HOME}/.pi" "${HOME}/.agents/skills"

# Copy portable config into the VM user's home.
cp "${ENV_DIR}/config/settings.json" "${HOME}/.pi/agent/settings.json"
cp "${ENV_DIR}/config/SYSTEM.md" "${HOME}/.pi/agent/SYSTEM.md"
cp "${ENV_DIR}/config/web-search.json" "${HOME}/.pi/web-search.json"
cp "${ENV_DIR}/config/auth.json" "${HOME}/.pi/agent/auth.json"
chmod 600 "${HOME}/.pi/agent/auth.json"
cp "${ENV_DIR}/config/permissions.json" "${HOME}/.pi/agent/permissions.json"
cp -R "${ENV_DIR}/config/extensions/." "${HOME}/.pi/agent/extensions/"
cp -R "${ENV_DIR}/config/skills/." "${HOME}/.agents/skills/"

# Write claude-bridge.json with the local claude binary path substituted.
CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
sed "s|__CLAUDE_BIN__|${CLAUDE_BIN}|" "${ENV_DIR}/config/claude-bridge.json" \
  > "${HOME}/.pi/agent/claude-bridge.json"

# Install the pinned pi-subagents up front, then apply local patches to it. The
# pin keeps `pi update` from replacing the patched tree with an unpatched release.
SUBAGENTS_SPEC="$(jq -r '.packages[] | select(startswith("npm:pi-subagents"))' "${ENV_DIR}/config/settings.json")"
mkdir -p "${HOME}/.local/bin"
install -m 755 "${ENV_DIR}/scripts/patch-packages.sh" "${HOME}/.local/bin/pi-patch-packages"
pi install -na "${SUBAGENTS_SPEC}"
"${HOME}/.local/bin/pi-patch-packages" "${HOME}/.pi/agent/npm/node_modules"

# Copy git and SSH credentials from Mac host when available.
MAC_HOME="$(cd "${ENV_DIR}/../.." && pwd)"
if [ -d "${MAC_HOME}/.ssh" ] && [ "${MAC_HOME}" != "/tmp" ] && [ "${MAC_HOME}" != "/" ]; then
  mkdir -p "${HOME}/.ssh"
  chmod 700 "${HOME}/.ssh"
  for f in "${MAC_HOME}/.ssh/"*; do
    [ -e "$f" ] || continue
    dest="${HOME}/.ssh/$(basename "$f")"
    if [ ! -e "$dest" ] && [ ! -L "$dest" ]; then
      cp -R "$f" "$dest"
    fi
  done
  find "${HOME}/.ssh" -type d -exec chmod 700 {} + 2>/dev/null || true
  find "${HOME}/.ssh" -type f -exec chmod 600 {} + 2>/dev/null || true
  find "${HOME}/.ssh" -type f \( -name "*.pub" -o -name "known_hosts*" -o -name "config" \) -exec chmod 644 {} + 2>/dev/null || true
fi
if [ -f "${MAC_HOME}/.gitconfig" ] && [ ! -f "${HOME}/.gitconfig" ] && [ "${MAC_HOME}" != "/tmp" ]; then
  cp "${MAC_HOME}/.gitconfig" "${HOME}/.gitconfig"
fi
if [ -f "${MAC_HOME}/.git-credentials" ] && [ ! -f "${HOME}/.git-credentials" ] && [ "${MAC_HOME}" != "/tmp" ]; then
  cp "${MAC_HOME}/.git-credentials" "${HOME}/.git-credentials"
  chmod 600 "${HOME}/.git-credentials"
fi

echo "ok: pi ${PI_VERSION}"
