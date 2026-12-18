# Agent instructions

Single source for all agents (Copilot, Vibe, ...). `.github/copilot-instructions.md` is a symlink to this file.

- Write all text in English: code, comments, log and error messages, documentation, and descriptions.
- Keep comments to one short line, and only when the code cannot explain itself.
- Shell scripts: use `#!/usr/bin/env bash` with `set -euo pipefail`, and make them idempotent (check state before acting).
- Every new shell script must be made executable (`chmod +x`).
- Everything executable (scripts, Terraform, commands in the docs) must work on both macOS (this MacBook) and Linux Mint. Use portable Bash and POSIX tool options: no `sed -i`, `readlink -f`, `date -d`, `grep -P` or other GNU-only or BSD-only flags, and no hardcoded Homebrew or `apt` paths. Detect tools with `command -v` (for example `tofu` or `terraform`) instead of assuming one.
- Terraform binary: OpenTofu (`tofu`) is the default on both platforms. On Linux Mint, a `terraform` alias for `tofu` exists in the interactive shell only; aliases do not expand in scripts, so scripts must check `tofu` first and fall back to `terraform` with `command -v`. Never hardcode the macOS Homebrew path in scripts or docs; use `tofu` or `terraform` in commands.
- Phase scripts live in numbered folders (`00.kind`, `04.terraform-infra-repo`, `05.argocd-terraform-repo`); the numeric prefix is the phase order. New phases get the next fitting number.
- Shared variables live in the repo-root `config.sh`. Scripts load it via `SCRIPT_DIR` (for example `${SCRIPT_DIR}/../config.sh` from a phase folder) and `source`, never by hardcoding values.
- Every shell script in this repo must source `config.sh`. Do not hardcode values that `config.sh` defines (cluster name, context, and so on).
- Passwords and tokens go only in the repo-root `secrets.sh`, which is git-ignored. Every script sources it too. Never put secrets in `config.sh` or any tracked file.
- All variables from `config.sh` are used everywhere: Terraform, and any other config or files we create. Terraform wrapper scripts export them as `TF_VAR_<name>`, and Terraform files declare matching `variable` blocks with the same name.
- Check preconditions (Docker running, required tools installed, kube context present) and exit with a clear error on failure.
- Update the repo-root `README.md` on every change, not only when scripts are added or renamed.
- The repo-root `manage-infra-base.sh` chains all phases (cluster, infra, ArgoCD) for `deploy`, stops cluster nodes without deleting resources for `stop`, and tears everything down for `undeploy`; add every new phase script to it in the right order.
