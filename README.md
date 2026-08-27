# pi-env

Portable, script-provisioned pi environment for isolated OrbStack Linux machines:
the harness (pi version, node major, Claude Code toggle) is pinned in `versions.env`,
`Dockerfile` is the canonical declarative spec (build it with
`docker build $(sed 's/^/--build-arg /' versions.env) -t pi:0.84.1 .`), and
`scripts/provision-machine.sh` provisions an isolated OrbStack VM with zero access
to the macOS host filesystem. Secrets are never committed — put `OPENROUTER_API_KEY=...`
in the gitignored `secrets.env` and it is securely copied into the VM.

## Package patches

`pi-subagents` declares `agentContract.version` as an integer with `enum: [1]`. Gemini's
schema translator drops integer properties carrying `enum`, which strands the `required`
entry and makes every Gemini request fail with `INVALID_ARGUMENT`. `scripts/patch-packages.sh`
rewrites it to an equivalent `minimum`/`maximum` bound; `config/settings.json` pins the
package version so `pi update` cannot swap the patched tree for an unpatched release.
Provisioning applies the patch automatically and also installs it as `pi-patch-packages`
inside the VM — re-run that after any manual package install or update.

## Usage

1. Create `secrets.env` with your API key:
   ```bash
   echo "OPENROUTER_API_KEY=sk-or-v1-..." > secrets.env
   ```
2. Provision an isolated machine (e.g. `pi`):
   ```bash
   ./scripts/provision-machine.sh pi
   ```
3. After editing `config/`, push it to all running machines without reprovisioning:
   ```bash
   ./scripts/push-configs.sh          # or: ./scripts/push-configs.sh pi pi-2
   ```
4. Open a shell or connect from VS Code:
   - CLI: `orb -m pi` -> `pi`
   - VS Code: Use `Remote - SSH` extension and connect to `pi@orb`
