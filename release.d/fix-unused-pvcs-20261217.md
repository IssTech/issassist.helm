---
release: 1.6.0
date: 2026/12/17
---
### The chart no longer creates disks that nothing uses

- **What it is:** two storage claims the chart created on every installation although
  nothing used them. The pgAdmin volume (5 GiB) was created even with pgAdmin switched
  off, and a 100 MiB volume called `webgui-static-files` was created for the web GUI,
  which has not used it since 2025/11.
- **Where it is:** the PersistentVolumeClaims `pgadmin` and `webgui-static-files` in the
  installation's namespace. The switch for pgAdmin is the existing `pgAdmin.enabled`
  key (default `false`); there is no new `values.yaml` key.
- **What changed for them:**
  - **New installations** get the pgAdmin volume only when `pgAdmin.enabled` is `true`,
    and never get `webgui-static-files`.
  - **Existing pgAdmin volumes are kept.** On an installation that already has a
    `pgadmin` volume, the upgrade keeps it, whether pgAdmin is on or off, because it may
    hold the server list and settings someone saved in pgAdmin. The chart now marks it
    so that Helm never deletes it, not on upgrade and not on `helm uninstall`. **If you
    do not need it, delete it yourself:**
    `kubectl -n <namespace> delete pvc pgadmin`. The next upgrade then stops tracking it,
    and the chart creates a new, empty one only if pgAdmin is switched on again.
  - **The `webgui-static-files` volume is deleted by the upgrade.** Nothing to do. It
    holds only a stale copy of web GUI files from chart 1.0.2/1.0.3; the web GUI serves
    its files from its image and does not read it.
  - **If you deploy with `helm template` and a GitOps tool that prunes** (rather than
    `helm upgrade`), the rendered output has no `pgadmin` volume while pgAdmin is off,
    and the tool would delete it. Switch pgAdmin on, or turn pruning off for that one
    object, before upgrading if you want to keep its contents.
- **Where the detail is:** found in helm#70.
  `scripts/check_unused_pvcs_render.sh` checks on every pull request that every volume
  the chart renders is used by a pod, with the defaults and every CI render set; its
  `--live` mode checks the "keep an existing pgAdmin volume" rule against a test cluster.
