# Restore-test key setup: autoRegister and the account-only chart (2026/11/30)

Mockup (gate ①): [`docs/mockups/2026-11-30-restore-test-key-setup.html`](../mockups/2026-11-30-restore-test-key-setup.html),
**R1–R5 approved by the owner 2026/11/30**. Branch `rfe/restore-test-key-setup-20261130`
here and in issassist-api, whose
[`docs/projects/2026-11-30-restore-test-key-setup.md`](https://github.com/IssTech/issassist-api/blob/review/docs/projects/2026-11-30-restore-test-key-setup.md)
is the main engineering record (how the API finds "this cluster", the checks, the source
column).

## R1 — `kastenConnector.restoreTests.autoRegister`

| key | default | |
|---|---|---|
| `restoreTests.autoRegister` | `false` | only an explicit `true`, and only with `restoreTests.enabled: true` |
| `restoreTests.autoRegisterCluster` | `""` | the Kasten cluster's name in IssAssist, to choose when several registered clusters have exactly this cluster's CA (it must have it too); empty: the one that has it |

On, the chart adds — and only then; off renders byte-identical to before (checked by
`scripts/check_restore_test_autoregister_render.sh`, and by hand for the default, staging-like,
all-optional, restore-tests-on and LLM-clientTls renders against `review` at 916eb94):

* to the API Deployment: volume `restore-test-key` from Secret `<serviceAccountName>-token`
  with **only** `token` and `ca.crt` (never the Secret's `namespace` key), `defaultMode: 0440`,
  mounted read-only at `/etc/issassist-restore-test-key`; not `optional`, so the pod waits for
  the token controller rather than starting without the key; the pod `fsGroup` (1000, the
  image's `issassist` group, or `aiAnalysis.providers.local.clientTls.fsGroup` when that key
  is mounted too — one fsGroup for the pod, `issassist.apiFsGroup`); and the annotation
  `checksum/kasten-rt-auto-register` so a change of `autoRegisterCluster` restarts the API;
* to the `issassist-kasten` ConfigMap: `IA_KASTEN_RT_AUTO_REGISTER`, `…_TOKEN_FILE`,
  `…_CA_FILE`, `…_IDENTITY` (`system:serviceaccount:<release namespace>:<serviceAccountName>`)
  and `…_CLUSTER`.

The token is never a value, an env var or a ConfigMap entry: only a path. Both the mount
and the identity come from one helper (`issassist.restoreTestAutoRegister`) that defaults
the ServiceAccount name exactly as `templates/kasten/restore-tests.yaml` does, so they cannot
name different Secrets.

Staging values:

```yaml
kastenConnector:
  restoreTests:
    enabled: true
    namespace: issassist-restore-test
    autoRegister: true
    # autoRegisterCluster: issassist-staging   # only if the CA match does not find it
```

## R4 — the account-only chart: a separate chart, not an `accountOnly` flag

The mockup sketched `--set kastenConnector.restoreTests.accountOnly=true` on the main chart.
Evaluated, and rejected in favour of a small chart of its own, **`restore-test-account/`**:

| | flag on the main chart | separate chart (chosen) |
|---|---|---|
| what has to change | ~50 of the 80 templates have no gate at all (accounts, certificates, configmaps, services, the Postgres/Valkey dependencies…) and `kubernetes-secret-generator` is an always-installed subchart with no condition. Every one needs `and (not accountOnly)` | one new directory; the main chart is untouched apart from `.helmignore` |
| failure mode | **fail-open**: the next template that forgets the gate installs part of IssAssist on a customer's remote Kasten cluster | a template change that is not copied is caught by CI (`cmp` of the two files, render equality, equal versions) |
| what the remote cluster gets | whatever the flag forgot | exactly `templates/kasten/restore-tests.yaml`: Namespace (createNamespace), ServiceAccount, token Secret, RoleBindings/Role/ClusterRole/ClusterRoleBinding, deny-all NetworkPolicies, ResourceQuota, LimitRange — all of which the API's preflight requires |

Its only template is a byte-identical copy of `templates/kasten/restore-tests.yaml` (a
symlink was considered: Helm follows them, but a Windows checkout or a tarball tool may
not, and the render would then fail on a customer's machine rather than in CI). Its values
use the same keys (`kastenConnector.restoreTests.*`) with `enabled: true`, so one values
file works for both. It is excluded from the main chart's package (`.helmignore`) and has its
own `helm lint --strict` and kubeconform pass in `.github/workflows/chart.yml`.

The command for the Web UI's *Another Kasten cluster* tab (the chart is installed from a
clone, like the main chart; there is no OCI chart registry today):

```shell
git clone https://github.com/IssTech/issassist.helm
helm upgrade --install issassist-rt ./issassist.helm/restore-test-account \
  -n issassist --create-namespace \
  --set kastenConnector.restoreTests.createNamespace=true
kubectl -n issassist get secret issassist-restore-test-token \
  -o jsonpath='{.data.token}' | base64 -d
```

Release namespace `issassist` holds the ServiceAccount and the token; the restore-test
namespace (`issassist-restore-test`) never does (security review H1). The template refuses
the release namespace, `default`, `kube-*` and `kasten-io` as the restore-test namespace.

## R5

Nothing here touches the allow-list; it stays a manual step in IssAssist.

## Tests (gate ②)

* `scripts/check_restore_test_autoregister_render.sh` — 24 checks.
* `scripts/check_restore_test_account_render.sh` — 18 checks.
* Fail-first: 12 deliberate breakages (mode 0444, mount not read-only, the whole Secret
  mounted, no fsGroup, env missing, wrong identity namespace, a truthy switch, on without
  enabled, checksum always, a drifted copy, a drifted version, an extra ConfigMap in the
  account chart) — each turned at least one check red.
