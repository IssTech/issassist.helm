# issassist.helm — agent rulebook (the product assembly point)
Helm 3 chart (`Chart.yaml` `apiVersion: v2`, `version: 1.5.0`) that deploys the whole
stack. Style: [`../CLAUDE.md`](../CLAUDE.md) (Helm section).

## This chart IS the product
The chart pins the 3 product images in `values.yaml` **by digest** (#643 step 3):
`api.image` (issassist-api), `webGUI.image` (issassist-webgui), `tsmAgent.image`
(issassist-tsm-agent), plus `tsmAgent.restoreTests.image`, as
`ghcr.io/isstech/<name>:<build tag>@sha256:<digest>`. A tag alone is refused by
`issassist.productImage`. `tsmAgent.image` is repeated in `issassist.shippedAgentImage`
(Helm hides values.yaml from templates); bump both together, and look digests up with
`docker buildx imagetools inspect`. It also bundles supporting images (postgres:17 x2,
kubernetes-secret-generator, the `superset` subchart). There is **no `releases/` folder**
in this repo today — if you need a BOM/version-tracking record, that mechanism does not
exist yet and would need to be built, not assumed.

## Module conditional pattern (actual, not `.Values.modules.*`)
There is no `modules:` key in `values.yaml` and no `{{- if .Values.modules.<name>.enabled }}`
pattern anywhere in `templates/` — do not use that pattern from memory. Gating is
per-component under real top-level keys. `values.yaml` has exactly these 13, in file order:
`global`, `aiAnalysis`, `logging`, `support`, `api`, `webGUI`, `tsmAgent`, `pgAdmin`,
`clusterScoped`, `kastenConnector`, `imageCredentials`, `kubernetes-secret-generator`,
`superset` (check with `grep -nE '^[A-Za-z_-]+:' values.yaml`). Example:
`{{ if .Values.tsmAgent.enabled }}` in `templates/issassist/tsm-agent/deployment.yaml`.
Disabling `tsmAgent.enabled` removes its Deployment plus its dependent Postgres/Valkey
resources (`templates/dependencies/tsm-agent-postgres/`, `templates/dependencies/tsm-agent-valkey/`).
`pgAdmin.enabled` (default `false`) gates `templates/tools/pgadmin/`, `templates/accounts/pgadmin.yaml`
and `templates/certificates/pgadmin.yaml` the same way (#686). Its Ingress needs
`pgAdmin.ingress.enabled` as well (default `false`: reach pgAdmin by port-forward). The
`pgadmin` PVC and `pgadmin-auth` Secret also render while off if they already exist
(`lookup`) and carry `helm.sh/resource-policy: keep`; checked by
`scripts/check_pgadmin_gating_render.sh` and `scripts/check_unused_pvcs_render.sh`.
Its PVC is the exception on purpose: it carries `helm.sh/resource-policy: keep` and is
still rendered while pgAdmin is off when a `pgadmin` PVC already exists (`lookup`), so
switching pgAdmin off never deletes saved pgAdmin settings. Every PVC the chart renders
must be mounted by something; `scripts/check_unused_pvcs_render.sh` enforces that.
The `superset` subchart uses `condition: superset.enabled` in `Chart.yaml` — follow that
pattern for any new conditional Helm dependency.

**Kasten has chart-level toggles; AvePoint has none.** `kastenConnector.enabled` (default
`false`) gates the read-only connector in `templates/kasten/connector.yaml`;
`kastenConnector.inventory`, `.podLogs.enabled`, `.restoreTests.enabled` and `.yara.*` are
separate opt-ins, and `templates/issassist/api/kasten-configmap.yaml` carries them to the
API as `IA_KASTEN_*` env vars. `.supportBundle.enabled` (IA-0086) is the one opt-*out*:
default `true`, only an explicit `false` removes its read-only rules, and it is not passed
to the API (the API asks the cluster what it may read).
`scripts/check_kasten_connector_rbac_render.sh` fails on any non-read rule. AvePoint has no enable switch — that integration is enabled
via issassist-api's own config (the chart only creates its read-only `avepoint` login and
the `avepointRunCheck` job under `api`). If you add a Helm-level switch, follow the
Kubernetes-first design rule in the root `CLAUDE.md` (values.yaml key → ConfigMap → env
var, never a hardcoded URL).

## Registry credentials

`imageCredentials.existingSecret` names a docker-registry Secret you created yourself, and
the chart references it instead of templating one. **Prefer it.**

The alternative — `imageCredentials.username`/`password` — still works and is kept so
existing installs keep working, but Helm stores user-supplied values in plaintext inside
the release secret and keeps a copy per revision. Anyone who can read secrets in the
namespace, or run `helm get values`, can read the token, and **no repository secret scanner
ever sees it** because it is not in a repository. `existingSecret` keeps the token out of
the release entirely.

The pull-secret name is resolved through `issassist.imagePullSecretName`, and chart pods
list it through `issassist.imagePullSecrets`, so the two paths cannot drift apart.

`imageCredentials.managedByIssTech` (default `true`, #643 step 2) adds a second pull
Secret, `isstech-managed-pull`, which the API fills with the per-installation key the
IssTech Dashboard delivers. It is always listed **after** the installation's own Secret,
and the API's Role may get/update/patch exactly that Secret by name. The API accepts a
key only for the host in `imageCredentials.managedRegistry` (default
`registry.isstech.io`, passed as `IA_REGISTRY_CREDENTIAL_REGISTRY`); the chart refuses to
render a value that is not hostname[:port].

`imageCredentials.imageRegistry` (default `ghcr.io`, #643 step 3) is where IssTech's own
images are pulled from. `issassist.productImage` moves only references that start with
exactly `ghcr.io/isstech/` to `<imageRegistry>/isstech/…` (digest kept); a customer
mirror or any other reference is never rewritten. Every product image goes through that
helper, including the restore-test image handed to the agent and `IA_API_IMAGE` /
`IA_RESTORE_TEST_IMAGE` handed to the API. The pull Secret follows the host: when
`imageRegistry` equals `managedRegistry`, `issassist.imagePullSecrets` lists
`isstech-managed-pull` first and restore tests pull with it (an explicit
`tsmAgent.restoreTests.imagePullSecret` still wins); otherwise the order is as before,
own Secret first (K3). `restore-tests.yaml` renders only the chart's own
`isstech-repository-auth` there, never the managed Secret. Do not rewrite public images
pulled without a Secret (the Kasten probe) or Bob's images (the admission policy compares
exact references). `scripts/check_image_registry_render.sh`.

The Secret is **not** a release object. A pre-install/pre-upgrade hook creates it, empty,
only when `lookup` finds none (delete policy `hook-failed` only, never the default
before-hook-creation). Upgrades and rollbacks therefore never touch it, the chart never
renders what the API wrote, and nothing of it enters the release history. `helm uninstall`
leaves it. Do not turn it back into a normal templated object or render `lookup` data
into it. The API's time limits come from `imageCredentials.managedTimeouts`. See
`templates/managed-pull.yaml`, `scripts/check_managed_pull_live.sh` and
`docs/projects/2026-12-14-managed-pull-key.md`.

## IssTech dashboard connection

`api.issTechConnect` carries the settings that let a customer's issassist-api reach
**our** dashboard. It does **not** install a dashboard — that runs at IssTech and is never
deployed at a customer site. The key is named `issTechConnect` rather than `dashboard`
precisely because the latter read as "install a dashboard here" and caused that confusion.

`url` defaults to `https://dashboard.int.isstech.io` (IA-0084, #621). Set it to `""` and
nothing renders at all: no env vars, no Secret, and the application registers no reporting
job. A Dark Site (`global.darkSite` anything but a literal `false`) never renders it either.
Every template gates on the helper `issassist.issTechConnectUrl`, never on the value
directly; `scripts/check_isstech_connect_render.sh` holds the four cases. The address alone
sends nothing: without an activation code or a registration the API only logs "not
registered".

`activationCode` is a credential and goes in a Secret, not the ConfigMap.
`IA_DASHBOARD_SECRET_KEY` is generated by kubernetes-secret-generator and **must survive
upgrades** — it encrypts the enrolment credential at rest, so regenerating it makes that
credential undecryptable and forces re-enrolment with a fresh code from IssTech.

## Secrets
cert-manager issues internal TLS (17 `Certificate` resources under `templates/certificates/`);
kubernetes-secret-generator creates passwords (9 resources under `templates/accounts/`) —
never hardcode secrets in templates. Use `secretKeyRef` (used throughout
`templates/issassist/api/deployment.yaml` and `templates/issassist/tsm-agent/deployment.yaml`),
not plain env values.

## Other values worth knowing
- `aiAnalysis` — AI log analysis: cost caps (`maxDailyCapEur`), `maxConcurrent`,
  `debugWizard`, `providers`, `training`, `metering`.
- `logging` — pod log `level`/`format` and what the Logs page keeps (`keepDays`, `storeFrom`).
- `support.send` — `false` means the installation can never send logs to IssTech (Dark Sites).
- `imageCredentials` — GHCR pull secret config; required per the root README install flow.
- `charts/` — vendored subcharts (`kubernetes-secret-generator`, `superset`).

## Local test path
`values.local-test.yaml` does **not currently exist** in this repo — there is no MicroK8s
Tier-2 test values file today despite the root CLAUDE.md's Tier-2 testing convention. If
you add one, keep it working at all times; a change that breaks it should block the
release once this path exists.

## Release flow
1. Feature branches tested and merged in the relevant repos.
2. Bump image tags in `values.yaml`.
3. Bump `Chart.yaml` version and tag the chart.
4. Publish chart + offline bundle (for air-gapped Dark Site customers).
