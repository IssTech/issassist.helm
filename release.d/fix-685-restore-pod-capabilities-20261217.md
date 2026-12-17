---
release: 1.6.0
date: 2026/12/17
---
### New: choose the Linux capabilities of the IBM Storage Protect restore-test pods (isstech-issues#685) (2026/12/17)

- **What it is:** The TSM agent now starts each IBM Storage Protect restore-test pod
  locked down. The pod cannot gain privileges, it runs under the runtime's standard
  seccomp filter, and it drops every Linux capability. It gets back only the ones a
  restore uses to put files back as they were. This chart setting chooses which ones.
- **Where it is:** `values.yaml` → **`tsmAgent.restoreTests.capabilities`**, default
  `[CHOWN, DAC_OVERRIDE, FOWNER, FSETID, MKNOD, SETFCAP]`. It reaches the agent as
  `IA_K8S_RESTORE_TEST_CAPABILITIES`. Only these thirteen upper-case names are
  accepted, the ones Kubernetes Pod Security "baseline" allows: `AUDIT_WRITE`,
  `CHOWN`, `DAC_OVERRIDE`, `FOWNER`, `FSETID`, `KILL`, `MKNOD`, `NET_BIND_SERVICE`,
  `SETFCAP`, `SETGID`, `SETPCAP`, `SETUID`, `SYS_CHROOT`. The chart refuses to render
  any other name, `ALL` included.
- **What changed for them:**
  - Nothing needs doing. The default is what the agent uses on its own.
  - **If IBM Storage Protect restore tests fail after this release** with "permission
    denied" or "operation not permitted", or the restore-test pod never becomes ready,
    add the capability the error points to. For example:
    `--set 'tsmAgent.restoreTests.capabilities={CHOWN,DAC_OVERRIDE,FOWNER,FSETID,MKNOD,SETFCAP,SETUID}'`.
    The list replaces the default, so repeat the names you keep. Listing all thirteen
    is the widest the pod can be. **Tell IssTech support** which capability was
    missing, so the default can be fixed for everyone.
  - An empty list (`capabilities: []` in a values file) gives back none. This is
    tighter, but a restore then cannot set file owners or permissions.
  - An upgrade with `--reuse-values` from a release without the key passes nothing,
    and the agent uses its default, the same list.
  - This needs the TSM agent of this release (issassist-tsm-agent, #685). An older
    agent ignores the variable, and its pods keep their old, unrestricted form.
- **Detail:** issassist-tsm-agent `docs/projects/2026-12-17-sec-685-restore-pod-securitycontext.md`;
  render checks in `scripts/check_restore_test_capabilities_render.sh`.
