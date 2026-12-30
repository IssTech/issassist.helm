---
release: 1.6.0
date: 2026/12/09
---
### The IssTech Dashboard address is set by default (IA-0084, #621)

- **What it is:** every installation now knows where IssTech's Dashboard is, so
  *Test connection* and *Ask IssTech* on the Reporting and IssTech connection pages work
  without anyone editing the Helm values first. Until now the address was empty by
  default, and *Test connection* stopped at once with "no IssTech Dashboard address".
- **Where it is:** `values.yaml`, `api.issTechConnect.url`, now
  `https://dashboard.int.isstech.io`. It reaches the API as `IA_DASHBOARD_URL`, together
  with the `api-isstech-connect` Secret (activation code and the generated key that
  protects the stored credential).
- **What changed for them:**
  - **Default changed: an installation that deliberately had an empty address becomes
    Online on upgrade. To keep the connection off, set `api.issTechConnect.url: ""`
    explicitly in your values.**
  - The address alone sends nothing. Until someone enters an activation code or presses
    *Ask IssTech* (and IssTech approves), the API only logs "not registered"; *Test
    connection* contacts the address only when someone clicks it.
  - **A Dark Site (`global.darkSite: true`) never gets an address, also when `url` is set
    explicitly.** Nothing of the connection is rendered: no `IA_DASHBOARD_*` variables and
    no `api-isstech-connect` Secret. Like the AI provider rules, anything other than a
    literal `darkSite: false` counts as dark.
  - **An installation that has `global.darkSite: true` and an address set today loses the
    connection on upgrade, and with it the `api-isstech-connect` Secret and its generated
    key.** If such an installation is enrolled and should stay so, set `darkSite: false`
    before upgrading; otherwise switching back later needs a new activation code from
    IssTech.
  - **Upgrades with `helm upgrade --reuse-values` keep the previous release's values and do
    not pick up this default.** Upgrade from your values file (`-f`), or set the address
    with `--set api.issTechConnect.url=https://dashboard.int.isstech.io`.
  - A custom address works as before.
- **Where the detail is:** [docs/projects/2026-12-09-dashboard-url-default.md](../docs/projects/2026-12-09-dashboard-url-default.md)
