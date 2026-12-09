---
release: 1.6.0
date: 2026/12/09
---
### The IssTech connection's key survives switching the connection off (#621)

- **What it is:** the `api-isstech-connect` Secret holds the key that protects the
  installation's stored IssTech enrolment. It is now kept when the connection is switched
  off, so switching it back on later picks up where it left off instead of needing a new
  activation code from IssTech.
- **Where it is:** the `api-isstech-connect` Secret in the release namespace. It now
  carries `helm.sh/resource-policy: keep`. Switches that remove it from the chart:
  `api.issTechConnect.url: ""` and `global.darkSite: true`.
- **What changed for them:**
  - **Changed: setting `url: ""`, turning `global.darkSite` on, or `helm uninstall` no
    longer deletes the Secret.** It stays in the namespace, unused, until the connection
    is switched on again; the same release then takes it back with its key unchanged.
  - **To really reset the connection** (start over with a new activation code), delete
    the Secret by hand: `kubectl -n <namespace> delete secret api-isstech-connect`, then
    upgrade. A new key is generated, and the old stored enrolment can no longer be
    decrypted.
  - **Installing the chart again under a different release name** in the same namespace
    stops on the kept Secret ("exists and cannot be imported"). Delete it first, as above.
  - The release note of IA-0084 warned that turning `darkSite` on would delete this key;
    that no longer happens from this release on.
- **Where the detail is:** [docs/projects/2026-12-09-dashboard-url-default.md](../docs/projects/2026-12-09-dashboard-url-default.md)
