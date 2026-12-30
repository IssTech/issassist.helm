---
release: 1.6.0
date: 2026/12/17
---
### Support packages: the volume, the upload hosts and the API's limits (#658)

- **What it is:** the chart side of support packages (Logs → support package, in
  issassist-api). A package of up to 10 GB is collected in the background, kept on a
  volume, checked by a person with `logs:send`, and then sent to an IssTech support
  ticket. This chart change provides three things. The first is the volume the
  packages are kept on. The second is the list of storage hosts a package may be
  uploaded to. The third is memory and disk limits for the API while packages are on.
- **Where it is:** `values.yaml` → `support.packages`. The keys are:
  - `enabled` (**default `false`**).
  - The volume: `existingClaim`, or `storageClass` + `size` (default `32Gi`). The
    chart creates the PVC `api-support-packages`, ReadWriteMany, mounted on the API
    at `/var/lib/issassist/support`.
  - Retention: `keepDays`, `maxCount`, `maxGb`. Empty means the API's defaults:
    14 days, 3 packages, 20 GB.
  - `storageHosts` (default `s3.sto1.safedc.net`).
  - `resources` (default limits: 4Gi memory, 2Gi ephemeral-storage).

  These keys become the API's environment variables `IA_SUPPORT_PACKAGE_DIR`,
  `IA_SUPPORT_PACKAGE_STORAGE_HOSTS`, `IA_SUPPORT_PACKAGE_KEEP_DAYS`,
  `IA_SUPPORT_PACKAGE_MAX_COUNT`, `IA_SUPPORT_PACKAGE_MAX_GB` and `TMPDIR`.
- **What changed for them:**
  - **Nothing, until it is switched on.** With `enabled: false`, including an upgrade
    with `--reuse-values` from an earlier chart, the rendered chart is byte for byte
    what it was. Download .zip and the Logs dialog's Send work as before.
  - **Switching it on needs a StorageClass that offers ReadWriteMany** when the API
    runs more than one pod. Otherwise, create a PVC yourself and name it in
    `existingClaim`. **Choose a StorageClass that encrypts, in transit and at rest.**
    Support packages are customer diagnostics, and RWX storage such as NFS or CephFS
    usually carries data across the node network in clear. `existingClaim` must be a
    PVC of its own: naming one the chart manages, such as `api-postgres` or
    `api-support-packages`, stops the install or upgrade. The volume must be writable
    by uid/gid 1000. While packages are
    on, the API pod gets `fsGroup: 1000`, unless the local LLM's client certificate
    sets its own fsGroup. `fsGroupChangePolicy: OnRootMismatch` keeps the API's start
    from re-owning every file on the volume each time.
  - **The volume must be at least `maxGb` + 12 GB.** It holds `maxGb` of kept packages
    plus one package of up to ~10 GB being written, and its temporary files
    (`…/support/tmp`, not the node's disk). The defaults fit together: `32Gi` with the
    API's default `maxGb` of 20. **If you raise `maxGb`, raise `size` too.** The
    install or upgrade stops when `size` is below `maxGb` + 10 Gi, and an unset
    `maxGb` counts as the API's default of 20. `size` must be in whole Gi, e.g. `40Gi`.
    This check is skipped with `existingClaim`.
  - **Sending is refused unless the installation can reach the storage hosts on port
    443.** A part is only ever uploaded over HTTPS, to exactly one of these hosts.
    It is never uploaded to an IP address, or to a private, loopback or link-local
    address. Clear `storageHosts` to refuse Send entirely; Download still works.
  - **Some values stop the install or upgrade with a message saying why:**
    - `storageHosts` with a `*`, a scheme, a port, a path, an IP address or a single
      name such as `localhost`;
    - `enabled` set to anything but true or false;
    - a retention value that is not a whole number;
    - a `size` below `maxGb` + 10 Gi (an unset `maxGb` counts as 20), or not in whole Gi;
    - an `existingClaim` that is not a valid name.

    The upgrade does not go ahead.
  - **Switching it on restarts the API with limits:** 4Gi memory and 2Gi
    ephemeral-storage. Clear a value under `support.packages.resources` to leave it
    unlimited.
  - **Before downgrading the API below the release with migration v2.96.0, empty the
    volume.** See the issassist-api release note.
- **Where the detail is:** issassist-api `docs/projects/2026-12-16-support-packages.md`;
  render checks in `scripts/check_support_packages_render.sh`.
