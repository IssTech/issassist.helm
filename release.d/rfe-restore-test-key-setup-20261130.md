---
release: 2.0.0
date: 2026/11/30
---
### Kasten restore tests: the chart registers its own key, and an account-only chart for other clusters (2026/11/30)

- **What it is:** Two ways to set up the key IssAssist uses for Kasten restore tests
  without copying a token by hand. For the cluster IssAssist runs in, the chart can now
  hand the key to IssAssist, which registers it by itself. For any other Kasten cluster,
  a small chart installs only the restore-test account there — nothing else of IssAssist.
- **Where it is:** `values.yaml` → `kastenConnector.restoreTests.autoRegister` (default
  `false`) and `kastenConnector.restoreTests.autoRegisterCluster` (default empty). New chart
  `restore-test-account/` in this repository:
  `helm upgrade --install issassist-rt ./issassist.helm/restore-test-account -n issassist --create-namespace --set kastenConnector.restoreTests.createNamespace=true`.
- **What changed for them:** nothing unless `autoRegister: true` (and `enabled: true`). Then
  the restore-test token Secret is mounted read-only into the API pod (mode 0440, the pod
  gets `fsGroup: 1000`, or the LLM client key's fsGroup when that is mounted too) and the
  API registers it for the Kasten cluster that is this cluster at every start. **A key pasted
  in the Web UI always wins.** **The Kasten cluster must be registered in IssAssist with exactly this cluster's CA
  certificate (the `ca.crt` of the connector's token Secret); if the API log says none
  matched, correct it or paste the key in the Web UI; if several matched, set
  `autoRegisterCluster` to the cluster's name as shown in IssAssist.** The application
  allow-list is still filled in by a person. An OpenShift SCC that refuses a fixed fsGroup
  will refuse the API pod with `autoRegister` on.
- **Detail:** [docs/projects/2026-11-30-restore-test-key-setup.md](docs/projects/2026-11-30-restore-test-key-setup.md)
