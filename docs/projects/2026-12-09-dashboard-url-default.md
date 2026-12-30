# IssTech Dashboard address as the chart default (IA-0084, 2026/12/09)

Issue: [IssTech/isstech-issues#621](https://github.com/IssTech/isstech-issues/issues/621).
Branch `rfe/621-dashboard-url-default-20261209` here and in issassist-webgui (the compact
connection test result, part B).

Mockup (gate ①): [`docs/mockups/2026-12-09-dashboard-url-default.html`](../mockups/2026-12-09-dashboard-url-default.html),
published as https://claude.ai/artifact/5t5Pc9jkYnfKwnoCBYhVGK. **Q1–Q4 approved by the
owner 2026/12/09.** The copy here names no customer (the published
artifact did; replaced by "a customer"), otherwise unchanged.

## Why

A customer on a Preview installation clicked *Test connection* and got "no IssTech
Dashboard address": `api.issTechConnect.url` defaulted to `""`, which rendered nothing, so
the API had no dashboard configured at all. Since the IA-0071 registration flow (request +
approve, activation code) the address alone is harmless, and having to set it by hand was
the one step every online installation needed and none had documented.

## What changed

| Values | `IA_DASHBOARD_URL` | `api-isstech-connect` Secret |
|---|---|---|
| defaults | `https://dashboard.int.isstech.io` | rendered |
| `global.darkSite: true` (with or without `url`) | not set | not rendered |
| `global.darkSite` missing / not literally `false` | not set | not rendered |
| `api.issTechConnect.url: ""` (or blank) | not set | not rendered |
| `api.issTechConnect.url: https://…` | that address | rendered |
| `api.issTechConnect` removed (`--reuse-values` from master) | not set | not rendered |

* `values.yaml`: `url: "https://dashboard.int.isstech.io"` (Q1).
* New helper `issassist.issTechConnectUrl` in `templates/_helpers.tpl` returns the address
  or `""`. The API Deployment (`IA_DASHBOARD_URL`, `IA_DASHBOARD_ACTIVATION_CODE`,
  `IA_DASHBOARD_SECRET_KEY`, and the nested `IA_DASHBOARD_CA_CERT_PATH`) and
  `templates/accounts/api-isstech-connect.yaml` gate on it, never on the value directly.
  Those were the only templates reading `api.issTechConnect.url`.
* **Dark Site wins (Q2)**, and fails closed the same way as `IA_DARK_SITE` in
  `ai-analysis-configmap.yaml`: only a literal `darkSite: false` (bool or string) renders
  an address. The brief said `(not .Values.global.darkSite)`; that would render an
  address for a missing `darkSite` while `IA_DARK_SITE` says dark, so the two would
  disagree. Stricter is the consistent choice.
* Values read through `default dict`, so `--reuse-values` from a release without
  `issTechConnect` (master has neither it nor `darkSite`) renders instead of failing with
  a nil pointer.

## Proof

`scripts/check_isstech_connect_render.sh` (19 checks), run in CI by the existing
"Render checks" step of `.github/workflows/chart.yml` (it globs `scripts/check_*_render.sh`).
Against the unchanged templates and values it printed **10 FAIL / 9 ok**; after the change
**19 ok / 0 FAIL**. Every other render script is unchanged in count (ai_analysis 143,
api 19, datastore 29, kasten_connector 34, kasten_restore_tests 38, llm_client_tls 61,
public_url_check 14, restore_test_account 18, restore_test_autoregister 24,
tsm_agent_tasks 18, readonly_role 18), and `helm lint --strict` passes with the defaults
and both `ci/` sets.

## Security (gate ③)

* **Nothing is sent because of the address alone.** issassist-api `review`:
  `dashboard/jobs.py` `enrol_if_needed` returns `None` and logs "not registered" when there
  is no enrolment row and no activation code; `poll_once` stops there. The other outbound
  paths are a person's action at `config:edit` (registration request, code redemption,
  connection test), the registration poll (only with a pending request), and support
  sending (needs the enrolment row).
* **Dark Site renders no address**, proven by four checks including an explicit `url`.
* Pre-existing, not introduced: the `api-isstech-connect` Secret carries no
  `helm.sh/resource-policy: keep`, so switching the address off (and now: switching
  `darkSite` on) deletes the generated `secret-key`, and the stored enrolment credential
  becomes undecryptable. Called out in bold in the release note.
  **Fixed in fix/621-keep-connect-secret-20261209 (owner yes 2026/12/09):** the Secret
  now carries `helm.sh/resource-policy: keep`, checked by
  `scripts/check_isstech_connect_render.sh` (red before the annotation). Why a kept
  Secret is not regenerated or overwritten when the connection comes back: Helm adopts a
  resource whose `meta.helm.sh/release-name`/`-namespace` match the release (a kept
  Secret still carries them) and patches only what the manifest names --
  `activation-code`; `secret-key` is in no manifest, and kubernetes-secret-generator's
  `autogenerate` fills a key only when it is missing (the same rule every upgrade already
  relies on). The trap left: a reinstall under a *different* release name meets the kept
  Secret and stops; the release note says to delete it by hand, which is also the way to
  truly reset.

## Not done here

Q4 (a patch for the customer's running version) is approved, but the version is unknown.
`master` has no `api.issTechConnect` key at all, so a patch there is the whole
IssTech-connection block, not this one-line default.
