#!/usr/bin/env bash
# Render check for isstech-issues#682 (follow-up to helm#68): every single-pod Deployment
# on a ReadWriteOnce PersistentVolumeClaim is `strategy: Recreate`. Run from the chart root:
#   bash scripts/check_rwo_recreate_render.sh
# The default RollingUpdate starts the new pod before the old one stops. On another node
# it stays Pending on a Multi-Attach error and `helm upgrade --wait` times out; on the
# same node two processes open one data directory. Recreate stops the old pod first.
#
# Checked for the defaults and for every ci/*-values.yaml set:
#   * The seven named Deployments (both Postgres + both Valkey of api/tsm-agent, superset's
#     Postgres + Valkey, pgAdmin) are exactly {"type": "Recreate"} and one replica, when
#     the set renders them; ci/all-optional-values.yaml must render all seven.
#   * Generic: any Deployment that mounts a chart-rendered ReadWriteOnce PVC has one
#     replica and Recreate, so a new one (or webgui's commented-out static-files claim
#     coming back with replicas: 3) fails here rather than at an upgrade.
#   * Every other Deployment's strategy is pinned below: this change touched none of them.
# The api Deployment's own RWO case (support.packages.accessMode) is in
# check_support_packages_render.sh.
set -u
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

until="aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)"
sets=("default:")
for f in ci/*-values.yaml; do sets+=("$(basename "$f" -values.yaml):-f $f --set-string $until"); done

for set in "${sets[@]}"; do
  name=${set%%:*}
  read -ra args <<<"${set#*:}"
  if ! out=$(helm template t . --namespace issassist "${args[@]}" 2>&1); then
    bad "$name: helm template failed: $(head -3 <<<"$out")"; continue
  fi
  # python prints ok/FAIL lines itself; its exit code is the verdict.
  if ! python3 -I -c '
import json, sys, yaml
name = sys.argv[1]
recreate = ["api-postgres", "api-valkey", "tsm-agent-postgres", "tsm-agent-valkey",
            "superset-postgres", "superset-valkey", "pgadmin"]
# Every other Deployment, as on review before this change (None = Kubernetes default,
# RollingUpdate). secret-generator is the vendored subchart, Recreate upstream.
others = {"secret-generator": {"type": "Recreate"}, "api": None, "tsm-agent": None,
          "webgui": None, "superset": None, "superset-worker": None,
          "superset-celerybeat": None, "superset-flower": None, "superset-ws": None}
docs = [d for d in yaml.safe_load_all(sys.stdin) if d]
pvc = {d["metadata"]["name"]: d["spec"].get("accessModes", []) for d in docs
       if d["kind"] == "PersistentVolumeClaim"}
deps = {d["metadata"]["name"]: d for d in docs if d["kind"] == "Deployment"}
fail = False
def check(cond, msg):
    global fail
    print(("ok   " if cond else "FAIL ") + f"{name}: {msg}")
    fail |= not cond
def strat(d): return json.dumps(d["spec"].get("strategy"), sort_keys=True)
if name == "all-optional":
    missing = [n for n in recreate if n not in deps]
    check(not missing, f"renders all seven RWO Deployments (missing: {missing})")
for n in recreate:
    if n not in deps:
        print(f"skip {name}: {n} not rendered in this set"); continue
    st, reps = strat(deps[n]), deps[n]["spec"].get("replicas")
    check(st == json.dumps({"type": "Recreate"}), f"{n} strategy is exactly Recreate ({st})")
    check(reps == 1, f"{n} has one replica ({reps})")
for n, d in deps.items():
    vols = d["spec"]["template"]["spec"].get("volumes") or []
    rwo = [v["persistentVolumeClaim"]["claimName"] for v in vols if "persistentVolumeClaim" in v
           and "ReadWriteOnce" in pvc.get(v["persistentVolumeClaim"]["claimName"], [])]
    if rwo:
        reps, st = d["spec"].get("replicas"), (d["spec"].get("strategy") or {}).get("type")
        check(n in recreate or n == "api", f"{n} mounts RWO {rwo} and is covered by this check")
        check(reps == 1, f"{n} mounts RWO {rwo} with one replica ({reps})")
        check(st == "Recreate", f"{n} mounts RWO {rwo} and is Recreate ({st})")
    elif n not in recreate:
        check(n in others, f"{n} is a known Deployment (a new one must be added to this check)")
        if n in others:
            exp = json.dumps(others[n], sort_keys=True)
            check(strat(d) == exp, f"{n} strategy unchanged ({strat(d)})")
sys.exit(1 if fail else 0)
' "$name" <<<"$out"; then fail=1; fi
done
exit $fail
