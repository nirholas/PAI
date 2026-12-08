---
title: CI / CD
description: GitHub Actions workflows, secrets, release automation, and branch protection for PAI.
---

# CI / CD

PAI's CI and CD run entirely on GitHub Actions. There is no
always-on backend to deploy to — see [../deployment.md](../deployment.md)
for what "deploy" means here. Release mechanics live in
[../../RELEASE.md](../RELEASE.md).

## 1. CI overview

All workflows are in [.github/workflows/](https://github.com/nirholas/pai/tree/main/.github/workflows).
There are two, and both are deploy workflows:

| Trigger | Workflows |
|---|---|
| `push` to `main` touching `website/**` or the flasher scripts it publishes | [pages-deploy.yml](https://github.com/nirholas/pai/blob/main/.github/workflows/pages-deploy.yml) |
| `push` to `main` touching `docs/**` | [docs-deploy.yml](https://github.com/nirholas/pai/blob/main/.github/workflows/docs-deploy.yml) |
| Manual (`workflow_dispatch`) | Both |

No workflow runs on pull requests, on tags, or on a schedule, and nothing
builds the ISO in CI. ISO builds run with [build.sh](https://github.com/nirholas/pai/blob/main/build.sh) inside the
image defined by [Dockerfile.build](https://github.com/nirholas/pai/blob/main/Dockerfile.build) (see
[../RELEASE.md](../RELEASE.md) and [../build-in-cloud.md](../build-in-cloud.md)).

## 2. Per-workflow details

### pages-deploy.yml: Deploy website (Cloudflare Pages)

- **Name:** `Deploy website (Cloudflare Pages)`
- **Triggers:** push to `main` when `website/**`, `scripts/flash.sh`,
  `scripts/flash.ps1`, `scripts/try.sh`, `scripts/try.ps1`,
  `scripts/gen-imager-manifest.mjs`, `scripts/validate-imager-manifest.mjs`
  or the workflow file itself changed; manual.
- **Runner:** `ubuntu-latest`, steps run from `website/`.
- **Jobs:** one `deploy` job that installs Node 22, runs
  `npm ci --no-audit --no-fund` and `npm run build`, then publishes the
  build output with `wrangler pages deploy` to the `pai-direct`
  Cloudflare Pages project on branch `main`.
- **Concurrency:** group `pages-pai-direct` with `cancel-in-progress: true`,
  so a newer push cancels an older deploy.

### docs-deploy.yml: Deploy docs (Cloudflare Pages)

- **Name:** `Deploy docs (Cloudflare Pages)`
- **Triggers:** push to `main` when `docs/**` or the workflow file changed;
  manual.
- **Runner:** `ubuntu-latest`.
- **Jobs:** one `deploy` job that installs Python 3.12 and
  `docs/requirements.txt`, runs `mkdocs build -f docs/mkdocs.yml`, then
  publishes `docs/_site` with `wrangler pages deploy` to the `pai-docs`
  Cloudflare Pages project on branch `main`.
- **Concurrency:** group `pages-pai-docs` with `cancel-in-progress: true`.

### Lint and tests

No workflow runs lint or tests. Run them locally before opening a PR:

```sh
bash scripts/run-tests.sh
cd website && npm run lint && npm run build && npm test
cd docs && mkdocs build --strict
node scripts/test-doc-links.mjs
```

## 3. Secrets

Secrets referenced by the workflows, listed by name. Values live in
GitHub → Settings → Secrets and variables → Actions.

| Name | Kind | Used by | Rotation |
|---|---|---|---|
| `CLOUDFLARE_API_TOKEN` | repo secret | `pages-deploy.yml`, `docs-deploy.yml` | Rotate in Cloudflare dashboard → API Tokens; update the secret. Quarterly, or on maintainer turnover. |
| `CLOUDFLARE_ACCOUNT_ID` | repo secret | both workflows | Stable; rotate only if the account itself changes. |

Both workflows set `permissions: contents: read`, so the automatic
`GITHUB_TOKEN` can only read the repository.

Secrets are never echoed in logs. If a secret is ever exposed in a
log, rotate immediately and delete the workflow run (GitHub retains
old logs until the run is deleted).

## 4. Self-hosted runners

**None.** All jobs run on GitHub-hosted `ubuntu-latest` runners. This
is a deliberate security posture: self-hosted runners executing
untrusted PR code is a well-known attack vector, and PAI accepts
community PRs.

If self-hosted runners are ever added (e.g., for arm64 ISO builds),
they must:

- Be ephemeral (one job per VM, destroyed after).
- Never run on PRs from forks without maintainer approval
  (`pull_request_target` is **not** a substitute — use environments
  with required reviewers).
- Live on an isolated network with no access to production secrets
  beyond what the job strictly needs.

## 5. Release automation

No workflow cuts a release. The ISO release is manual and follows
[../RELEASE.md](../RELEASE.md):

- Build the ISOs with `./build.sh` (amd64) and `./arm64/build.sh` (arm64).
- Compute SHA256 checksums (and, once the keypair is provisioned, the
  Minisign signature over them; keys are offline, see
  [../deployment.md#signing-keys](../deployment.md#4-signing-keys-key-management)).
- Write the human-readable changelog in the release body.
- Upload the ISOs and checksums to a GitHub Release and publish it.
- Post the announcement (website changelog entry, social, mailing list).
- Update the "latest stable" pointer if this release is promoted.

The website and docs redeploy on their own once the release commit lands
on `main` (section 1).

## 6. Branch protection

`main` is protected:

- **Required status checks:** none from the repository workflows, which
  only run on pushes to `main` and so never report on a pull request.
- **Required reviews:** 1 approving review from a
  [MAINTAINERS](../MAINTAINERS.md) member.
- **Require branches up to date:** yes.
- **Force pushes:** disabled.
- **Deletions:** disabled.
- **Linear history:** preferred (squash or rebase merge).

Tag protection: `v*` tags can only be created by maintainers.

## 7. Cost & quota awareness

PAI uses GitHub's free tier for public repos (unlimited Actions
minutes). Watch for:

- **Cloudflare Pages free tier:** 500 builds/month, unlimited
  bandwidth, unlimited requests. Both deploy workflows run only on
  pushes to `main`, and the `cancel-in-progress` concurrency guard
  cancels superseded runs.
- **GitHub Release asset size:** 2 GB/file. PAI ISOs are ~1.3 GB, a
  comfortable margin, but arm64 + amd64 + checksums + signatures is
  worth monitoring.

## See also

- [../../RELEASE.md](../RELEASE.md) — full release runbook.
- [../deployment.md](../deployment.md) — what CD actually deploys.
- [debugging.md](debugging.md) — when CI fails, start here.
- [Security](../security.md) - supply-chain posture.
