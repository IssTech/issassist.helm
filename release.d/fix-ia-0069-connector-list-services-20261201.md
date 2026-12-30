---
release: 1.6.0
date: 2026/12/01
---
### The Kasten connector may list Services, for a better AI analysis of a failed hook (2026/12/01)

- **What it is:** when a Kasten backup fails in a Blueprint hook (for example a database dump that cannot reach its database), the AI analysis now tells the IssAssist LLM which Service the hook named and whether a ready pod backs it. For that, the Kasten connector's read-only role may **list Services**.
- **Where it is:** the connector's ClusterRole (`templates/kasten/connector.yaml`), only when `kastenConnector.inventory: true`. `list` only — no `get`, no `services/proxy`, no Endpoints, nothing written. A Service holds a selector and ports, never a credential.
- **What changed for you:** one more read-only rule on clusters that already run the workload inventory. Without it the analysis still runs and says the Services were not available.
- **What you must do:** **re-apply the connector on every monitored cluster** that has the inventory on (the same step as when the inventory was switched on). On a cluster where Kasten runs beside IssAssist, the Helm upgrade does it.
- **Where the detail is:** [docs/projects/2026-12-01-ia-0069-connector-list-services.md](../docs/projects/2026-12-01-ia-0069-connector-list-services.md) and issassist-api `docs/projects/2026-12-01-ia-0069-kasten-ai-analysis.md` (isstech-issues#576).
