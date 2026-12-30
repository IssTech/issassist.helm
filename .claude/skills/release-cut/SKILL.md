---
name: release-cut
description: Cut a release of an IssTech product — branch `review-X.Y.Z` from `review` in every repo of the product, compute the product (bundle) version from the issues it contains (patch for fixes, minor when an rfe is in it, major only by a human), pin every component version exactly in the Helm chart, list the unfinished issues for a human to move to the next release, and open the `review-X.Y.Z` → main PRs for the owner to merge and tag. Use whenever the user says code freeze, cut a release, release X.Y.Z, or types /release-cut.
---

# Cutting a release

A release is the moment `review` stops being "the latest code" for one version and
becomes a fixed thing customers will install. The cut makes it fixed; a human makes
it shipped. This skill does the first part and stops in front of the second.

```
review ──cut──► review-X.Y.Z ──PR, merged by the owner──► main ──► owner tags vX.Y.Z
   ▲                 │
   └── fixes merged back
```

- `review` takes the next release's work again the moment the cut is made.
- Only fixes go into `review-X.Y.Z`, through PRs, and each one is merged back into
  `review`.
- **The merge rule (owner's decision, 2026/12/01):** **Everyone — people, Claude Code, agents and mission pods — may merge into `review`. Nobody merges into `main` except through a `review` → `main` pull request that the owner merges.** The PRs this skill opens
  are for the owner to merge, and the owner tags `vX.Y.Z` on `main` when merging. That
  holds for IssControl too — its earlier exception was removed on 2026/10/23.

## 1. What a version is

**One rule for every product** (owner's decision 2026/12/01):
[`core/isstech-core/references/versioning.md`](../../../core/isstech-core/references/versioning.md).
Every build is `x.y.z-<build>`, the build number is the product's own counter at exactly
+1 per build (not `github.run_number`), every issue is tagged with the `x.y.z-<build>` it
shipped in, and **every release to `main` bumps the version** by the table below. The
internal systems' current `1.0.0` counts as released, so their next cut bumps from it
(the earlier plan to release 1.0.0 on 2027/01/01 is replaced). This skill applies the
rule; where it and `versioning.md` disagree, `versioning.md` wins.

**The product version is the bundle.** For IssAssist that is the Helm chart,
`issassist.helm`: its `Chart.yaml` `version` is the product version, and it pins every
component's image **exactly**. The chart is published as `X.Y.Z` (no `-<build>`; the
build number is the `isstech.io/build` annotation), see `versioning.md` §1a. A minor or
major release sets **every** `issassist-*` component and the chart to the same version. A
bugfix bumps only the components that changed, and **the chart bumps patch for every
component fix it ships**: api fix → api `1.6.1`, chart `1.6.1`; a later webgui fix →
webgui `1.6.1`, chart `1.6.2`. If only the API changed, the other components stay where
they were:

```yaml
# issassist.helm/values.yaml, chart version 1.5.1
api:
  image: 'ghcr.io/isstech/issassist-api:1.5.1-203'        # changed
webGUI:
  image: 'ghcr.io/isstech/issassist-webgui:1.5.0-161'
tsmAgent:
  image: 'ghcr.io/isstech/issassist-tsm-agent:1.5.0-88'
```

A floating tag (`:1.3`, `:latest`, `1aac6c9-dev`) is not a pin: the same chart would
install different code next week. **`review` still carries floating `:1.3` tags** as of
2026/10/24 — the first cut has to replace them, and must not be published until it has.

A product with no chart (IssControl — including IssMarketing's code — IssCRM, IssDev,
Dashboard, IssHomePage) has one version per repo, tagged on `main`; the rules below
apply to it with the repo in place of the chart.

**How the number moves**, from the issues in the release since the last tag:

| The release contains | Bump | Example |
|---|---|---|
| only `fix` and `bug` issues | patch | `1.5.0` → `1.5.1` |
| at least one `rfe` | minor | `1.5.1` → `1.6.0` |
| anything a human calls breaking | major — **set by a human, never computed** | `1.6.0` → `2.0.0` |

## 2. Gather — and stop on a mismatch

```bash
gh auth status                                  # needs read:project and project
gh project item-list <project> --owner IssTech --limit 1000 --format json \
  | jq '[.items[] | select(.release == "<X.Y.Z>")]'
git -C issassist.helm fetch --all --prune --tags
git -C issassist.helm tag --list 'v*' --sort=-v:refname | head -1   # last released
```

Read the field names from `gh project field-list` rather than assuming the JSON keys.

1. Compute the bump from the issues **done** in this release (§3 defines done) and the
   last tag. Compare it with the `X.Y.Z` the user asked for.
2. **If they disagree, stop** and show both, with the issue that decides it (`rfe #244`
   makes this a minor). The user may well be right — a major is always their call —
   but a cut under the wrong number is a tag nobody can take back.
3. Confirm `review-X.Y.Z` does not already exist in any repo
   (`git ls-remote --heads origin review-X.Y.Z`). If it does, the release was cut
   before: report, do not cut again.

## 3. List the unfinished issues — a human moves them

Every issue whose **Release** is `X.Y.Z` and whose **Status** is not `Ready for release`
or `Released` is unfinished. List them, grouped by status, each with its number, type,
priority, and the branches that exist for it:

```
Release 1.5.0 — 3 of 7 ready, 4 unfinished:
  In review     #245  rfe  P2  Storage Protect in the support zip   rfe/245-sp-in-support-zip-20261020 (api, webgui)
  In development #243 rfe  P1  Friendly anonymisation               rfe/243-friendly-anonymisation-20261019 (api)
  Mockup        #239  rfe  P2  Prune old history                    — no branch
  Idea          #248  rfe  P3  Local audit log                      — no branch
```

**Do not change the Release field.** Moving an issue to the next release is a planning
decision, and so is holding the release for it. Post the list on the release's
tracking issue (or to the user) and let the product owner move them.

An unfinished issue whose code **is already in `review`** matters most: it ships in
this cut. Check that it is dark — a `values.yaml` flag, default off — and list the
ones that are not as blockers.

## 4. Cut `review-X.Y.Z` in every repo of the product

Cut all of them, including repos with no change since the last release: the bundle
is one product, and a missing release branch is a question somebody has to answer
in a hurry later.

```bash
for r in <every repo of the product>; do
  git -C "$r" fetch --all --prune
  git -C "$r" push origin origin/review:refs/heads/review-<X.Y.Z>
  echo "$r review-<X.Y.Z> = $(git -C "$r" rev-parse --short origin/review)"
done
```

Record the commit each branch was cut at. Then the builds: every component image for
the release is built **from `review-X.Y.Z`**, and its build version is read from the
run, never assumed:

```bash
gh workflow run docker-pr.yml --ref review-<X.Y.Z> -R IssTech/<repo>   # if push does not build it already
gh run list --workflow docker-pr.yml --branch review-<X.Y.Z> -R IssTech/<repo> --limit 1
```

## 5. Pin the bundle — through a PR into `review-X.Y.Z`

In `issassist.helm`, on a branch cut from `review-X.Y.Z`
(`fix/<tracking issue>-pin-<X.Y.Z>-<YYYYMMDD>`):

- `Chart.yaml`: `version: X.Y.Z` and `appVersion: "X.Y.Z"`;
- `values.yaml`: every component image at its exact `<release>-<build>` from §4 — and
  no floating tag left anywhere in the file, third-party images included;
- every beta flag still at its default, off.

Open the PR into `review-X.Y.Z`. Its body lists each component, its version, the
commit it was built from, and what changed in it since the last tag. The release
owner merges it after checking the images exist; this skill does not.

## 6. Open the PRs to `main` — and stop

For each repo with commits on `review-X.Y.Z` that `main` lacks:

```bash
main=$(gh repo view IssTech/<repo> --json defaultBranchRef -q .defaultBranchRef.name)
gh pr create -R IssTech/<repo> --base "$main" --head review-<X.Y.Z> \
  --title "Release <X.Y.Z>" --body-file <body>
```

The body: the bundle version and how it was computed, the issues it contains (linked),
the `RELEASE.md` section for `X.Y.Z` in that repo, the migrations it runs on upgrade,
the merge order across repos (components before the chart), and — last — that the owner
merges it with a merge commit, then tags `vX.Y.Z` and publishes the chart and the
offline bundle for air-gapped customers.

**Do not merge any of them, and do not tag.** Tagging and publishing follow the owner's
merge; IssTech's own production install is upgraded first, before any customer.

## 7. Tell the user

One message: the version and why that bump, the `review-X.Y.Z` commit per repo, the
build versions pinned, the pin PR, the PRs to `main` waiting for the owner (as links),
the unfinished issues for the product owner to move, and any blocker (a floating tag,
a feature in `review` that is not dark, a version mismatch).

## What this skill never does

- merge into `main`, push to `main`, or tag a release;
- change an issue's **Release** or **Priority**;
- set a major version on its own;
- publish a bundle with a floating image tag.
