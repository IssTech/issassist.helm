---
release: 2.0.0
date: 2027/01/01
---
### The databases reserve memory, so an upgrade no longer kills them

- **What it is:** IssAssist's two PostgreSQL databases, the API's (`api-postgres`) and the Storage Protect agent's (`tsm-agent-postgres`), now tell Kubernetes how much memory they need.
  - Before, they reserved nothing (QoS class *BestEffort*). When a node ran short of memory, they were the first thing the kernel killed.
  - On IssTech's staging installation, `tsm-agent-postgres` was killed (exit code 137) during the upgrades on 2026/12/29 and 2026/12/31. Three agent pods were starting and migrating at the same time.
  - With a reservation the pods are *Burstable* and are killed only after BestEffort pods.
- **Where it is:** `values.yaml`:
  - `api.postgres.resources`, **default `requests: {cpu: 100m, memory: 512Mi}`**;
  - `tsmAgent.postgres.resources`, **default `requests: {cpu: 100m, memory: 1Gi}`**.
  - There is no limit by default, because a database that reaches a memory limit is killed outright. An operator may add `limits` or change the requests.
  - To reserve nothing, as before, set `resources.requests: null`. An empty `{}` is merged with the defaults and does not clear them.
- **What changed for them:** **the default changed.**
  - The two databases now reserve about 1.5 GiB of memory and 0.2 CPU between them.
  - **A node must have that much unreserved memory, or Kubernetes will not schedule the pods.** On a small or tightly packed cluster, check `kubectl describe node` (Allocated resources → Requests) before upgrading.
  - Nothing else in the pods changes. They restart once during the upgrade because their spec changed.
- **Where the detail is:** `scripts/check_postgres_resources_render.sh` (CI render check). The investigation of the exit-137 restarts on staging is from 2027/01/01.
