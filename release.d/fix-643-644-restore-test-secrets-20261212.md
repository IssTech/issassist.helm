---
release: 1.6.0
date: 2026/12/12
---
### IBM Storage Protect restore tests: a pinned client image with a pull Secret, and the proxy password in a Secret (#643, #644) (2026/12/12)

- **What it is:** The restore-test pods in `sp-restore-tests` run IBM's backup-archive
  client. The chart now names that image by digest and gives the pods a registry Secret
  to pull it with, in the same way it does for IBM Bob's run pods. The agent now keeps
  each restore test's proxy node password in its own Secret in that namespace, instead
  of in the pod's Deployment, and the chart gives it the right to do so.
- **Where it is:** `values.yaml`:
  - `tsmAgent.restoreTests.image`, default
    `ghcr.io/isstech/tsm-client-docker@sha256:f01d21e4bc97c67cd6d7e2b5416589b5f63032c89c27737245f8b712c683038d`
    (what `latest` named on 2026/12/12). An image by tag is refused at install.
  - `tsmAgent.restoreTests.imagePullSecret`, default `""`: the release's pull Secret
    (`imageCredentials`). A name uses that Secret; `none` pulls without one.

  Both reach the agent as `IA_K8S_RESTORE_TEST_IMAGE` and
  `IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET` on its Deployment. In `sp-restore-tests`, with
  `clusterScoped.create` (as before):
  - a Secret `isstech-repository-auth`, rendered from `imageCredentials`;
  - a Role and RoleBinding `sp-restore-test-secrets` that let the `tsm-agent`
    ServiceAccount create and delete Secrets there, and nothing else. It cannot read or
    list them through the Kubernetes API.
- **What changed for them:**
  - **Nothing to do for the proxy node password.** Each restore test registers its own
    temporary proxy node with a fresh random password and removes it when the test
    ends; a test interrupted by the upgrade is cleaned up the same way. The next run
    gets a new node and a new password, stored in the new form.
  - **If you use `imageCredentials.existingSecret`, create a Secret of the same name in
    `sp-restore-tests` too:**
    `kubectl -n sp-restore-tests create secret generic <name> --type=kubernetes.io/dockerconfigjson --from-file=.dockerconfigjson=<path to a Docker config.json for ghcr.io>`.
    Without it, restore test pods fail with `ImagePullBackOff`. The same applies to a
    name set in `tsmAgent.restoreTests.imagePullSecret`. With the chart's own
    `imageCredentials`, nothing needs doing.
  - **Running restore-test deployments are recreated.** The agent's Deployment restarts
    with this release, so a restore test running at that moment ends as an interrupted
    test and is cleaned up. The next run creates its Deployment in the new form.
  - Upgrade the chart and the agent together: the agent of this release needs the new
    Secrets permission to start a Kubernetes restore test.
  - The client image is pulled `IfNotPresent`, not `Always`.
  - The package `tsm-client-docker` is still public. Making it private is a later step,
    after this release is installed at customers.
- **Detail:** [issassist-tsm-agent docs/projects/2026-12-12-sec-643-644-restore-test-secrets.md](https://github.com/IssTech/issassist-tsm-agent/blob/review/docs/projects/2026-12-12-sec-643-644-restore-test-secrets.md)
