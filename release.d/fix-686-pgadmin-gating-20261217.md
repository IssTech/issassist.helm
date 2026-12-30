---
release: 1.6.0
date: 2026/12/17
---
### Changed: pgAdmin is no longer published on the public hostname, and nothing of it is installed while it is off (isstech-issues#686) (2026/12/17)

- **What it is:** pgAdmin is a database console that IssTech support uses for
  troubleshooting. No part of IssAssist needs it: the API and the TSM agent talk to their
  databases directly. It is switched off by default. Until now, even when it was off, the
  chart still installed its network service, its settings, its certificate, its login
  secret, and a public web address `<your IssAssist address>/pgadmin` that led nowhere.
- **Where it is:** `values.yaml` → `pgAdmin.enabled` (default `false`, unchanged) and
  **`pgAdmin.ingress.enabled`, whose default changes from `true` to `false`**.
- **What changed for them:**
  - **The `/pgadmin` path is no longer published by default.** It is published only when
    both `pgAdmin.enabled` and `pgAdmin.ingress.enabled` are `true`.
  - **To reach pgAdmin without publishing it** (recommended), with `pgAdmin.enabled: true`:
    `kubectl -n <namespace> port-forward svc/pgadmin 8080:5050`, then open
    `http://localhost:8080<basePath>/pgadmin` in a browser on the same machine
    (`<basePath>` is `global.basePath`, empty on most installations). Sign in with
    `global.adminAccount.email`; the password is in the `pgadmin-auth` secret:
    `kubectl -n <namespace> get secret pgadmin-auth -o jsonpath='{.data.password}' | base64 -d`.
  - **To publish it again**, set both keys explicitly:
    `--set pgAdmin.enabled=true --set pgAdmin.ingress.enabled=true`.
  - **With pgAdmin off** (the default), the upgrade removes pgAdmin's service, its two
    settings objects, its internal certificate and the `/pgadmin` web address. None of them
    hold data. Nothing to do. This is true also if you upgrade with `--reuse-values`.
  - **If pgAdmin is on and you upgrade with `--reuse-values`**, the old setting
    `pgAdmin.ingress.enabled: true` is carried over and `/pgadmin` **stays published**.
    To stop publishing it, add **`--set pgAdmin.ingress.enabled=false`** to the upgrade.
  - **pgAdmin's volume and its login secret are kept.** The `pgadmin` volume (since the
    previous change in this release) and now the `pgadmin-auth` secret are never deleted
    by Helm, not on upgrade and not on `helm uninstall`, and both stay on installations
    that already have them, even with pgAdmin off. They belong together: pgAdmin takes its
    password from the secret only the first time it starts, and stores it on the volume.
    A new secret would carry a new password that the kept volume does not accept.
    **If you do not need pgAdmin, delete both yourself:**
    `kubectl -n <namespace> delete pvc pgadmin` and
    `kubectl -n <namespace> delete secret pgadmin-auth`. If pgAdmin is switched on later,
    it starts empty with a new password.
  - **Left behind after the upgrade:** the secret `pgadmin-cert`, which held the internal
    certificate, stays unless your cert-manager is set up to delete certificate secrets
    with their certificate. Nothing uses it. Delete it if you like:
    `kubectl -n <namespace> delete secret pgadmin-cert`.
  - **If your installation uses a public certificate** (`global.ingress.tls.issuerType`
    `cluster` or `issuer`): after the upgrade, **check that
    `kubectl -n <namespace> get certificate ingress-cert` is still there and Ready.** The
    `/pgadmin` web address shared the IssAssist address's certificate, and cert-manager may
    have filed that certificate under the removed `/pgadmin` address, and then removes it
    with that address. **If it is missing**, make cert-manager recreate it for the
    IssAssist address at once:
    `kubectl -n <namespace> annotate ingress issassist-ingress isstech.io/recheck="$(date +%s)" --overwrite`.
    (It would otherwise do so on its next routine pass, which can take hours; until then
    the certificate is not renewed, and on a cert-manager that deletes certificate secrets
    with their certificate, the IssAssist address has no certificate of its own.)
- **Where the detail is:** isstech-issues#686. `scripts/check_pgadmin_gating_render.sh`
  checks on every pull request that pgAdmin renders nothing while it is off, that the web
  address needs both keys, and that no other object changes.
