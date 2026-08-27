#!/usr/bin/env bash
set -euo pipefail

# Local compatibility patches for installed pi packages. Re-run after any package
# install or update; every patch is idempotent and fails loudly if upstream moved.
PKG_ROOT="${1:-${HOME}/.pi/agent/npm/node_modules}"

# Gemini's schema translator drops integer properties carrying `enum`, which strands
# the `required` entry and makes every Gemini request fail with INVALID_ARGUMENT.
patch_subagents_gemini_enum() {
  local target="${PKG_ROOT}/pi-subagents/src/extension/schemas.ts"
  local before='version: Type\.Integer({ enum: \[1\],'
  local after='version: Type.Integer({ minimum: 1, maximum: 1,'

  if [ ! -f "${target}" ]; then
    echo "skip: pi-subagents not installed (${target})"
    return 0
  fi
  if grep -qF "${after}" "${target}"; then
    echo "ok: pi-subagents gemini enum patch already applied"
    return 0
  fi
  if ! grep -q "${before}" "${target}"; then
    echo "error: pi-subagents schemas.ts no longer matches the known pattern; recheck the patch" >&2
    return 1
  fi

  sed "s|${before}|${after}|" "${target}" > "${target}.tmp"
  mv "${target}.tmp" "${target}"
  grep -qF "${after}" "${target}"
  echo "ok: patched pi-subagents agentContract.version for gemini"
}

patch_subagents_gemini_enum
