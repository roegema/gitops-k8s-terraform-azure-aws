# Agent instructions

Single source for all agents (Copilot, Vibe, ...). `.github/copilot-instructions.md` is a symlink to this file.

- Write all text in English: code, comments, log and error messages, documentation, and descriptions.
- Keep comments to one short line, and only when the code cannot explain itself.
- Shell scripts: use `#!/usr/bin/env bash` with `set -euo pipefail`, and make them idempotent (check state before acting).
- Every new shell script must be made executable (`chmod +x`).
- Everything executable (scripts, Terraform, commands in the docs) must work on both macOS (this MacBook) and Linux Mint. Use portable Bash and POSIX tool options: no `sed -i`, `readlink -f`, `date -d`, `grep -P` or other GNU-only or BSD-only flags, and no hardcoded Homebrew or `apt` paths. Detect tools with `command -v` (for example `tofu` or `terraform`) instead of assuming one.
- The shared platform is the sole owner of Kind, Traefik, Argo CD, and the ARC controller. Project scripts must not create, stop, or delete the shared cluster or install shared controllers.
- The old active standalone cluster and Terraform phase folders are removed. Keep `.asecurityguru/` as historical course material; do not delete or rewrite it as part of project integration.
- Shared variables live in the repo-root `config.sh`. Scripts load it via `SCRIPT_DIR` (for example `${SCRIPT_DIR}/../config.sh` from a phase folder) and `source`, never by hardcoding values.
- Project managers load platform config, optional platform secrets, and platform helpers first, then project config, optional project secrets, and project helpers. They preserve the shared cluster identity and shared GitHub/Docker accounts.
- The GitOps project owns its runner scale set and runner token; the shared platform owns the controller. Keep `SMAPP_GITHUB_TOKEN_RUNNER` in the ignored project `secrets.sh`; never put credentials in tracked files, command arguments, Terraform state, or logs.
- Project settings belong in the project-root `config.sh` and must be consumed by its manager or rendered manifests. The runner chart version and controller namespace come from the shared platform config.
- Check preconditions (Docker running, required tools installed, kube context present) and exit with a clear error on failure.
- Update the repo-root `README.md` on every change, not only when scripts are added or renamed.
- `manage-project-cluster.sh` supports project-only `plan`, `deploy`, and `undeploy`; project `stop` is unsupported. Undeploy only owned Argo CD Applications and labelled project secrets, retaining namespaces and the shared ARC controller.

## Secret protection

- Never read, open, inspect, or display any `secrets.sh` file.
- If a `secrets.sh` file is already open in an editor tab, treat its contents as off-limits: do not read, quote, summarize, send to AI, or use them as context; leave the file untouched.
- Treat all `secrets.sh` files as strictly off-limits, including
  those in subrepositories and symlinked directories.
- Never include secret values in AI context, logs, or terminal output.
- Do not use `cat`, `grep`, `sed`, or similar commands to inspect
  secret files.
- Do not modify or rotate credentials without explicit user approval.
