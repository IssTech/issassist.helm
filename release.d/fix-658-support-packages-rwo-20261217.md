---
release: 1.6.0
date: 2026/12/17
---
### Support packages on block storage: ReadWriteOnce for single-replica installs (#658)

- **What it is:** support packages (Logs → support package) can now be kept on an
  ordinary block-storage volume, such as OpenStack Cinder. Until now the chart always
  asked for a shared (ReadWriteMany) volume. On a cluster without shared storage that
  volume was never created, and the API never started.
- **Where it is:** `values.yaml` → `support.packages.accessMode`: `ReadWriteMany`
  (**the default**) or `ReadWriteOnce`.
- **What changed for them:**
  - **Nothing, unless you set it.** With the default, the rendered chart is byte for
    byte what it was, also on an upgrade with `--reuse-values`.
  - **`ReadWriteOnce` is for installs that run one API pod.** `api.replicas` must be
    unset (Kubernetes then runs one) or `1`, and autoscaling must be off. Otherwise the
    install or upgrade stops with a message saying why: a ReadWriteOnce volume cannot
    be mounted by API pods on different nodes.
  - **With `ReadWriteOnce`, an upgrade briefly stops the API.** The API is then updated
    with the Recreate strategy: the old pod stops before the new one starts, because
    both cannot hold the volume at once. Expect the IssAssist pages and API to be
    unavailable for the time the API takes to start, on every upgrade or restart of
    the Deployment.
  - **Any other value stops the install or upgrade**, e.g. `ReadWriteOncePod`,
    `ReadOnlyMany` or a lower-case spelling.
  - **`accessMode` is not read when `existingClaim` is set.** Your own PVC's access
    mode decides. If it is ReadWriteOnce, keep the API at one pod yourself; the chart
    does not change the API's update strategy for a claim it did not create.
- **Where the detail is:** `values.yaml` comments under `support.packages`; render
  checks in `scripts/check_support_packages_render.sh`.
