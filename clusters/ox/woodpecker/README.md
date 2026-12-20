# Woodpecker CI on ox

Woodpecker runs at ci.idjo.cc for repos on git.idjo.cc. Each step runs as a pod in
`woodpecker-jobs`. This page covers how CI, Gitea and NORA (pkg.idjo.cc) fit together.

## Trust model

Only idjo-owned code deploys to ox, and only idjo can push to a repo that deploys
there. Under that rule:

- Gitea access is limited to one **bot account per owner**, named `<owner>-release`
  (`idjo-release`, `lile-release`). Each is a Bot type account with a `noreply@` email
  on the owner's domain. It is a write collaborator only on the repos it pushes to.
- Woodpecker holds secrets at **org level**, at two levels:

  | Level   | Events                                  | Gets                                                                   |
  |---------|-----------------------------------------|------------------------------------------------------------------------|
  | PR      | `pull_request`, `pull_request_metadata` | `pr_token` (bot token, `read:repository,write:issue`): clone and comment |
  | Trusted | `push`, `tag`, `manual`, `deployment`   | `release_token` (bot, write), `nora_token` (NORA write)                |

  A secret's events are the boundary. PR pipelines run the PR's own YAML, so a write
  token must never include `pull_request` in its events.
- Every org has a **registry login** for `pkg.idjo.cc` that uses that owner's NORA read
  token. Steps can therefore use private images (`pkg.idjo.cc/<owner>/...`) without
  having credentials of their own.
- Only `idjo-release` writes to this repo. Deploys are commits in which a pipeline pins a
  digest here. This repo's master only accepts signed commits, and Gitea signs API edits
  only for users with a key and 2FA, which a Bot account can't have. Pin steps therefore
  clone this repo, commit with the bot's own GPG key (`release_gpg_key`, key
  `1773F7AF82F812B2`, verified on the account) and push.

Secret image filters (`images:`) restrict a secret to **plugin** steps, meaning steps
with no `commands:`. Woodpecker rejects filtered secrets in command steps, so the
kaniko, buildctl and `flux push` steps here rely on event filters instead.

## Current secrets

| Scope              | Name                                  | Events  | What                                                  |
|--------------------|---------------------------------------|---------|-------------------------------------------------------|
| org idjo           | `release_token`                       | trusted | `idjo-release` token `woodpecker-ci` (write:repository) |
| org idjo           | `release_gpg_key`                     | trusted | `idjo-release` GPG signing key for commits to this repo |
| org idjo           | `nora_token`                          | trusted | NORA `idjo-ci-write`                                  |
| org idjo           | registry `pkg.idjo.cc`                | —       | NORA `idjo-ci-read`                                   |
| org lile-beaute    | `release_token`                       | trusted | `lile-release` token `ci-release`                     |
| org lile-beaute    | `pr_token`                            | PR      | `lile-release` token `pr`                             |
| org lile-beaute    | `nora_token`                          | trusted | NORA `lile-beaute-ci-write`                           |
| org lile-beaute    | `cloudflare_api_token`, `_account_id` | PR + trusted | Workers deploys and PR previews (one account)   |
| org lile-beaute    | registry `pkg.idjo.cc`                | —       | NORA `lile-beaute-ci-read`                            |
| repo idjo/infra    | `ts_oauth_id`, `ts_oauth_secret`      | trusted | Tailscale OAuth `policy_file` (apply)                 |
| repo idjo/infra    | `ts_oauth_ro_id`, `ts_oauth_ro_secret`| PR      | Tailscale OAuth `policy_file:read` (validate)         |

Woodpecker stores secret values in plain text in its Postgres database (`pg-1`, db
`woodpecker`). Anyone with that database can read them.

## NORA tokens

NORA 1.4.15 tokens apply to the whole registry, so a write token can push anywhere.
Separate tokens per owner exist so each one can be attributed and revoked on its own;
they do not isolate owners from each other. Issue and revoke tokens as `admin` (the
password is in `nora/nora-auth`):

```sh
curl -u "admin:$P" -H 'content-type: application/json' \
  -d '{"username":"admin","password":"'"$P"'","ttl_days":365,"role":"write","description":"<owner>-ci-write"}' \
  https://pkg.idjo.cc/api/tokens
```

| Token                           | Role  | Expires    | Used by                                           |
|---------------------------------|-------|------------|---------------------------------------------------|
| `idjo-ci-write`                 | write | 2027-12-17 | Woodpecker org idjo `nora_token`                  |
| `idjo-ci-read`                  | read  | 2027-12-17 | Woodpecker org idjo registry login                |
| `lile-beaute-ci-write`          | write | 2027-12-17 | Woodpecker org lile-beaute `nora_token`           |
| `lile-beaute-ci-read`           | read  | 2027-12-17 | Woodpecker org lile-beaute registry login         |
| Flux and Kubernetes image pulls | read  | 2027-06-15 | `pkg-registry`, `*-pkg-pull` secrets on ox        |

Rotate each token before it expires. Expired tokens fail with 401: pipelines fail on push
or pull, and ox fails on image pull.

Image paths follow `pkg.idjo.cc/<owner>/<repo>[/<image>]`, for example `idjo/hub/api`,
`idjo/artex` and `lile-beaute/builder`.

## Deploy flow

Everything on ox is pinned by digest. Tags are only labels for humans.

- **hub**: on a push to master, `ci.yml` builds `idjo/hub/web`, renders `manifests/`
  with `web:<sha>@<digest>`, pushes the `idjo/hub/flux:<sha>` bundle, and pins
  `ref.tag` + `ref.digest` in `clusters/ox/hub/sync.yaml`. `api.yml` (manual, `REF`)
  builds CLIProxyAPI from upstream source with upstream's Dockerfile and pins
  `api:<ref>@<digest>` in `manifests/api.yaml`, which triggers `ci.yml`.
- **artex**: on a push to main, `image.yaml` builds `idjo/artex` and pins
  `artex:<sha>@<digest>` in `clusters/ox/artex/deployment.yaml`. The repo is inactive in
  Woodpecker as of 2026-12-18, so until it's reactivated, bump the pin by hand.
- **Third-party apps** use upstream images pinned by digest in this repo. Code from
  upstream that idjo deploys is built from source, as CLIProxyAPI is, and never pulled
  as an upstream-built image.

## Adding things

**A repo to an existing org.** Activate it in Woodpecker. The org secrets and registry
login apply automatically. If it deploys to ox, give `idjo-release` nothing new: the
pipeline pins this repo with `release_token` and `release_gpg_key`. Copy hub's or
artex's `pin-infra` step.

**A new org.**
1. Create a Bot account `<org>-release` with a `noreply@` email. Give it write access
   only on the org repos that release.
2. Generate Gitea tokens `ci-release` (write:repository, plus write:issue if releases
   comment) and `pr` (read:repository,write:issue).
3. Issue NORA `<org>-ci-write` and `<org>-ci-read`.
4. In Woodpecker org settings, add `release_token` and `nora_token` (trusted events),
   `pr_token` (PR events), and a `pkg.idjo.cc` registry login with the read token.

## When this model stops being enough

Move to stronger isolation once **any** of these is true: a repo outside idjo needs to
deploy to ox; someone other than idjo gets write access to a repo that deploys to ox;
or a NORA release adds per-namespace tokens. The next step would be:

- Flux image automation, so CI never writes here. This needs image-reflector and
  image-automation controllers, at a memory cost on dragon.
- Per-org namespaces on ox.
- cosign signatures verified by Flux.
- Per-namespace NORA write tokens.

## Shared Renovate job

The `renovate` cron on `idjo/infra` runs on master at 02:00, 08:00, 14:00
and 20:00 UTC. Use Run on that cron for an extra scan. A manual pipeline
does not run Renovate.

The allowlist is in `.woodpecker/renovate.yaml`. Each repo extends
`local>idjo/infra:renovate-base` in its own `renovate.json`. Check an
update in the repository's Dependency Dashboard to request a PR on the
next scan. Review and merge it manually. For OpenTofu, review the provider
lockfile and plan before applying. Flux reconciles merged ox changes.

Two cron-only repo secrets belong to this job. `renovate_token` is the
Gitea token for `renovate-bot` (read:user, read:organization, write:issue,
write:repository). `github_com_token` is the public-read GitHub token for
tool downloads and release notes. Keep release credentials out of this job.

To add a trusted repo, grant the bot write access, commit its config and
add it to the allowlist. Leave onboarding disabled. Only add repos whose
maintainers are trusted across the entire list. For diagnostics, temporarily
set `RENOVATE_DRY_RUN: full` in the step and run the cron.
