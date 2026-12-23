---
release: 1.6.0
date: 2026/12/23
---
### IssTech's images are pinned by digest, and can be pulled from IssTech's own registry (isstech-issues#643)

- **What it is:** every private IssAssist image the chart runs is now named by its digest,
  the fingerprint of its exact contents, so what a node runs is exactly what IssTech
  built, whichever registry or mirror delivers it. A new setting chooses where IssTech's
  images are pulled from: GitHub's registry as today, or IssTech's own registry
  `registry.isstech.io`, where each installation logs in with the image key IssTech
  manages for it (the `isstech-managed-pull` Secret, added earlier in 1.6.0).
- **Where it is:** `values.yaml`:
  - `imageCredentials.imageRegistry` (new, default `ghcr.io`). Every image reference that
    starts with `ghcr.io/isstech/` (`api.image`, `webGUI.image`, `tsmAgent.image` and
    `tsmAgent.restoreTests.image`) is pulled from `<imageRegistry>/isstech/…` instead,
    with the same digest. **Any other reference, such as your own mirror, is never
    changed.** A value that is not a lowercase hostname[:port] stops the render with a
    message.
  - With `imageRegistry` set to the managed registry (`imageCredentials.managedRegistry`,
    default `registry.isstech.io`), the pods list `isstech-managed-pull` first, and the IBM
    Storage Protect restore-test pods in `sp-restore-tests` pull with it; the chart then
    renders no copy of `isstech-repository-auth` there. This needs
    `imageCredentials.managedByIssTech: true` (the render stops otherwise).
    `tsmAgent.restoreTests.imagePullSecret`, when you set it, still wins.
    **With `clusterScoped.create: false` you create `sp-restore-tests` yourself, and the
    chart does not put `isstech-managed-pull` there: keep `imageRegistry: ghcr.io`, or set
    `tsmAgent.restoreTests.imagePullSecret` to a Secret there that can log in to the
    managed registry.**
  - `imageCredentials.managedRegistry: ghcr.io` is now refused: the managed key is only
    ever for IssTech's registry, never for the host your own credential is for.
  - With `imageRegistry: ghcr.io` (the default) nothing changes: your own pull Secret
    (`imageCredentials.existingSecret` or `isstech-repository-auth`) comes first and the
    managed one second, as before.
  - `api.image`, `webGUI.image` and `tsmAgent.image` now ship as
    `ghcr.io/isstech/issassist-<component>:<build>@sha256:<digest>` (API 1.5.0-695, web GUI
    1.5.0-537, TSM agent `sha-339a714`). The tag in front of the digest names the build; the
    digest is what is pulled.
  - The API is given the two images it reports on (`IA_API_IMAGE`, `IA_RESTORE_TEST_IMAGE`)
    so the IssTech Dashboard can see which installations still pull the restore-test image
    from the old public package (issassist-api, same release).
- **What changed for them:**
  - **Digests are now required for overrides.** `api.image`, `webGUI.image` and
    `tsmAgent.image` set to a tag alone (`…:1.6.0-12`) stop the render with
    "`<key>` must be pinned by digest". `tsmAgent.restoreTests.image` already required
    one. Find a digest with `docker buildx imagetools inspect <image>:<tag>` (or
    `crane digest <image>:<tag>`) and write `<image>:<tag>@sha256:<digest>`. This also
    applies to your own mirror and to the Dark Site offline bundle's images.
  - **An upgrade with `--reuse-values` keeps the old tag-only images and stops the
    render.** Either set the three images by digest on the command line, or upgrade with
    `--reset-then-reuse-values` (Helm 3.14 or later) so the chart's new pinned defaults
    apply and your own overrides are kept.
  - **`imageRegistry` stays `ghcr.io` until the cut-over release.** Nothing is pulled from
    `registry.isstech.io` by default yet. When that release moves the default, outbound
    HTTPS to `registry.isstech.io` will be required; **if you use your own GitHub token,
    set `imageCredentials.imageRegistry: ghcr.io`** to keep pulling from GitHub.
  - The NOTES warning about an agent image of another release (#646) now reads the tag in
    front of the digest; the chart's own pinned agent image never warns.
  - Not moved: the Kasten restore-test probe image (public, pulled without a Secret) and
    IBM Bob's runner images (pinned by the run namespace's admission policy). They stay
    where you name them.
- **Where the detail is:** issassist-dashboard
  `docs/projects/2026-12-18-registry-proxy-plan.md` (§2 "Customer Helm values", §4,
  §5 step 3), and `docs/projects/2026-12-14-managed-pull-key.md` in this repository.
  Checked by `scripts/check_image_registry_render.sh`.
