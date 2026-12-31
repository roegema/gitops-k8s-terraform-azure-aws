# Udemy course 'GitOps with Kubernetes (K8S), Terraform, Azure and AWS'

## Shared platform integration

The shared-platform integration is in progress on the clean Kind cluster running Kubernetes `v1.37`. The standalone `gitops-lab` Kind cluster and its active Terraform phases have been removed. The `local-k8s-platform` repository is authoritative for shared platform configuration, lifecycle, and integration status; this project owns its GitHub Actions runner scale set and SonarQube workload, while the platform owns the shared ARC controller and cluster lifecycle. Verify project deployment and runner behavior before considering integration complete.

The historical course material under `.asecurityguru/` is retained. The local `pipeline-supermario-repo` symlink points to an independent checkout and is ignored here; do not use that local path as an Argo CD source.

The active Super Mario workflow targets the project-owned `gitops-supermario` runner scale set (`minRunners: 0`, `maxRunners: 1`), so ARC creates a pod only when a job is queued. Its project-local runner image is based on `ghcr.io/actions/actions-runner:2.339.1`, adds `dirmngr`, and exposes the bundled Node 24 runtime on `PATH` for Sonar's JavaScript analyzer. GitHub-hosted runners cannot resolve the local SonarQube Service. Build and load the image into Kind with `./cluster-config/images/supermario-runner/build-and-load.sh` before deploying the scale set. Repeat this after recreating the Kind cluster. The end-to-end workflow has completed successfully, and its analysis results are visible in the local SonarQube project.

## Requirements

Deploy requires the shared platform to be running with Argo CD and its ARC controller healthy, plus `kubectl`, `jq`, `mkcert`, and `openssl`. `plan` and `undeploy` require a reachable `kind-devops` context. This project does not create, stop, or delete Kind clusters and does not install shared controllers.

Copy `secrets.sh.example` to the ignored `secrets.sh` and set `SMAPP_GITHUB_TOKEN_RUNNER` to a token scoped to the repository in `GITHUB_CONFIG_URL`. The token stays in this project; never put it in tracked configuration or logs.

## Commands

Run the project manager directly:

```bash
./manage-project-cluster.sh plan
./manage-project-cluster.sh deploy
./manage-project-cluster.sh undeploy
```

Or select the project from the shared platform manager:

```bash
./manage-base-cluster.sh plan --with-project gitops
./manage-base-cluster.sh deploy --with-project gitops
```

The project is opt-in and disabled by default in platform `config.sh`. Project `undeploy` removes its owned runner and SonarQube Applications and labelled secrets; it retains both namespaces, the SonarQube PVC, and the shared ARC controller. The platform manager alone controls cluster lifecycle.

## Local SonarQube

The project manager deploys SonarQube Community Build as a project-owned Argo CD Application in `gitops-sonarqube`, using the shared Traefik ingress and `local-path` storage. Its embedded H2 database and local PVC are for this development environment, not production. The SonarQube PVC is retained by project `undeploy`; deleting the shared Kind cluster can still destroy its data. Access the UI at `https://sonarqube.test.com` after mapping that hostname to `127.0.0.1` in `/etc/hosts`.

Create the SonarQube project with key `gitopsdevsecopspipeline`, generate an analysis token, and add it to the Super Mario repository's GitHub Actions secrets as `SONAR_TOKEN`. The workflow sets `SONAR_HOST_URL` to `http://sonarqube.gitops-sonarqube.svc.cluster.local:9000`; no public or cloud Sonar host is required. The official scan action downloads the scanner. Its signature verification requires `gpg` and `dirmngr` in the runner image; verify those tools are available before the first workflow run. No Sonar binaries are baked into the runner image.

## Local repository layout

The platform checkout contains an ignored link to this independent project checkout. Preserve the local repository links and verify their targets before running project scripts; cloning does not recreate ignored links. GitHub-hosted Argo sources use remote chart repositories, not local symlinks.
