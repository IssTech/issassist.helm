# A pull Secret for the image key IssTech manages (isstech-issues#643 step 2)

Branch `rfe/643-managed-pull-key-20261214`, 1.6.0. Decisions K1–K7 approved 2026/12/13.

## What the chart does

`imageCredentials.managedByIssTech` (default `true`; only a literal `false` switches it
off, so an upgrade with `--reuse-values` from an older release gets it too) renders
`templates/managed-pull.yaml`:

| Object | Namespace | Purpose |
|---|---|---|
| Secret `isstech-managed-pull` (`kubernetes.io/dockerconfigjson`) | release; `sp-restore-tests` when `clusterScoped.create` and `tsmAgent.enabled` | Created with `{"auths":{}}`; the API writes the delivered key into it |
| Role + RoleBinding `api-managed-pull` | same | ServiceAccount `api`: `get`, `update`, `patch` on `resourceNames: [isstech-managed-pull]` only |

Helpers in `_helpers.tpl`:

- `issassist.managedPullSecret`: the name, or `""` when off. Refuses
  `imageCredentials.existingSecret: isstech-managed-pull`.
- `issassist.managedPullInRestoreTests`: whether the Secret is also in `sp-restore-tests`.
- `issassist.imagePullSecrets`: the list for chart pods, the installation's own Secret
  first and the managed one second (K3). Used by the API, web GUI and TSM agent
  Deployments, the agent's ServiceAccount and the two sync CronJobs.

The API gets `IA_REGISTRY_CREDENTIAL_MANAGED` (`"true"`/`"false"`), and when on
`IA_REGISTRY_CREDENTIAL_SECRET`, `IA_REGISTRY_CREDENTIAL_NAMESPACES` (comma-separated) and
`IA_REGISTRY_CREDENTIAL_REGISTRY`, from `imageCredentials.managedRegistry` (default
`registry.isstech.io`): the one registry host a delivered key is accepted for. The API
refuses a key for any other host. The chart fails the render for a value that is not a
lowercase hostname[:port] (an explicit `""` included); a release whose values predate the
key, upgraded with `--reuse-values`, gets the default.
The TSM agent gets `IA_K8S_RESTORE_TEST_MANAGED_PULL_SECRET` only where the Secret exists in
`sp-restore-tests`; it lists it after `IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET` on the
restore-test pods (issassist-tsm-agent, same branch).

## Keeping the key across upgrades

The Secret's data is read back with `lookup` and rendered unchanged when it is a
`dockerconfigjson` Secret with a `.dockerconfigjson` key. This matters most with Helm 4's
server-side apply, where Helm owns the `data` field and would otherwise put the empty value
back. `lookup` returns nothing under `helm template`, a client-side dry run, or a GitOps
renderer; then the Secret renders empty and the API writes the key again at the next
exchange (it compares the Secret's content with the key it was given on every delivery).

## Checks

- `scripts/check_managed_pull_render.sh` (CI, with the other render checks): objects,
  RBAC verbs and names, pull Secret order on every chart pod, the env vars, the off switch,
  `--reuse-values` without the key, the registry host, and the refused values.
- `scripts/check_managed_pull_live.sh` (manual, throwaway cluster only): `lookup` keeps
  what the API wrote across a render with `--dry-run=server`, and `kubectl auth can-i` for
  the API's ServiceAccount. Not yet run: it needs a throwaway API server.

## Rejected alternatives

- Rendering the Secret without `data`: a `dockerconfigjson` Secret must have the key at
  creation.
- `helm.sh/resource-policy: keep`: it would keep the Secret after `managedByIssTech: false`
  as well, and does not stop an upgrade from rewriting the data.
