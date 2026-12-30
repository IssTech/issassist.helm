---
release: 1.6.0
date: 2026/12/17
---
### The databases' private keys are readable only by Postgres from the start, and upgrades no longer hang on them (#682)

- **What it is:** a hardening fix found by a security review. When the API's and the
  tsm-agent's Postgres databases start, each copies its TLS private key out of its
  Kubernetes Secret. Before, the copy was briefly readable by every user in the
  container until the start script locked it down. Now it is readable only by Postgres
  from the moment it is created. The same fix was made for the API (helm#65) and the
  tsm-agent (helm#66).
- **Where it is:** the start scripts and the rollout strategy of the `api-postgres`
  and `tsm-agent-postgres` Deployments. There is no new `values.yaml` key.
- **What changed for them:** **nothing to do.** With a plain `helm upgrade`, both
  databases restart once to take on the new start script, so expect a short pause
  in the API and the tsm-agent while they come back. SSL, the certificates and the
  data are unchanged.
  - **Both databases now stop briefly on every upgrade that changes them, by
    design.** Before, Kubernetes started the new database pod while the old one was
    still running. If the new pod landed on another node, it waited forever for the
    old pod's disk, and `helm upgrade --wait` hung until it timed out. If it landed
    on the same node, two databases opened the same data. Now the old pod stops
    first and the new one starts after it. Expect the API and the tsm-agent to
    pause for that moment, typically well under a minute.
- **Where the detail is:** isstech-issues#682. `scripts/check_postgres_key_mode_render.sh`
  runs the start script's certificate lines and checks the key's permissions on every
  pull request; `scripts/check_postgres_key_mode_live.sh` starts the real Postgres image
  with them and checks that it serves SSL.
