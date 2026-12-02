---
name: project-close
description: Close an IssTech project — write a developer README in every repo the project touched (with links to every commit and PR, and the approved mockup), add the release note (`release.d/<branch>.md`), merge the project's `<type>/<issue>-<slug>-<YYYYMMDD>` branches into `review` through PRs, and report back on the issue in IssTech/isstech-issues, and close the mission pod when the project ran in one. Never merges `main`. Use whenever the user says a project, mission or feature is finished, done, or ready to close, asks to "merge the project into review", or types /project-close or its alias /close-project, for any product.
---

# Closing a project

A project is closed when a human developer who was not in the session can read what
changed and why, and when its code is in `review`. Both halves, every time — a merge
with no README leaves the next developer reverse-engineering forty commits, and a
README on an unmerged branch documents code nobody will find.

**And a third half: report back on the issue.** Every project has one in
`IssTech/isstech-issues` — it is where the idea owner, the product owner and the
tester look, and none of them read the session. See §5.

The project was opened by [`project-start`](../project-start/SKILL.md), which cut
`<type>/<issue>-<slug>-<YYYYMMDD>` from `review` in each repo and got the mockup
approved. This skill is the other end, and gate ④ of the workspace `CLAUDE.md`.

**`main` is out of scope, in every repo.** Nothing here pushes to it, merges into it
or opens a PR against it. Nobody merges into `main` except through a `review` → `main`
pull request that the owner merges — see [`release-cut`](../release-cut/SKILL.md).

## 1. Take stock before writing anything

Find the branch in every repo of the product — the name is the same everywhere, so
the issue number finds them all:

```bash
gh issue view <n> -R IssTech/isstech-issues --json title,body,projectItems,comments
for r in <every repo of the product>; do
  git -C "$r" ls-remote --heads origin "*/<n>-*"
done
```

Then, per repo with a branch:

```bash
git fetch --all --prune
git log --oneline origin/review..<project-branch>        # what the project adds
git merge-base --is-ancestor origin/review <project-branch> && echo "contains review"
gh pr list --state open                                   # what else is in flight
```

- **Name the project's own commits.** A branch stacked on another open PR carries that
  PR's commits too. List only this project's in its README (`git log <base-branch>..<branch>`),
  and name the base PRs it depends on.
- If a branch does not contain `origin/review`, merge `review` into it first and re-run
  that repo's tests. Never rebase a pushed branch.
- A branch that does not follow `<type>/<issue>-<slug>-<YYYYMMDD>` predates the
  2026/10/23 process. Close it as it is; do not rename a pushed branch.
- Find the approved mockup: the `Mockup` field, the issue comment that approved it
  (who and when), and the file under `docs/mockups/`. **No approval on the issue is a
  finding** — report it in §7 rather than writing one in.
- Note what is deployed where (staging helm revision, image SHAs and build versions,
  Dashboard images), from the cluster, not from memory.

## 2. Write one README per repo

Path: **`docs/projects/<YYYY-MM-DD>-<project-slug>.md`** in each repo, committed on the
project branch so it merges with the code it describes. Date = the day the project closed.

Per repo, not one shared file: a reviewer reads one repo's PR at a time, and each README
explains that repo's diff. Every README opens with the same short cross-repo overview and
links its siblings by repo and path.

Sections, in this order — leave one out only when it is truly empty for that repo, and
say so in a line rather than dropping it silently:

| Section | What goes in it |
|---|---|
| **Summary** | Two or three sentences: what the project delivers and the one rule it is built on. Link the issue (`IssTech/isstech-issues#<n>`) and name its Release. |
| **Why** | The problem as found, with the evidence (log lines, figures, the failing case). |
| **Mockup** | Link to `docs/mockups/<date>-<slug>.<ext>` (and the published artifact), who approved it and on which date, and every point where the build differs from what was approved, with the reason. |
| **Cross-repo overview** | A small table: repo → role in this project → branch → README path. A mermaid flowchart when data crosses repos. |
| **What changed in this repo** | Grouped by area (models, API, jobs, UI…), each with its files and the reasoning a reviewer would otherwise have to ask for. Decisions and rejected alternatives belong here — the architectural reasoning, not a changelog. |
| **Data model & migrations** | Every table/column, every migration revision, what its downgrade does and loses. |
| **Wire & API contract** | New or changed endpoints, gRPC messages and fields (and whether they are backward compatible), OpenAPI and generated-client regeneration. |
| **Configuration** | New env vars, `values.yaml` keys (with their defaults — a new feature ships dark), schedules, permissions and role grants. |
| **How to verify** | Exact commands (tests, checks) with the counts they gave, plus how it was checked in a browser or on staging. Pre-existing failures named, not hidden. |
| **Security** | What the security pass covered, what it found, and which findings were pre-existing rather than introduced. |
| **Deployment & rollback** | What is deployed where, the order to deploy in, and how to undo it (helm revision, migration downgrade, backups taken). |
| **Known limitations & follow-ups** | What is deliberately not done, open questions — each one line, each with the issue it became (§5). |
| **Commits** | Every project commit in this repo, oldest first, **as a link**: `[abc1234](https://github.com/IssTech/<repo>/commit/<full sha>) subject`. |
| **Pull requests** | Every PR of the project in this repo, as a link, with its state — including PRs merged earlier in the project and the one that will merge this branch (add it after §4 opens it, in the same PR). |

Links, not bare SHAs: a reader of the rendered file should reach every commit in one
click. Get the full SHAs from `git log --format='%H %s' origin/review..<branch>` —
never type one from memory. Because §4 merges with a merge commit, these SHAs stay
valid after the merge.

Write for a developer who knows the codebase but not this session: plain sentences,
real numbers, file paths as `path/to/file.py`, dates as `YYYY/MM/DD`, no session
jargon. Say what a reviewer should look at hardest. **No customer names** — the
`Customer` field is an IssCRM reference, and the README quotes the reference if it
quotes anything.

Follow the repo's own conventions (Prettier for webgui markdown if it formats `.md`;
check `pnpm exec prettier --check docs` there).

## 3. Add the release note: `release.d/<branch>.md`

Every repo keeps a `RELEASE.md` at its root, and a function that is not in it is not
finished (gate ④). **A pull request does not edit `RELEASE.md`.** It adds one file,
`release.d/<branch-or-slug>.md`, so two pull requests never conflict over the release
note; the fragments are assembled into `RELEASE.md` at release time (see
`isstech-core` → `references/release-process.md`). The format is the repo's own
`release.d/README.md` — IssCRM's is the reference: a frontmatter `release:` (the
`RELEASE.md` heading it belongs under, e.g. `1.6.0`) and `date:` (`YYYY/MM/DD`), then
one entry per new or changed capability. Never a build number.

Each entry answers what it is (in the operator's words), where it is (page, endpoint
and method, job, `values.yaml` key), what changed for them (and plainly, whether a
default changed), and where the detail is (the README from §2). Anything the operator
must *do* is in bold. Full rules: the workspace `CLAUDE.md`, gate ④.

A repo that has no `release.d/` yet keeps the older rule: add the entry under the
release heading in `RELEASE.md` directly, and say in the PR that the repo still needs
the `release.d/` setup.

A repo whose change is invisible to operators (a refactor, a test) still gets a line
saying so in its README — but no release note; a release note about nothing is
noise the documentation agent will dutifully publish.

## 4. Merge into `review` — through PRs, never `main`

1. Run the secret check, commit the README and the `release.d/` note on the project
   branch, and push.
2. **Stacked branches merge in dependency order.** Merge the base PRs first, so each
   PR's diff shows only its own work and a reviewer can read it alone. A base PR fully
   contained in a later one is merged or closed as subsumed — never left open to conflict.
3. For each branch: open (or reuse) a PR into `review` whose title names the issue
   (`rfe #244: send logs to IssTech support`), whose body links the issue, the README
   path and the mockup, and ends with the attribution line. Wait for its required
   checks, then merge with a **merge commit** (`gh pr merge <n> --merge`). Squashing
   throws away the commits the README links to.
4. **The merge rule (owner's decision, 2026/12/01):** **Everyone — people, Claude Code, agents and mission pods — may merge into `review`. Nobody merges into `main` except through a `review` → `main` pull request that the owner merges.**
   That includes IssDev and `isstech-skills-library`. Merge only after the four gates
   are met and the required checks are green; if the owner has asked to see a specific
   PR first, leave that one open. (A mission pod and an IssDev change are still blocked
   in practice by IssDev `CLAUDE.md` and the pod's `managed-settings.json`/`MERGERS`
   until their own PRs land — library `DECISIONS-NEEDED.md` D1.)
5. Submodules: when repo A pins repo B's project commit (issassist-api → issassist-tsm-agent),
   merge B first, and confirm A's pin is a commit now in B's `review`.
6. **Never push, merge or open a PR against `main`/`master`, in any repo.** The
   default branch is `master` in several IssAssist repos — the rule is about the
   branch customers run, whatever it is called.
7. After merging: `git log origin/review` in each repo shows the merge; delete no
   branch; report which PRs merged, which wait for a human, and what staging now runs.

## 5. Close the loop on the issue

Comment on the issue in `IssTech/isstech-issues` after the merge, in this shape:

| Section | What goes in it |
|---|---|
| **Done** | Each PR and its merge commit as links, each README path, the branch name, the `release.d/` note, and that `main` was untouched. |
| **What was done, and why** | The findings, not a changelog — especially anything the issue got wrong, or that turned out not to be what the alert or bug report suggested. A reader should not have to open the README to learn the shape of it. |
| **Mockup** | The link, who approved it and when, and what differs from it in the build. |
| **Acceptance criteria** | The issue's own list, one row each, ticked or explicitly not. Never tick one that cannot be confirmed yet — say what confirms it and when. |
| **For the tester** | Exact commands with the numbers they should see, then what to *exercise* in the running product and why those paths — including which `values.yaml` flag turns the feature on in staging. Name the toolchain, and name anything that could not be verified from the repo so a human can settle it. |
| **For the security scan** | What to re-run and what it should report, where a regression would surface first if one does, and whether anything reaches runtime. State the scope that was deliberately *not* touched. |
| **Follow-ups** | Each one opened as its own issue in `isstech-issues` (same product project, no Priority and no Release — those are the product owner's), linked here. |

Then update the project item: **Status** to `Ready for release` (read the option names
with `gh project field-list`), and the **Project README** field to the README link.
Do not touch **Priority** or **Release** — if the work no longer fits its release, say
so in the comment and let the product owner move it.

Two rules for that comment:

- **Distinguish what is verified from what is pending.** A criterion that only a
  post-merge rescan can confirm is reported as pending, with the command to run. A
  green PR that implies a security alert is already cleared is a lie a tester will
  repeat to a customer.
- **Leave the issue open.** It closes when its release ships (see `release-cut`), or
  when the reporter or the user says so.

## 6. Close the mission pod

**Only when the project ran in a mission pod** on the home k3s cluster (`mission ls`
lists it). After every PR from that pod is merged:

1. `mission close <name>` — it prints the pod's unpushed changes and unpushed commits.
2. Anything listed there that is not in a merged PR: stop and ask the user. Closing
   deletes the pod **and** its volume; unpushed work is gone.
3. Clean → confirm, and the pod and its volume are deleted.

## 7. Tell the user

One short summary: the README paths, the `release.d/` notes, the PRs merged in order
and any left open (and why), the issue commented on and its new Status, the mission pod
closed (or why it was kept), anything left open (other branches not in this project,
follow-ups, a missing mockup approval), and that `main` was not touched.
