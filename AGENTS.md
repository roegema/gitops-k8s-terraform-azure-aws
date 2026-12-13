# Agent instructions

Mirrors `.github/copilot-instructions.md` so all agents (Copilot, Vibe, ...) pick up the same rules automatically.

- Write all text in English: code, comments, log and error messages, documentation, and descriptions.
- Keep comments to one short line, and only when the code cannot explain itself.
- Shell scripts: use `#!/usr/bin/env bash` with `set -euo pipefail`, and make them idempotent (check state before acting).
- Every new shell script must be made executable (`chmod +x`).
- Shared variables live in the repo-root `config.sh`. Scripts load it via `SCRIPT_DIR` and `source`, never by hardcoding values.
- Every shell script in this repo must source `config.sh`. Do not hardcode values that `config.sh` defines (cluster name, context, and so on).
- Passwords and tokens go only in the repo-root `secrets.sh`, which is git-ignored. Every script sources it too. Never put secrets in `config.sh` or any tracked file.
- All variables from `config.sh` are used everywhere: Terraform, and any other config or files we create. Terraform wrapper scripts export them as `TF_VAR_<name>`, and Terraform files declare matching `variable` blocks with the same name.
- Check preconditions (Docker running, required tools installed, kube context present) and exit with a clear error on failure.
- Update the repo-root `README.md` on every change, not only when scripts are added or renamed.
- The repo-root `manage-setup.sh` chains all phases (cluster, infra, ArgoCD) for `deploy` and tears them down for `undeploy`; add every new phase script to it in the right order.
