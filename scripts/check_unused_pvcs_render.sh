#!/usr/bin/env bash
# Render check: the chart creates no PersistentVolumeClaim that nothing mounts (found in
# helm#70). Run from the chart root:
#   bash scripts/check_unused_pvcs_render.sh
# Checked for the defaults, the defaults with pgAdmin on, and every ci/*-values.yaml set:
#   * Generic: every rendered PVC is mounted by a pod template in the same render
#     (Deployment, StatefulSet, DaemonSet, Job, CronJob), so an unmounted claim cannot
#     come back unnoticed.
#   * webgui-static-files is gone, and the webgui Deployment mounts no claim.
#   * The pgadmin PVC renders exactly when the pgadmin Deployment does, keeps its spec
#     (ReadWriteOnce, 5Gi) and carries helm.sh/resource-policy: keep, so Helm never
#     deletes the volume behind pgAdmin's saved settings.
#   * The source of the webgui Deployment no longer carries the commented-out mount.
#
# The other half of the pgAdmin rule, "an existing pgadmin PVC is still rendered when
# pgAdmin is off", depends on `lookup`, which finds nothing under `helm template`. It is
# checked against a real API server with --live (manual, not in CI):
#   bash scripts/check_unused_pvcs_render.sh --live <kube-context> <scratch-namespace>
# --live creates a PVC named pgadmin in the scratch namespace, renders with
# --dry-run=server (lookup reads the cluster; nothing is applied), and deletes the PVC.
# Use a throwaway cluster (k3s, kind, k3d; never staging) with the cert-manager CRDs
# installed: Helm maps every rendered kind against the server, so the render fails
# without them. The namespace must exist; only the pgadmin PVC is created there.
set -u
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

if [ "${1:-}" = "--live" ]; then
  ctx=${2:?kube context}; ns=${3:?scratch namespace}
  k() { kubectl --context "$ctx" -n "$ns" "$@"; }
  if k get pvc pgadmin >/dev/null 2>&1; then
    echo "FAIL a PVC named pgadmin already exists in $ns; use an empty scratch namespace"; exit 1
  fi
  trap 'k delete pvc pgadmin --ignore-not-found --wait=false >/dev/null' EXIT
  render() {  # prints keep, nokeep or nothing; fails when helm fails
    local m
    m=$(helm template t . --namespace "$ns" --kube-context "$ctx" --dry-run=server "$@") || return 1
    python3 -I -c '
import sys, yaml
for d in yaml.safe_load_all(sys.stdin):
    if d and d["kind"] == "PersistentVolumeClaim" and d["metadata"]["name"] == "pgadmin":
        print("keep" if (d["metadata"].get("annotations") or {}).get("helm.sh/resource-policy") == "keep" else "nokeep")' <<<"$m"
  }
  r=$(render) || { bad "live: render failed before the PVC exists"; exit 1; }
  [ -z "$r" ] && ok "live: pgAdmin off, no pgadmin PVC in the cluster: not rendered" \
    || bad "live: pgAdmin off, no pgadmin PVC in the cluster: rendered ($r)"
  sed "s/NAMESPACE/$ns/" <<'EOF' | k apply -f - >/dev/null || { bad "live: could not create the test PVC"; exit 1; }
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: pgadmin
  # As an earlier chart left it: owned by this release (release name t, as rendered).
  labels: {app.kubernetes.io/managed-by: Helm}
  annotations: {meta.helm.sh/release-name: t, meta.helm.sh/release-namespace: NAMESPACE}
spec:
  accessModes: [ReadWriteOnce]
  resources: {requests: {storage: 5Gi}}
EOF
  r=$(render) || { bad "live: render failed with the PVC present"; exit 1; }
  [ "$r" = keep ] && ok "live: pgAdmin off, pgadmin PVC exists: still rendered, with keep" \
    || bad "live: pgAdmin off, pgadmin PVC exists: expected rendered with keep, got '${r:-absent}'"
  r=$(render --set pgAdmin.enabled=true) || { bad "live: render failed with pgAdmin on"; exit 1; }
  [ "$r" = keep ] && ok "live: pgAdmin on, pgadmin PVC exists: rendered, with keep" \
    || bad "live: pgAdmin on: expected rendered with keep, got '${r:-absent}'"
  exit $fail
fi

if grep -nE 'static-files|webgui-static-files' templates/issassist/webgui/deployment.yaml; then
  bad "source: webgui deployment.yaml still mentions the static-files claim"
else
  ok "source: webgui deployment.yaml has no static-files claim, live or commented out"
fi

until="aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)"
sets=("default:" "default-pgadmin-on:--set pgAdmin.enabled=true")
for f in ci/*-values.yaml; do sets+=("$(basename "$f" -values.yaml):-f $f --set-string $until"); done

for set in "${sets[@]}"; do
  name=${set%%:*}
  read -ra args <<<"${set#*:}"
  if ! out=$(helm template t . --namespace issassist "${args[@]}" 2>&1); then
    bad "$name: helm template failed: $(head -3 <<<"$out")"; continue
  fi
  # python prints ok/FAIL lines itself; its exit code is the verdict.
  if ! python3 -I -c '
import sys, yaml
name = sys.argv[1]
docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
pvcs = {d["metadata"]["name"]: d for d in docs if d["kind"] == "PersistentVolumeClaim"}
fail = False
def check(cond, msg):
    global fail
    print(("ok   " if cond else "FAIL ") + f"{name}: {msg}")
    fail |= not cond
def pod_spec(d):
    s = d.get("spec", {})
    if d["kind"] == "CronJob":
        s = s.get("jobTemplate", {}).get("spec", {})
    return s.get("template", {}).get("spec")
mounted, by_kind = set(), {}
for d in docs:
    ps = pod_spec(d) if d["kind"] in ("Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob") else None
    if not ps:
        continue
    claims = {v["persistentVolumeClaim"]["claimName"] for v in ps.get("volumes") or []
              if "persistentVolumeClaim" in v}
    mounted |= claims
    by_kind[(d["kind"], d["metadata"]["name"])] = claims
for n in pvcs:
    check(n in mounted, f"PVC {n} is mounted by a pod template")
check("webgui-static-files" not in pvcs, "no webgui-static-files PVC")
web = by_kind.get(("Deployment", "webgui"))
if web is not None:
    check(not web, f"webgui Deployment mounts no claim ({sorted(web)})")
has_dep = ("Deployment", "pgadmin") in by_kind
has_pvc = "pgadmin" in pvcs
check(has_pvc == has_dep,
      f"pgadmin PVC rendered iff pgadmin Deployment is (PVC: {has_pvc}, Deployment: {has_dep})")
if name == "default":
    check(not has_dep and "pgadmin" not in pvcs, "defaults (pgAdmin off): no pgadmin PVC")
if name == "default-pgadmin-on":
    check(has_dep and "pgadmin" in pvcs, "pgAdmin on: pgadmin PVC rendered")
if "pgadmin" in pvcs:
    p = pvcs["pgadmin"]
    ann = p["metadata"].get("annotations") or {}
    check(ann.get("helm.sh/resource-policy") == "keep", "pgadmin PVC has helm.sh/resource-policy: keep")
    spec = p["spec"]
    check(spec.get("accessModes") == ["ReadWriteOnce"]
          and spec.get("resources", {}).get("requests", {}).get("storage") == "5Gi",
          f"pgadmin PVC spec unchanged (ReadWriteOnce, 5Gi): {spec}")
sys.exit(1 if fail else 0)
' "$name" <<<"$out"; then fail=1; fi
done
exit $fail
