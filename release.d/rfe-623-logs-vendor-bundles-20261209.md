---
release: 1.6.0
date: 2026/12/09
---
### The Kasten connector may read what Kasten support asks for (IA-0086, #623) (2026/12/09)

- **What it is:** Logs → Send logs to IssTech support gets a bundle "Kasten: what Kasten support asks for" — the same facts Kasten's own `k10_debug.sh` gathers (cluster and Kasten version, nodes, storage and snapshot classes, CSI drivers, the state of K10's pods, services, events and storage repositories, the claims in namespaces with failed actions), read through the existing read-only connector instead of by running commands in the cluster. For that, the connector's role gains read rights.
- **Where it is:** `values.yaml` → `kastenConnector.supportBundle.enabled`, **default `true`** (only an explicit `false` removes the rights). The connector template (`templates/kasten/connector.yaml`) then grants, read-only (`get`, `list`):
  - **in the connector's ClusterRole: `csidrivers` (storage.k8s.io), `volumesnapshotclasses` (snapshot.storage.k8s.io), `apiservices` (apiregistration.k8s.io);**
  - **in a new Role and RoleBinding `issassist-kasten-connector-support` in K10's namespace (`kastenConnector.podLogs.namespace`, default `kasten-io`): `pods`, `services`, `events` (core and events.k8s.io), `deployments` (apps), `storagerepositories` (repositories.kio.kasten.io).**
  Never Secrets (IssAssist never reads the `k10-license` Secret), never ConfigMaps, never exec, attach or port-forward, nothing created, changed or deleted. K10's pod logs still need the separate opt-in `kastenConnector.podLogs.enabled`.
- **What changed for you:** the connector can read more than before, by default. Listing pods and deployments in K10's namespace returns their full specification, environment values included; IssAssist keeps only names, status, restarts and images and discards the rest before anything is stored or sent (the same accepted risk as the pod-log Role).
- **What you must do:** **re-apply the connector on every monitored Kasten cluster** (on a cluster where Kasten runs beside IssAssist the Helm upgrade does it). **If you apply your own role instead of the chart's, add the rights listed above to it yourself.** To refuse them, set `kastenConnector.supportBundle.enabled: false` before re-applying.
- **Where the detail is:** isstech-issues#623 and the approved mockup; the read-only guarantee is enforced in CI by `scripts/check_kasten_connector_rbac_render.sh`.
