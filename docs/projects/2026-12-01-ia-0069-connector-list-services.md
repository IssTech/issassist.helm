# IA-0069 — the Kasten connector may list Services (2026/12/01)

## Summary

The Kasten connector's read-only ClusterRole gains one rule, `list` on core `services`, and
only when `kastenConnector.inventory: true`. It lets the AI analysis of a failed Kanister
hook tell the IssAssist LLM which Service the hook named and whether a ready pod backs it.
Mission [isstech-issues#576](https://github.com/IssTech/isstech-issues/issues/576)
(IA-0069), IssAssist 1.6.0. The main engineering record is issassist-api
[`docs/projects/2026-12-01-ia-0069-kasten-ai-analysis.md`](https://github.com/IssTech/issassist-api/blob/review/docs/projects/2026-12-01-ia-0069-kasten-ai-analysis.md).

## Why

On the staging demo, a backup hook dumped from an old Service name. The local LLM answered
"the database server is not running". Given the namespace's Services with their ready-pod
counts, the same model (qwen2.5:14b) named the wrong Service as the cause. Without this rule
the connector cannot list Services, and the analysis says they were not available.

## Mockup

Backend change: the mockup is the worked example (prompt in, answer out) in the API
record's *Before / after*, approved by the owner 2026/12/01 ("Ja"). This chart change is
the RBAC that example needs; nothing here differs from it.

## Cross-repo overview

| repo | role in IA-0069 | branch | README |
|---|---|---|---|
| issassist-api | prompt, facts reader, anonymiser fix, evaluation set | `fix/ia-0069-kasten-ai-analysis-20261201` | `docs/projects/2026-12-01-ia-0069-kasten-ai-analysis.md` |
| issassist.helm | connector ClusterRole may `list` Services | `fix/ia-0069-connector-list-services-20261201` | this file |

## What changed in this repo

- `templates/kasten/connector.yaml`: inside the `kastenConnector.inventory` block, after the
  `pods` rule:

  ```yaml
  - apiGroups: [""]
    resources: ["services"]
    verbs: ["list"]
  ```

  `list` only. No `get`, no `services/proxy`, no Endpoints, nothing written. Cluster-wide like
  the other inventory rules; the API reads only the failing hook's namespace.
- `scripts/check_kasten_connector_render.sh`: three checks — Services listed with the
  inventory on, no Services rule by default, never `services/proxy` or `endpoints`.

## Data model & migrations

None (chart only).

## Wire & API contract

None in this repo. The API's request and response are unchanged (see the API record).

## Configuration

No new key. The rule follows the existing `kastenConnector.inventory` (default `false`): a
default install renders exactly as before.

## How to verify

- `scripts/check_kasten_connector_render.sh`: 0 FAIL; "inventory true lists services" fails
  against the old template (checked by stashing it). `helm lint --strict` clean.
- On a cluster with the inventory on, after re-applying the connector:
  `kubectl auth can-i list services --as=system:serviceaccount:<ns>:<connector sa>` → `yes`;
  `get services` and `get services/proxy` → `no`.
- In the product: IssProtect for DevOps → Failed actions → a failed hook → *Analyse with
  AI*; the facts no longer say Services are not available.

## Security

Widens the connector's read by one resource. A Service carries a selector, ports, a cluster
IP and annotations, never a credential. Annotations are not sent to the LLM (the API sends
name, ready-pod count and the pods' state only). No pre-existing findings in this file.

## Deployment & rollback

- Merged into `review` 2026/12/01. Staging is upgraded with `review`'s chart; revision
  **208** (2026/12/02 11:34) came after the merge. The ClusterRole on the cluster was not
  re-read for this record.
- **Operators re-apply the connector manifest on every monitored cluster with the inventory
  on**; where Kasten runs beside IssAssist, the Helm upgrade does it.
- Rollback: helm rollback (or re-apply the older connector manifest); the API degrades to
  "Services not available".

## Known limitations & follow-ups

None in this repo. The open owner decision (whether to mask Service and pod names before
they reach the LLM) is in the API record.

## Commits

- [5303f8f](https://github.com/IssTech/issassist.helm/commit/5303f8fa6d4b0e533d3c9c455c4b60cbec23ccee) fix(kasten): connector may list Services for the failure analysis (IA-0069)

Merge commit into `review`:
[ffd9fcc](https://github.com/IssTech/issassist.helm/commit/ffd9fccd98244edd1430c8672d3ca4583510bcc5) (#49).

## Pull requests

- [issassist.helm#49](https://github.com/IssTech/issassist.helm/pull/49) — connector may list Services for the failure analysis — merged 2026/12/01
- [issassist-api#209](https://github.com/IssTech/issassist-api/pull/209) — the API side — merged 2026/12/01
- [issassist.helm#53](https://github.com/IssTech/issassist.helm/pull/53) — this close-out (docs only) — into `review`
