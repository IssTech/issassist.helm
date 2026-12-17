---
release: 1.6.0
date: 2026/12/17
---
### Upgrades no longer hang on the caches, the Superset database or pgAdmin (#682)

- **What it is:** the same upgrade fix that 1.6.0 already makes for the API's and the
  tsm-agent's databases, now made for every other component that keeps its data on a
  disk only one pod may use at a time: the API's and the tsm-agent's caches (Valkey),
  Superset's database and cache when Superset is on, and pgAdmin when it is on.
- **Where it is:** the rollout strategy of the `api-valkey`, `tsm-agent-valkey`,
  `superset-postgres`, `superset-valkey` and `pgadmin` Deployments. There is no new
  `values.yaml` key, and nothing else in these Deployments changed.
- **What changed for them:** **nothing to do.** This change on its own does not restart
  them; it decides how they restart the next time an upgrade changes them.
  - **These components now stop briefly on every upgrade that changes them, by
    design.** Before, Kubernetes started the new pod while the old one was still
    running. If the new pod landed on another node, it waited forever for the old
    pod's disk, and `helm upgrade --wait` hung until it timed out. If it landed on the
    same node, two copies wrote to the same data. Now the old pod stops first and the
    new one starts after it. Expect a short pause, typically well under a minute: the
    API and the tsm-agent reconnect to their cache, and Superset dashboards and
    pgAdmin are unavailable for that moment.
  - The web GUI is not affected: it runs several pods and mounts no disk.
- **Where the detail is:** isstech-issues#682. `scripts/check_rwo_recreate_render.sh`
  checks, on every pull request, that every single-pod Deployment on such a disk uses
  this rollout strategy, with the defaults and with every CI render set.
