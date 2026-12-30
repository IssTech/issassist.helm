---
release: 1.6.0
date: 2026/12/17
---
### The API runs hardened, and the restore tests' cluster rights are narrowed (#682)

- **What it is:** two hardening changes found by a security review.
  - **The API runs locked down.** The API container now runs as the non-root user
    1000, with no Linux capabilities and no way to gain privileges. It uses the
    runtime's default seccomp profile, and its root filesystem is read-only. Before,
    the API ran without these limits, and it ran as non-root only because the image
    said so.
  - **The IBM Storage Protect restore tests get only the rights they use.** These
    tests run in the namespace `sp-restore-tests`. The tsm-agent's rights there were
    "any verb" on Deployments, pods, pod logs, pod exec, PersistentVolumeClaims,
    PersistentVolumes and ConfigMaps. Now the agent can do only what a restore test
    does: create, read and delete the test's Deployment or StatefulSet (the agent
    1.5.0 uses a StatefulSet, newer builds a Deployment, and both are allowed; for a
    StatefulSet the agent may also list and watch it); list and watch its pods;
    read a pod's log; exec into a pod; create and delete the test's ConfigMap. It has
    no rights on PersistentVolumeClaims or PersistentVolumes. The test pod's volume
    is created by Kubernetes itself.
- **Where it is:**
  - `values.yaml` → `api.securityContext`, the new key. It applies to the `api`
    Deployment.
  - The ClusterRole `sp-restore-tester`. It is bound only in `sp-restore-tests`.
- **What changed for them:**
  - **The API pod gets two small volumes, and nothing to set up.** `/app/data` holds
    the copies of the API's certificates and is kept in memory, 16 MiB at most.
    `/tmp` holds temporary files and is on the node's disk, as before. These two
    directories, and the support package volume when `support.packages` is on, are
    the only places the API writes. Nothing on them is kept between restarts, and
    nothing was kept before either.
  - **The API now writes its private key copy to memory, not the node's disk**, and the
    copy is readable only by the API's user from the moment it is created. Before, it
    was briefly readable by every user in the container while the API started.
  - **If anything at your site writes into the API container**, for example your own
    tooling that copies a file into it, set
    `api.securityContext.readOnlyRootFilesystem: false`. Every other key stays as it
    is. With a plain `helm upgrade`, the API restarts once to take on the new
    settings.
  - **To loosen one key, set only that key in your own values.** Every other key keeps
    its hardened value. To remove a key, set it to an empty string, for example
    `runAsUser: ""` if your platform assigns the user ID itself. Setting a key to
    `null` does not remove it, because Helm discards `null` values.
  - **An upgrade with `--reuse-values` gets the hardened settings too**, also when you
    add one key with `--set`. It does not run unlocked because the key is missing.
  - **A value that is not `true` or `false`**, such as a quoted `"false"`, stops the
    install or upgrade with a message naming the key.
  - **Restore tests of IBM Storage Protect on Kubernetes**: nothing to do. If a restore
    test ever fails with `Forbidden` in its log, report it to IssTech with that log
    line, because it names the right that is missing.
- **Where the detail is:** isstech-issues#682. `scripts/check_api_security_context_render.sh`
  holds the hardened settings and the exact rights, and CI runs it on every pull request.
