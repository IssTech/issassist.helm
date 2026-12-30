---
name: project-start
description: Start an IssTech project from its issue in IssTech/isstech-issues — read the issue and its product-project fields, refuse when Priority or Release is missing, cut `<type>/<issue>-<slug>-<YYYYMMDD>` from `origin/review` in every repo the project touches, run the hotfix check (migrations, API and dependency changes between main and review) and stop for a human when it finds any, then build the mockup and stop for approval. Use whenever the user says to start, begin or pick up a project, mission, issue, rfe, fix or bug, or types /project-start or its alias /start-project, for any product (IssAssist, IssControl, IssCRM, IssMarketing, IssHomePage, IssDev).
---

# Starting a project

A project starts from an issue and ends its first session with a mockup somebody
has been asked to approve. Not with code. Everything in between is bookkeeping that
is cheap now and expensive to reconstruct later: which issue, which release, which
repos, which branch, and what the hotfix will drag along with it.

The process this encodes was agreed on 2026/10/23. It applies to every product IssDev
develops, and the workspace `CLAUDE.md` ("THE FOUR GATES") is the authority on the
gates. This skill is gate ① and the setup before it.

**Stop points.** This skill stops for a human in three places, and each is a real
stop — end the turn, do not carry on "provisionally":

1. a required field is missing (§2),
2. the hotfix check finds a migration, an API change or a dependency change (§5),
3. the mockup is ready (§7). Approval is a reply, not an assumption.

## 1. Where things live

| What | Where | Owned by |
|---|---|---|
| The work item | an issue in **`IssTech/isstech-issues`** — one repo for every product | GitHub |
| Its planning fields | the **GitHub Project of that product** (one project per product, same fields) | the product owner |
| The customer | an **IssCRM reference** in the `Customer` field — opaque, never a name or e-mail | IssCRM |
| The code | a branch of the same name in every repo the project touches | the developer |

The project fields, and who may change them:

| Field | Meaning | This skill |
|---|---|---|
| **Product** | IssAssist, IssControl, IssCRM, IssMarketing, IssHomePage, IssDev | reads |
| **Type** | `rfe`, `fix` or `bug` — becomes the branch prefix | reads |
| **Priority** | `P0`–`P3`, plus the card's manual rank in its column | reads. **Never changes it** — not even to "correct" it |
| **Release** | the `X.Y.Z` the work is aimed at | reads. Never changes it |
| **Customer** | IssCRM reference, empty for internal work | reads, never resolves, never copies a name |
| **Idea owner** | the person who asked for it, internally | reads — they approve the mockup |
| **Customer contact** | IssCRM reference for the person at the customer who sees the mockup | reads |
| **Status** | the column | sets `Mockup` |
| **Repos** | which repos the project touches | sets |
| **Mockup** | link to the mockup | sets |

Products and their repos (all under `IssTech/`, all with a `review` branch):

| Product | Repos |
|---|---|
| IssAssist | `issassist-api`, `issassist-webgui`, `issassist-tsm-agent`, `issassist-utils`, `issassist.helm`, `issassist-dashboard`, `issassist-llm`, `issassist-docs` |
| IssControl | `IssControl` |
| IssCRM | `IssCRM` |
| IssMarketing | no repo yet — the issue can exist, a branch cannot. Say so and stop after §2 |
| IssHomePage | `homepage`, `homepage-blog` |
| IssDev | `IssDev`, `isstech-skills-library` |

## 2. Read the issue and its fields — refuse what is incomplete

```bash
gh auth status                       # needs the read:project and project scopes
# missing? the user runs: gh auth refresh -s read:project,project

gh issue view <n> -R IssTech/isstech-issues \
  --json number,title,body,labels,state,projectItems,comments
gh project list --owner IssTech --format json            # find the product's project number
gh project field-list <project> --owner IssTech --format json
gh project item-list <project> --owner IssTech --limit 1000 --format json \
  | jq '.items[] | select(.content.number == <n>
                          and .content.repository == "IssTech/isstech-issues")'
```

Read the option names from `field-list` rather than assuming them; the projects
were set up by hand and a column called `Mockup` today may carry another label later.

**Refuse** — say which field is empty, and stop — when any of these holds:

- the issue is not in `IssTech/isstech-issues`, or is in no product project;
- **Priority** is empty;
- **Release** is empty, or is not `X.Y.Z`;
- **Type** is not `rfe`, `fix` or `bug`;
- the issue is closed.

Do not fill a missing field in yourself, and never pick a priority or a release.
Those are the product owner's decisions, and an agent that guesses them has quietly
made a planning decision nobody saw being made.

If **Idea owner** is empty, ask the user who approves the mockup. If the issue is a
customer request (`Customer` set) and **Customer contact** is empty, ask the same
question. Do not guess either; the mockup has nobody to go to otherwise.

## 3. Decide the repos and the branch name

**Repos.** From the `Repos` field if it is set; otherwise from the issue, and confirm
the list with the user in one line before cutting anything. A branch cut in a repo
the project never touches is noise in every listing for months.

**Branch name** — identical in every repo, so one name finds the whole project:

```
<type>/<issue>-<slug>-<YYYYMMDD>
rfe/244-send-logs-to-support-20261023
fix/241-sp-connection-reason-20261024
```

- `<type>` is the issue's Type field: `rfe`, `fix` or `bug`.
- `<issue>` is the number in `isstech-issues`.
- `<slug>` is three to five lowercase ASCII words from the title, hyphenated. **Never a
  customer name**, even when the issue is about one customer — branch names are
  public to everyone with read access and live forever in reflogs.
- `<YYYYMMDD>` is today. This is the one place the date is not `YYYY/MM/DD`: a slash
  in a branch name is a path separator.

## 4. Is it a hotfix?

A project is a **hotfix** when it must reach customers before the release currently
in `review` does: the issue carries the `hotfix` label, or its **Release** is a patch
of a version that is already tagged on `main` (Release `1.5.1` while `v1.5.0` is the
newest tag).

A hotfix is cut from **`origin/review` like everything else** — not from `main`, not
from `review-X.Y.Z`. That was the decision on 2026/10/23: one base, the fix is already
in `review`, nothing to port forward. The price is that everything else in `review`
ships with it, so unfinished features must be **dark** — behind a `values.yaml` flag
whose default is off — and §5 checks what cannot be dark.

Not a hotfix: skip to §6.

## 5. Hotfix check — list what ships with it, and stop

Some things in `review` cannot be switched off by a flag: a migration runs on
upgrade, a changed wire format breaks the other side, an upgraded library is
untested in the field. List them for every repo of the **product** (not only the
repos this project touches — the release ships them all):

```bash
for r in <every repo of the product>; do
  git -C "$r" fetch --all --prune --tags
  main=origin/$(gh repo view IssTech/$r --json defaultBranchRef -q .defaultBranchRef.name)
  echo "== $r: $(git -C "$r" rev-list --count $main..origin/review) commits in review not on $main"

  # Migrations — version-named in issassist-api/tsm-agent, Alembic in IssControl/IssCRM
  git -C "$r" diff --name-status $main origin/review -- \
      '*migrations/*' '*alembic/versions/*' '*alembic.ini'

  # API and wire contracts
  git -C "$r" diff --stat $main origin/review -- \
      '*routers/*' '*routes/*' '*schemas/*' '*.proto' '*grpc/*' '*openapi*' 'src/lib/api/*.gen.ts'

  # Dependencies and base images
  git -C "$r" diff $main origin/review -- \
      pyproject.toml uv.lock package.json pnpm-lock.yaml Chart.yaml Dockerfile '*/Dockerfile'
done
```

Where a repo has an `alembic.ini`, also compare the heads on both sides (check out each
side in a scratch worktree and run `uv run alembic heads`); two heads, or a head on
`review` that `main` lacks, is a migration whatever the file diff says.

And the features that are supposed to be dark — read `values.yaml` on `review` in
`issassist.helm` (or the product's chart) and list every flag added since `main`, with
its default. A new feature with no flag, or a flag defaulting to on, is a finding.

**If any of the three lists is non-empty, stop.** Post the lists to the user (and as
a comment on the issue), grouped per repo, each line with its file and commit, and
ask a human to decide: ship the hotfix with all of it, or not at all. Do not cut
anything until the answer is a reply. An empty list is also reported, as such, before
continuing.

## 6. Cut the branch in every repo

```bash
for r in <the project's repos>; do
  git -C "$r" fetch --all --prune
  git -C "$r" checkout -b <type>/<issue>-<slug>-<YYYYMMDD> origin/review
  git -C "$r" push -u origin <type>/<issue>-<slug>-<YYYYMMDD>
done
```

- **Always `origin/review`, never `main`.** A branch cut from `main` shares only the
  release point with the work that happened since, and git asks a human to choose
  between two rewrites of the same files — and choosing wrong silently reverts
  somebody's work. The workspace `CLAUDE.md` has the case.
- If another session uses the repo's working tree, cut into a `git worktree` instead.
- If the branch already exists, the project has been started before: reuse it, do
  not cut a second one, and say so.
- Install dependencies where they exist (`uv sync`, `pnpm install`), so the next
  session's first error is not a missing package.
- **IssDev and the skills library change how every product is built.** Since
  2026/12/01 the merge rule is the same here as in every repo: **Everyone — people, Claude Code, agents and mission pods — may merge into `review`. Nobody merges into `main` except through a `review` → `main` pull request that the owner merges.**
  Run the gates with extra care: a wrong skill reaches every agent that pins the next
  library tag.

Then update the project item:

```bash
gh project item-edit --project-id <id> --id <item> --field-id <Status> --single-select-option-id <Mockup>
gh project item-edit --project-id <id> --id <item> --field-id <Repos> --text "api, webgui, helm"
```

## 7. Build the mockup — and stop

Gate ① from the workspace `CLAUDE.md`. In short:

- **UI:** a clickable page with realistic data — never lorem, never an empty shell.
  Publish it as an artifact and keep the source.
- **API endpoint, job or CLI:** the exact request and response, rows written or log
  lines produced, with one worked example.
- **Schema or migration:** the table as it will be, two or three example rows, and
  what the downgrade loses.

Example data is invented. **No real customer names, licence figures or hostnames** —
the mockup is shown to a customer contact, possibly a different customer's.

Commit it on the project branch in the repo it belongs to, at
`docs/mockups/<YYYY-MM-DD>-<slug>.<ext>`, after the secret check. Put its link in the
project's `Mockup` field and in a comment on the issue, addressed to the idea owner
and — for a customer request — saying it is to be shown to the customer contact.

Then **stop**. Tell the user: the branch in each repo, the hotfix verdict, the mockup
link, and who has been asked to approve it. No implementation code is written in
this session until a human has replied with an approval; when that reply comes,
record "Mockup approved — <who>, YYYY/MM/DD" on the issue and move the Status on.

## What this skill never does

- change **Priority** or **Release**, or pick one when it is empty;
- cut from `main`, push to `main`, or open a PR against `main` — in any repo;
- write a customer's name anywhere: branch, commit, mockup, issue comment;
- write implementation code before the mockup is approved.

The other end of a project is [`project-close`](../project-close/SKILL.md); a release
is [`release-cut`](../release-cut/SKILL.md).
