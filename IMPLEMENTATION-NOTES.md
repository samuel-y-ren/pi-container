# Implementation Notes — portable pi environment (handoff for another agent)

## Goal

Replace the native macOS pi setup (`~/.pi`, `~/.agents`) with a **portable,
script-provisioned** pi environment for long-running OrbStack Linux machines.
**Each new machine is set up by a script — not by cloning an existing machine.**

Guiding constraints from the owner:

1. Everything lives in `~/scripts/pi-env/`. Config data lives **there**, not in `~/.pi`.
2. The config/template should **look like a Dockerfile** — declarative installs +
   copying in files — so the harness (pi version, node major, tools) can be changed
   in one place in the future.
3. No secrets in the template. Secrets come from env (`OPENROUTER_API_KEY`).
4. The directory skeleton already exists (empty): `~/scripts/pi-env/{scripts,config/extensions/pi-permission-system,config/skills/find-skills,config/skills/openhost-context}`.

## Architecture

- **`versions.env`** — single source of truth for harness pins (pi version, node major, claude-code toggle). Edit here to change the harness later; everything else reads it.
- **`Dockerfile`** — canonical portable spec of the environment (the "looks like a Dockerfile" requirement). Used to build a reproducible image and mirrors the machine installer.
- **`scripts/install.sh`** — idempotent, in-machine installer. Runs **inside** an OrbStack Linux machine (as the VM user, not root). Installs node + pi + tools, copies `config/` into the VM user's `~/.pi/agent`, `~/.agents/skills`, `~/.pi`.
- **`scripts/provision-machine.sh`** — host-side wrapper: `orb create` the machine if missing, then run `install.sh` inside it via the shared Mac home mount.
- **`config/`** — the portable config data (settings, system prompt, skills, extensions, templates).
- **`secrets.env`** — NOT COMMITTED (gitignored). Holds `OPENROUTER_API_KEY=...`; written on the Mac, sourced into the machine's `~/.bashrc` at provision time.

OrbStack facts to rely on:

- Machine creation: `orb create ubuntu:24.04 <name>` (arm64 default on Apple Silicon; `--memory/--cpus/--disk` optional).
- The Mac home dir is mounted read-write inside every machine at the same path, also visible as `/mnt/mac/Users/sauel/...`. Use `/mnt/mac/Users/<user>/scripts/pi-env` as the in-VM path to this repo.
- In the VM the user is `sauel` with home `/home/sauel` (NOT `/Users/...`). Install config to `/home/sauel/.pi/agent`, `/home/sauel/.agents/skills`, `/home/sauel/.pi`.
- Run commands in a machine with `orb -m <name> <cmd>`; start stopped machines with `orb start <name>`.
- Copying machines (`orb clone`/`orb export`) is allowed for speed, but is **not** the distribution mechanism — the script is.

## Directory layout to end up with

```
~/scripts/pi-env/
├── versions.env
├── Dockerfile
├── .dockerignore            # ignore secrets.env, scripts/, notes
├── .gitignore               # secrets.env
├── README.md                # one-paragraph usage
├── IMPLEMENTATION-NOTES.md  # this file (delete when done)
├── config/
│   ├── settings.json        # COPY verbatim from ~/.pi/agent/settings.json
│   ├── SYSTEM.md            # COPY verbatim from ~/.pi/agent/SYSTEM.md
│   ├── web-search.json      # COPY verbatim from ~/.pi/web-search.json
│   ├── auth.json            # TEMPLATE — see below, never a real key
│   ├── claude-bridge.json   # TEMPLATE — see below (__CLAUDE_BIN__ placeholder)
│   ├── extensions/pi-permission-system/config.json   # COPY from ~/.pi/agent/extensions/pi-permission-system/config.json
│   └── skills/
│       ├── find-skills/SKILL.md            # COPY from ~/.agents/skills/find-skills/SKILL.md
│       └── openhost-context/SKILL.md       # COPY from ~/.agents/skills/openhost-context/SKILL.md
└── scripts/
    ├── install.sh
    └── provision-machine.sh
```

## Files to copy verbatim from the live host config (source -> dest)

- `~/.pi/agent/settings.json` -> `config/settings.json`
- `~/.pi/agent/SYSTEM.md` -> `config/SYSTEM.md`
- `~/.pi/web-search.json` -> `config/web-search.json`
- `~/.pi/agent/extensions/pi-permission-system/config.json` -> `config/extensions/pi-permission-system/config.json`
- `~/.agents/skills/find-skills/SKILL.md` -> `config/skills/find-skills/SKILL.md`
- `~/.agents/skills/openhost-context/SKILL.md` -> `config/skills/openhost-context/SKILL.md`

Copy **only** these. Do NOT copy from `~/.pi/agent`:

- `auth.json` (contains a real, long-lived OpenRouter OAuth token — never copy it; it was
  already exposed once in a transcript and should be rotated by the owner)
- `sessions/`, `missions/`, `run-history.jsonl`, `trust.json`, `models-store.json`, `npm/` (runtime state / cache — regenerate)
- `extensions/*/logs/` (runtime state)

## Template file contents (new, write these)

### `versions.env`

```
PI_VERSION=0.84.1
NODE_MAJOR=24
INSTALL_CLAUDE_CODE=1
```

pi 0.84.1 requires node >= 22.19. NodeSource `setup_24.x` works on Ubuntu 24.04.

### `config/auth.json` (secret-free template; env interpolation is resolved by pi at runtime)

```json
{
  "openrouter": {
    "type": "api_key",
    "key": "$OPENROUTER_API_KEY"
  }
}
```

### `config/claude-bridge.json` (portable template; the placeholder is replaced during install)

```json
{
  "askClaude": {
    "enabled": true,
    "allowFullMode": true,
    "defaultIsolated": false,
    "description": "Custom tool description override"
  },
  "provider": {
    "plan": "max",
    "longContextExtraUsage": false,
    "strictMcpConfig": true,
    "pathToClaudeCodeExecutable": "__CLAUDE_BIN__"
  }
}
```

Both `install.sh` and the `Dockerfile` must substitute `__CLAUDE_BIN__` with
`$(command -v claude)` (the container/VM-local claude binary) before writing the file.
The host path `/opt/homebrew/bin/claude` is macOS-only and must not appear anywhere.

### `Dockerfile`

```dockerfile
# Canonical pi harness spec. Build: docker build --build-arg-file versions.env -t pi:0.84.1 .
ARG NODE_MAJOR
FROM node:${NODE_MAJOR}-bookworm-slim

ARG PI_VERSION
ARG INSTALL_CLAUDE_CODE

RUN apt-get update && apt-get install -y --no-install-recommends \
      bash ca-certificates git ripgrep fd-find \
    && rm -rf /var/lib/apt/lists/*

RUN npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}"

RUN if [ "${INSTALL_CLAUDE_CODE}" = "1" ]; then \
      npm install -g @anthropic-ai/claude-code; \
    fi

COPY config/settings.json      /root/.pi/agent/settings.json
COPY config/SYSTEM.md          /root/.pi/agent/SYSTEM.md
COPY config/web-search.json    /root/.pi/web-search.json
COPY config/auth.json          /root/.pi/agent/auth.json
COPY config/extensions/        /root/.pi/agent/extensions/
COPY config/skills/            /root/.agents/skills/
COPY config/claude-bridge.json /tmp/claude-bridge.json
RUN sed "s|__CLAUDE_BIN__|$(command -v claude 2>/dev/null || true)|" /tmp/claude-bridge.json \
      > /root/.pi/agent/claude-bridge.json && rm /tmp/claude-bridge.json

WORKDIR /workspace
ENTRYPOINT ["pi"]
```

### `scripts/install.sh` (idempotent; runs inside the VM as user `sauel`)

Required behavior, in order:

1. `set -euo pipefail`; resolve `ENV_DIR` as the parent of the script's dir; `source "${ENV_DIR}/versions.env"`.
2. If `node` is missing or its major < `NODE_MAJOR`: install via NodeSource
   (`curl -fsSL https://deb.nodesource.com/setup_${NODE_MAJOR}.x | bash -`, then `apt-get install -y nodejs`).
3. `apt-get update` + install `git ripgrep fd-find ca-certificates curl jq`; `apt-get clean`.
4. `npm install -g --ignore-scripts "@earendil-works/pi-coding-agent@${PI_VERSION}"`.
5. If `INSTALL_CLAUDE_CODE=1` and `claude` not on PATH: `npm install -g @anthropic-ai/claude-code`.
6. Create `~/.pi/agent/extensions`, `~/.pi/web-search` parent, `~/.agents/skills`.
7. Copy `config/settings.json`, `SYSTEM.md` into `~/.pi/agent/`; `web-search.json` into `~/.pi/`;
   `auth.json` into `~/.pi/agent/` (then `chmod 600`); copy `config/extensions/.` into
   `~/.pi/agent/extensions/`; copy `config/skills/.` into `~/.agents/skills/`.
8. Write `~/.pi/agent/claude-bridge.json` from the template with `__CLAUDE_BIN__` substituted.
9. If `${ENV_DIR}/secrets.env` exists and `~/.bashrc` doesn't already source it, append:
   ```bash
   # pi secrets (sourced from shared Mac home)
   set -a; source "<ENV_DIR>/secrets.env"; set +a
   ```
   (so pi's `$OPENROUTER_API_KEY` interpolation works in interactive shells; no literal key is written to the VM).
10. Print `ok: pi <version>` when done. Must be safe to re-run.

### `scripts/provision-machine.sh` (host-side)

1. `set -euo pipefail`; machine name = `$1` default `pi`.
2. `MACHINE="${1:-pi}"`; `IN_VM_PATH="/mnt/mac/Users/$(basename "$HOME")/scripts/pi-env"`.
3. If `orb list | grep -qw "$MACHINE"` fails: `orb create ubuntu:24.04 "$MACHINE"`, then `orb start "$MACHINE"`.
4. Run `orb -m "$MACHINE" bash "${IN_VM_PATH}/scripts/install.sh"`.
5. Print handoff: how to start pi (`orb -m "$MACHINE"` then `pi`).

### `.gitignore` / `.dockerignore`

`secrets.env` in both. `.dockerignore` additionally excludes `scripts/`, `*.md`.

## Verification (do all before declaring done)

1. `bash -n scripts/install.sh scripts/provision-machine.sh`
2. `docker build --build-arg-file versions.env -t pi:0.84.1 .` (uses OrbStack as the docker daemon)
3. `docker run --rm pi:0.84.1 --version` -> prints `0.84.1`
4. `printf 'OPENROUTER_API_KEY=dummy-test-key\n' > secrets.env` then
   `./scripts/provision-machine.sh pi-test`; expect `ok: pi 0.84.1` and
   `orb -m pi-test pi auth openrouter` to report the dummy key placeholder.
5. Confirm on the machine: `orb -m pi-test cat ~/.pi/agent/claude-bridge.json` shows no `__CLAUDE_BIN__` placeholder; `cat ~/.agents/skills` contains both skills.
6. Delete the test machine (`orb delete pi-test`) and the dummy `secrets.env`.

## Rules / gotchas

- **Never** write a real `OPENROUTER_API_KEY` or real auth token into `config/`, the Docker image, or this repo. Only `secrets.env` (gitignored) and per-machine envs.
- Keep `install.sh` and the `Dockerfile` in sync; both derive pins from `versions.env` / build args. Changing the harness = edit `versions.env`, rebuild image, re-run installer.
- Owner was advised to rotate the OpenRouter key that was previously exposed in a session transcript. Follow up with them about this.
- Leave the owner's live `~/.pi` and `~/.agents` untouched — this repo is the canonical source for new machines; host adoption can happen later if requested.