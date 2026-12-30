---
release: 1.6.0
date: 2026/12/04
---
### A generated key encrypts the IssProtect for DevOps connector tokens (2026/12/04)

> The issue carries no Release field yet; 1.6.0 is assumed.

- **What it is:** The chart now generates one more key, used only to encrypt each
  IssProtect for DevOps (Kasten) cluster's connector token in the API database.
- **Where it is:** **New Secret `api-kasten-secret-key`** (key `kasten-secret-key`, made
  by kubernetes-secret-generator), handed to the API as `IA_KASTEN_SECRET_KEY`. No
  `values.yaml` key: nothing to set.
- **What changed for them:**
  - **Upgrade the chart together with the API image that needs it.** The API's upgrade
    encrypts the stored tokens and stops, changing nothing, if clusters exist and the key
    is missing.
  - **Keep the Secret across upgrades and restores.** If it changes, every cluster's
    token must be pasted again (Edit → Replace token).
  - **Operators must re-enter the token when changing a cluster's address** (API server
    or CA) in the web GUI.
- **Detail:** isstech-issues#603 and #604.
