# A pull Secret for the image key IssTech manages (isstech-issues#643 step 2)

Branch `rfe/643-managed-pull-key-20261214`, 1.6.0. Decisions K1–K7 approved 2026/12/13.

## What the chart does

`imageCredentials.managedByIssTech` (default `true`; only a literal `false` switches it
off, so an upgrade with `--reuse-values` from an older release gets it too) renders
`templates/managed-pull.yaml`:

| Object | Namespace | Purpose |
|---|---|---|
| Secret `isstech-managed-pull` (`kubernetes.io/dockerconfigjson`) | release; `sp-restore-tests` when `clusterScoped.create` and `tsmAgent.enabled` | A **hook** (pre-install/pre-upgrade in the release namespace, post-install/post-upgrade in `sp-restore-tests`, whose Namespace is a release object), rendered only when `lookup` finds none, with `{"auths":{}}`; the API writes the delivered key into it |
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

## Keeping the key across upgrades: a hook, created once (#643, owner 2026/12/14)

The first version rendered the Secret as a release object and kept the API's data by
rendering `lookup`'s result back into it. A live test with Helm 4.2 showed the cost:
the key was in every later release revision (`helm get manifest`, `helm history` keeps
10), and `helm rollback` failed with a server-side-apply conflict on
`.data..dockerconfigjson` once the API had written it.

Now the Secret is a hook (`pre-install,pre-upgrade` in the release namespace; `post-install,post-upgrade` in `sp-restore-tests`, so a first install that also creates that Namespace works), rendered only when
`lookup "v1" "Secret"` finds no such Secret in that namespace, and always with the empty
config. Hook objects are not release objects, so:

- `helm upgrade` and `helm rollback` never touch it (rollback runs only rollback hooks);
- nothing the API wrote is ever rendered, so it is in no revision; the hook stored in the
  release is the empty Secret of the install that created it;
- the Role and RoleBinding stay ordinary release objects.

`helm.sh/hook-delete-policy: hook-failed` and nothing else: without the annotation Helm
applies before-hook-creation, which deletes the existing object before creating the hook,
and with it the key. Should `lookup` miss an existing Secret, creating the hook fails
loudly (already exists) instead of emptying it.

Consequences, documented in release.d:

- `helm uninstall` leaves the Secret, as it leaves every hook object; so does
  `managedByIssTech: false`. Cleanup: `kubectl -n <ns> delete secret isstech-managed-pull`.
- `helm template` and client-side dry runs have no cluster: `lookup` is empty and the hook
  is shown as for a first install. `--dry-run=server` and real installs see the Secret.
- GitOps tools that apply hooks on every sync (Argo CD PreSync) would reset it to empty
  each sync; the API rewrites it at the next exchange. Exclude it there.
- A release installed from an earlier build of this branch, where the Secret was a
  release object, loses the Secret on the upgrade to this one (Helm deletes the object
  that left the manifest, after the hook was skipped because it existed). Only test
  installs had that build; reinstall them.

### Time limits

`imageCredentials.managedTimeouts.requestSeconds` (30) and `.installSeconds` (210) become
`IA_REGISTRY_CREDENTIAL_REQUEST_TIMEOUT` and `IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT` on
the API (issassist-api#255). The chart refuses anything but a positive number within
600 / 3600; a release whose values predate the key gets the defaults.

## Decommissioning an installation (#653, 2026/12/17)

The key lives in two places, and uninstalling the chart removes neither:

1. **In the Dashboard, where it was issued.** It stays valid until it is revoked or the
   installation loses its entitlement. **Revoke it first: Installationer → Image-nycklar →
   Dra in.**
2. **In the Secret `isstech-managed-pull`**, in the release namespace and, where the chart
   rendered it, in `sp-restore-tests`. It is a hook object (see above), so **`helm
   uninstall` leaves it behind by design. Delete it in both namespaces:**
   `kubectl -n <release namespace> delete secret isstech-managed-pull` and
   `kubectl -n sp-restore-tests delete secret isstech-managed-pull`.

Revoke before deleting: a deleted Secret takes the key off this cluster, but only revoking
makes a copy taken from it (a backup of the namespace, an exported manifest) useless.

**Right after an immediate enroll, the notification bell may show a key warning for up to
a day, until the next poll.** It clears at the next daily exchange with the Dashboard.

## Checks

- `scripts/check_managed_pull_render.sh` (CI, with the other render checks): objects,
  RBAC verbs and names, pull Secret order on every chart pod, the env vars, the off switch,
  `--reuse-values` without the key, the registry host, and the refused values.
- `scripts/check_managed_pull_live.sh` (manual, throwaway cluster only, no cert-manager
  needed: it installs a minimal copy of the chart with only `managed-pull.yaml` and the
  helpers): real `helm install`, a patch as the API's ServiceAccount, `helm upgrade` twice
  and `helm rollback`; the key is kept after each, the rollback succeeds, the key is in no
  `helm get all --revision N`, the Secret is in no manifest, `kubectl auth can-i` for the
  API, and `helm uninstall` leaves the Secret.

## Rejected alternatives

- Rendering the Secret without `data`: a `dockerconfigjson` Secret must have the key at
  creation.
- A release object kept with `lookup` (the first version): the key in every revision, and
  a rollback that fails on the field conflict (above).
- `helm.sh/resource-policy: keep` on a release object: does not stop an upgrade from
  rewriting the data, and the key would still be in the manifest.
- The API creating the Secret: needs `create`, which cannot be limited to one name.
