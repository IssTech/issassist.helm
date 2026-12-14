---
release: 1.6.0
date: 2026/12/14
---
### A pull Secret for the image key IssTech manages (isstech-issues#643)

- **What it is:** the chart prepares each installation to receive its own image-pull key
  from IssTech. The key is delivered by the IssTech Dashboard in the daily exchange the
  installation already makes, renewed before it expires (valid 30 days), and can be
  revoked for one installation. Your own registry credential keeps working as before and
  is always tried first.
- **Where it is:** `values.yaml`, `imageCredentials.managedByIssTech` (new, default
  `true`). It renders:
  - an empty pull Secret `isstech-managed-pull` (type `kubernetes.io/dockerconfigjson`) in
    the release namespace, and in `sp-restore-tests` where the chart renders that
    namespace's restore-test objects (`clusterScoped.create` and `tsmAgent.enabled`);
  - a Role and RoleBinding `api-managed-pull` in each of those namespaces: the API's
    ServiceAccount may get, update and patch that one Secret, by name, and nothing else;
  - `isstech-managed-pull` as the second entry of `imagePullSecrets` on the API, web GUI and
    TSM agent pods, the agent's ServiceAccount and the two optional sync CronJobs, after
    your own pull Secret (`imageCredentials.existingSecret` or `isstech-repository-auth`);
  - the environment variables `IA_REGISTRY_CREDENTIAL_MANAGED`, `IA_REGISTRY_CREDENTIAL_SECRET`,
    `IA_REGISTRY_CREDENTIAL_NAMESPACES` and `IA_REGISTRY_CREDENTIAL_REGISTRY` on the API, and
    `IA_K8S_RESTORE_TEST_MANAGED_PULL_SECRET` on the TSM agent, so restore-test pods list
    both pull Secrets in the same order.
- `imageCredentials.managedTimeouts.requestSeconds` (default 30, at most 600) and
  `.installSeconds` (default 210, at most 3600), new: time limits for writing the key,
  passed to the API as `IA_REGISTRY_CREDENTIAL_REQUEST_TIMEOUT` and
  `IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT`. Any other value stops the render with a
  message.
- `imageCredentials.managedRegistry` (new, default `registry.isstech.io`): the registry
  host the managed key is for. The API accepts a key only for this host. A value that is
  not a lowercase hostname[:port] stops the render with a message.
- **What changed for them:**
  - **New default: the Secret, Role and RoleBinding above appear on upgrade.** Set
    `imageCredentials.managedByIssTech: false` to render none of it; only your own pull
    Secret is used then.
  - The chart creates the Secret **once**, empty, when it does not exist yet (a
    pre-install/pre-upgrade hook). `helm upgrade` and `helm rollback` never change it,
    and the key the API writes is never part of the Helm release history.
  - **`helm uninstall` leaves the Secret**, and so does switching
    `managedByIssTech` to `false`. To remove it:
    `kubectl -n <namespace> delete secret isstech-managed-pull` (and the same in
    `sp-restore-tests` where it exists).
  - **Nothing is delivered until IssTech's registry is live.** Until then the Secret stays
    empty (`{"auths":{}}`), which is harmless: the kubelet uses your own credential. No
    image reference changes in this release.
  - **Upgrade the chart and the API together (same release).** An older API never fills
    the Secret; a newer API with an older chart has no Secret to write to and reports that
    in the notification bell.
  - `helm template` and a client-side `--dry-run` cannot see the cluster, so they show the
    Secret as for a first install; a real install or upgrade (and `--dry-run=server`)
    leaves it out when it exists. **GitOps tools that apply Helm hooks on every sync**
    (for example Argo CD, which runs them as PreSync hooks) would reset the Secret to empty
    each sync; the API writes the key again at the next daily exchange. Exclude the Secret
    from such syncs, or create it once yourself and leave it to the API.
  - `imageCredentials.existingSecret: isstech-managed-pull` is refused: that name belongs
    to the managed Secret.
  - On a shared cluster without cluster-scoped objects (`clusterScoped.create: false`) the
    Secret and Role are only in the release namespace.
- **Where the detail is:** [docs/projects/2026-12-14-managed-pull-key.md](../docs/projects/2026-12-14-managed-pull-key.md)
