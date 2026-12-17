---
release: 1.6.0
date: 2026/12/17
---
### Support packages: switching them on with `helm upgrade --reuse-values` (#658)

- **What it is:** a fix for upgrades that switch support packages on while keeping the
  installation's earlier values (`helm upgrade --reuse-values --set
  support.packages.enabled=true`). Helm then does not use this chart's defaults for
  keys the earlier chart did not have. Two things went wrong. First, the upgrade
  stopped with "support.packages.size is needed…". Second, if `size` was set by hand,
  the list of hosts a package may be uploaded to was empty, so Send was refused.
- **Where it is:** `values.yaml` → `support.packages`; no new keys.
- **What changed for them:**
  - **A missing key now gets the same default as in `values.yaml`:** `size` 32Gi,
    `storageHosts` `s3.sto1.safedc.net`, `accessMode` ReadWriteMany, and the API's
    limits (4Gi memory, 2Gi ephemeral-storage) and requests (1Gi, 512Mi). `keepDays`,
    `maxCount` and `maxGb` stay unset, i.e. the API's own defaults.
  - **An install or upgrade without `--reuse-values` renders exactly as before.**
  - **To turn something off, set it to `""`, not `null`.** `storageHosts: ""` still
    means "never send", and a resource set to `""` still means "no limit". A `null`
    removes the key, and a missing key now gets its default. For example,
    `storageHosts: null` now means the default host, not "never send".
- **Where the detail is:** `scripts/check_support_packages_render.sh` (the
  `--reuse-values` section).
