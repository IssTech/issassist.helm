---
release: 1.6.0
date: 2026/12/17
---
### Decommissioning an installation: revoke its image key, then delete the pull Secret (#653)

- **What it is:** what to do with the image-pull key IssTech manages (#643) when an
  installation is taken out of service, and what to expect right after an installation is
  enrolled. Documentation only; nothing in the chart changes.
- **Where it is:** the IssTech Dashboard (**Installationer → Image-nycklar → Dra in**), and
  the Secret `isstech-managed-pull` that `imageCredentials.managedByIssTech` creates in the
  release namespace and in `sp-restore-tests`.
- **What changed for them:**
  - **When an installation is decommissioned, revoke its key in the Dashboard first:
    Installationer → Image-nycklar → Dra in.** Uninstalling does not revoke it: the key stays
    valid until it is revoked or the installation loses its entitlement.
  - **Then delete the Secret `isstech-managed-pull` in the release namespace and in
    `sp-restore-tests`:**
    **`kubectl -n <release namespace> delete secret isstech-managed-pull`** and
    **`kubectl -n sp-restore-tests delete secret isstech-managed-pull`**.
    **`helm uninstall` leaves this Secret behind by design** (it is a hook object, created
    once so that upgrades and rollbacks never empty it).
  - **Right after an immediate enroll, the notification bell may show a key warning for up
    to a day, until the next poll.** The warning clears by itself after the next daily
    exchange with the Dashboard; it does not mean the enroll failed.
- **Where the detail is:** [docs/projects/2026-12-14-managed-pull-key.md](../docs/projects/2026-12-14-managed-pull-key.md)
  (section "Decommissioning an installation").
