---
name: build-versioning
description: How IssAssist applies IssTech's one versioning rule (`x.y.z-<build>`, e.g. 1.5.0-42, core/isstech-core/references/versioning.md) to its builds — and what to change when building, deploying to staging, or starting a new release. Use whenever an image is built or dispatched, staging is deployed, a version is bumped, or someone asks what version an installation is running.
---

# Every build has a build number

**The rule is not IssAssist's own.** One versioning rule covers every IssTech product
(owner's decision 2026/12/01): `x.y.z-<build>`, the build number is the product's own
counter at exactly +1 per build, every mission/issue is tagged with the
`x.y.z-<build>` it shipped in, and every release to `main` bumps the version (minor with
any rfe, patch with only fixes, major only by the owner, who tags `vX.Y.Z`). The rule and
the counter's requirements: [`core/isstech-core/references/versioning.md`](../../../core/isstech-core/references/versioning.md).
This skill is how IssAssist's repositories carry it.

An IssAssist installation reports **`<release>-<build number>`**, for example
`1.5.0-42`. The release says which version is being designed; the build number
says which build of it is running. Two images of the same code are never
described by the same version again.

**The release being designed now is `1.5.0`.** Staging must report `1.5.0-<n>`.

## Where each part comes from

| Part | Source | Where it is set |
|---|---|---|
| Release (`1.5.0`) | the package version | `issassist-api/pyproject.toml` (+ the `issassist-api` entry in `uv.lock`), `issassist-webgui/package.json` |
| Build number (`42`) | the component's own build counter, exactly +1 per build (versioning.md §2) | stamped by `.github/workflows/docker-pr.yml` in each repo |

- The API image receives it as the build arg **`IA_BUILD_NUMBER`**, which the
  Dockerfile's runtime stage turns into an env var.
  `issassist/version.py:build_version()` joins the two.
- **Everything that states the API's version uses `build_version()`**: `/info/`
  (the web GUI status bar), the OpenAPI document, and the dashboard poll (what
  the IssTech dashboard shows under *version*). Never call
  `get_version("issassist")` for a reported version again. It returns the bare
  release.
- Every image is tagged twice: `sha-<commit>` (what staging deploys by) **and**
  `<release>-<build>` (what people talk about). The workflow's run summary
  shows the build version.
- **Interim, until the counter exists** (decided 2026/12/01, built in an IssDev mission
  — link to be added): `docker-pr.yml` still stamps `github.run_number`. That does
  **not** meet the rule — run numbers also count runs that build nothing, so they skip —
  and is replaced when the counter lands. Do not build anything new on `run_number`.
- A hand-built or local image has no `IA_BUILD_NUMBER`, so it reports the bare
  release (`1.5.0`). Never invent a number: `1.5.0-0` would read as a real build.

## Rules

1. **Never put the build number in `pyproject.toml` or `package.json`.**
   `1.5.0-42` is not a PEP 440 version (it normalises to `1.5.0.post42`), and
   the package version must not change with every build of the same code.
2. **The release is bumped by the release, per the common rule** — minor when it
   contains any rfe, patch when only fixes, major only by the owner (`release-cut`
   computes it from the issues). Bump both repos together, including the `uv.lock`
   entry: `Dockerfile` runs `uv sync --frozen`, so a lock that disagrees with
   `pyproject.toml` fails the build.
3. **Build numbers only go up, +1 per build, per component.** The API's and the web
   GUI's numbers differ for the same deploy; the installation reports the **API's**.
4. Never reuse, reset or hand-edit a build number. Two different images never share an
   `x.y.z-<build>`.
5. The Helm chart (`issassist.helm/Chart.yaml` `version`/`appVersion`) is under the same
   rule and is bumped at release time, never per PR. How the build suffix is carried in
   a published chart is open — a SemVer `-<build>` suffix makes a Helm chart a
   pre-release (`DECISIONS-NEEDED.md` D18).
6. **Tag the mission.** Every mission/issue gets the `x.y.z-<build>` it shipped in;
   until that tagging is automated, say the build version in the issue when closing it.

## Building and deploying to staging

```bash
# Build from the branch (or let the PR into review build it)
gh workflow run docker-pr.yml --ref <branch>          # in issassist-api and issassist-webgui
gh run list --workflow docker-pr.yml --limit 1         # the run summary shows the build version

# Deploy by SHA tag, as before
helm -n issassist-staging upgrade issassist ./issassist.helm --reuse-values \
  --set <api image key>=ghcr.io/isstech/issassist-api:sha-<sha> \
  --set <webgui image key>=ghcr.io/isstech/issassist-webgui:sha-<sha>
```

Then **check what the installation reports**, not what you deployed:

```bash
kubectl -n issassist-staging exec deploy/<api deployment> -- printenv IA_BUILD_NUMBER
curl -sk https://<staging host>/api/v1/info/ | jq -r .version     # → 1.5.0-<n>
```

After its next poll, the dashboard's fleet page shows the same `1.5.0-<n>`.
Say the build version (`1.5.0-42`) in summaries, PRs and project READMEs,
next to the SHA.
