#!/usr/bin/env bash
# Push config/ to existing VMs without reprovisioning. Usage:
#   ./scripts/push-configs.sh [machine...]   (default: all running orb machines)
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ENV_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"

MACHINES=("$@")
if [ ${#MACHINES[@]} -eq 0 ]; then
  while IFS= read -r name; do
    MACHINES+=("$name")
  done < <(orb list --format json | jq -r '.[] | select(.state == "running") | .name')
fi
if [ ${#MACHINES[@]} -eq 0 ]; then
  echo "No running machines found. Pass machine names explicitly." >&2
  exit 1
fi

for MACHINE in "${MACHINES[@]}"; do
  echo "Pushing configs to ${MACHINE}..."
  COPYFILE_DISABLE=1 tar --no-xattrs -C "${ENV_DIR}/config" -cf - . 2>/dev/null | orb -m "$MACHINE" bash -c '
    set -euo pipefail
    tmp="$(mktemp -d)"
    trap "rm -rf \"$tmp\"" EXIT
    tar -C "$tmp" -xf -
    mkdir -p "${HOME}/.pi/agent/extensions" "${HOME}/.pi" "${HOME}/.agents/skills"
    cp "$tmp/settings.json" "${HOME}/.pi/agent/settings.json"
    cp "$tmp/SYSTEM.md" "${HOME}/.pi/agent/SYSTEM.md"
    cp "$tmp/web-search.json" "${HOME}/.pi/web-search.json"
    cp "$tmp/auth.json" "${HOME}/.pi/agent/auth.json"
    chmod 600 "${HOME}/.pi/agent/auth.json"
    cp "$tmp/permissions.json" "${HOME}/.pi/agent/permissions.json"
    cp -R "$tmp/extensions/." "${HOME}/.pi/agent/extensions/"
    cp -R "$tmp/skills/." "${HOME}/.agents/skills/"
    CLAUDE_BIN="$(command -v claude 2>/dev/null || true)"
    sed "s|__CLAUDE_BIN__|${CLAUDE_BIN}|" "$tmp/claude-bridge.json" > "${HOME}/.pi/agent/claude-bridge.json"
  '
  echo "ok: ${MACHINE}"
done
