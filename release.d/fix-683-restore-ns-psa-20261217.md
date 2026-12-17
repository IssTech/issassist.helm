---
release: 1.6.0
date: 2026/12/17
---
### Changed: Kubernetes itself now guards the IBM Storage Protect restore-test namespace (isstech-issues#683) (2026/12/17)

- **What it is:** The namespace `sp-restore-tests`, where the TSM agent starts the IBM
  Storage Protect restore-test pods, now carries Kubernetes Pod Security labels. Kubernetes
  refuses any pod there that is privileged, shares the node's network, processes or
  files, or asks for more than the standard Linux capabilities, whoever tries to create
  it. Until now only the TSM agent's own code kept its pods within those limits.
  Kasten restore tests have had the same protection on their namespace since they
  shipped.
- **Where it is:** `values.yaml` → **`tsmAgent.restoreTests.podSecurity.enforce`**,
  default `baseline`. On the namespace it shows as the labels
  `pod-security.kubernetes.io/enforce: baseline`, plus `warn: restricted` and
  `audit: restricted`. Only rendered where the chart creates the namespace
  (`clusterScoped.create: true`).
- **What changed for them:**
  - Nothing needs doing. The restore-test pods meet the `baseline` level as they are.
  - **Pods already running are not stopped or evicted** when the label arrives. Only
    pods created after the upgrade are checked, so the first restore test after the
    upgrade is the first one Kubernetes checks.
  - Expect a **warning per restore test** from the `restricted` level in the API
    server's responses and an annotation in its audit log. They report, they do not
    block: the restore-test pod runs as root so it can restore each file's owner, which
    `restricted` does not allow.
  - **If restore tests stop starting after this release**, look at the events of the
    restore-test StatefulSet in `sp-restore-tests` for "violates PodSecurity". To rule
    Pod Security out while troubleshooting,
    `--set tsmAgent.restoreTests.podSecurity.enforce=privileged` turns the check off.
    Set it back afterwards and **tell IssTech support** what the event said.
  - Only `baseline` and `privileged` are accepted. Leaving the key out, or an upgrade with
    `--reuse-values` from an older release, gives `baseline`. Any other value stops the
    install, `restricted` too, because it would refuse every restore-test pod.
  - If you create `sp-restore-tests` yourself (`clusterScoped.create: false`), add the
    label by hand:
    `kubectl label namespace sp-restore-tests pod-security.kubernetes.io/enforce=baseline`.
- **Detail:** render checks in `scripts/check_restore_test_pod_security_render.sh`; the
  restore-test pod's own settings in issassist-tsm-agent
  `docs/projects/2026-12-17-sec-685-restore-pod-securitycontext.md`.
