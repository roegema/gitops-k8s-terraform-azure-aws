# 06 GitHub Actions Runner Controller

Installs the latest `gha-runner-scale-set-controller` (chart `0.15.1`) in the `arc-systems` namespace and one runner scale set in `arc-runners`. Jobs with `runs-on: self-hosted` are picked up by these runners.

Before the first apply, set these values:

- `GITHUB_CONFIG_URL` in `config.sh`: the repo (`https://github.com/OWNER/REPO`) or org (`https://github.com/ORG`) the runners register to. The placeholder is rejected by the script.
- `GITHUB_TOKEN_RUNNERS` in `secrets.sh`: a GitHub PAT (`repo` scope for a repo, `admin:org` for an org).

Run `06.gha-runner/terraform-kind.sh [plan|apply|destroy]` (default: `apply`). It runs `init` and then the chosen command.

Requirements: `tofu` or `terraform` installed, the `kind-gitops-lab` context present, and the cluster running.
