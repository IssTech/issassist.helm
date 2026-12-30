#!/usr/bin/env bash
# Render check: pgAdmin renders nothing while it is off, and its Ingress needs two keys
# (isstech-issues#686). Run from the chart root:
#   bash scripts/check_pgadmin_gating_render.sh
#
# Until 1.6.0 the pgAdmin Service, both ConfigMaps, the Certificate, the pgadmin-auth
# Secret and the Ingress rendered with pgAdmin.enabled: false, and the Ingress, gated on
# pgAdmin.ingress.enabled alone (default true), published /pgadmin with no backend.
#
# Checked for the defaults, pgAdmin on with and without its Ingress, pgAdmin off with
# pgAdmin.ingress.enabled: true (what `helm upgrade --reuse-values` keeps from an older
# release), and every ci/*-values.yaml set:
#   * values.yaml: pgAdmin.enabled and pgAdmin.ingress.enabled both default to false.
#   * pgAdmin off: no pgAdmin object at all. (The pgadmin PVC also renders while off when
#     one already exists in the cluster, via `lookup`; so does the pgadmin-auth Secret.
#     `helm template` cannot see the cluster, so both are absent here. The lookup half
#     is checked by check_unused_pvcs_render.sh --live and by a server dry run.)
#   * pgAdmin on: Deployment, Service, both ConfigMaps, Certificate, PVC and the
#     pgadmin-auth Secret, the PVC and the Secret with helm.sh/resource-policy: keep.
#   * The Ingress renders only when pgAdmin.enabled AND pgAdmin.ingress.enabled are true,
#     and then routes <basePath>/pgadmin to Service pgadmin port 5050.
#   * Every object whose name contains "pgadmin" is one of the known pgAdmin objects,
#     so a new one cannot escape the gate unnoticed.
#   * Switching pgAdmin on or off changes no other object in any set.
#
# Against another revision of the chart (manual; e.g. before merging):
#   bash scripts/check_pgadmin_gating_render.sh --base origin/review
# also renders <ref> (git archive, nothing checked out) with the same arguments and
# checks that every non-pgAdmin object is identical, and that the pgAdmin objects that
# render in both are identical except for the keep annotation on pgadmin-auth.
set -u
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }

base=""
if [ "${1:-}" = "--base" ]; then
  ref=${2:?git ref}
  base=$(mktemp -d)
  trap 'rm -rf "$base"' EXIT
  git archive "$ref" | tar -x -C "$base" || { echo "FAIL could not extract $ref"; exit 1; }
fi

if python3 -I -c '
import sys, yaml
v = yaml.safe_load(open("values.yaml"))["pgAdmin"]
sys.exit(0 if v.get("enabled") is False and v.get("ingress", {}).get("enabled") is False else 1)'; then
  ok "values.yaml: pgAdmin.enabled and pgAdmin.ingress.enabled default to false"
else
  bad "values.yaml: pgAdmin.enabled and pgAdmin.ingress.enabled must both default to false"
fi

until="aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)"
sets=("default:"
      "default-pgadmin-on:--set pgAdmin.enabled=true"
      "default-pgadmin-on-ingress-on:--set pgAdmin.enabled=true --set pgAdmin.ingress.enabled=true"
      "default-pgadmin-off-ingress-on:--set pgAdmin.ingress.enabled=true")
for f in ci/*-values.yaml; do sets+=("$(basename "$f" -values.yaml):-f $f --set-string $until"); done

# The pgAdmin objects, and whether each one needs the Ingress key as well.
check_py='
import json, sys, yaml
name, mode = sys.argv[1], sys.argv[2]
renders = json.load(sys.stdin)
known = {("Deployment", "pgadmin"), ("Service", "pgadmin"), ("ConfigMap", "pgadmin-config"),
         ("ConfigMap", "pgadmin-servers-config"), ("Certificate", "pgadmin-cert"),
         ("Secret", "pgadmin-auth"), ("PersistentVolumeClaim", "pgadmin"),
         ("Ingress", "pgadmin-ingress")}
def objs(text):
    return {(d["kind"], d["metadata"]["name"]): d for d in yaml.safe_load_all(text) if d}
fail = False
def check(cond, msg):
    global fail
    print(("ok   " if cond else "FAIL ") + f"{name}: {msg}")
    fail |= not cond
asis, on, off = (objs(renders[k]) for k in ("asis", "on", "off"))
vals = renders["values"]
pg_on = bool(vals.get("enabled"))
ing_on = bool(vals.get("ingress", {}).get("enabled"))
present = {k for k in asis if k in known}
stray = sorted(k for k in asis if "pgadmin" in k[1] and k not in known)
check(not stray, f"no unknown object named *pgadmin* ({stray})")
if pg_on:
    want = known if ing_on else known - {("Ingress", "pgadmin-ingress")}
    check(present == want, f"pgAdmin on, ingress {ing_on}: pgAdmin objects {sorted(present)}")
    for k in (("Secret", "pgadmin-auth"), ("PersistentVolumeClaim", "pgadmin")):
        ann = (asis.get(k, {}).get("metadata", {}).get("annotations") or {})
        check(ann.get("helm.sh/resource-policy") == "keep", f"{k[0]} {k[1]} has resource-policy keep")
else:
    check(not present, f"pgAdmin off (ingress key {ing_on}): no pgAdmin object ({sorted(present)})")
ing = asis.get(("Ingress", "pgadmin-ingress"))
check((ing is not None) == (pg_on and ing_on),
      f"Ingress rendered iff pgAdmin.enabled and pgAdmin.ingress.enabled ({ing is not None}, {pg_on}, {ing_on})")
if ing is not None:
    b = ing["spec"]["rules"][0]["http"]["paths"][0]
    check(b["path"].endswith("/pgadmin") and b["backend"]["service"] == {"name": "pgadmin", "port": {"number": 5050}},
          f"Ingress routes /pgadmin to Service pgadmin:5050 ({b})")
rest = lambda o: {k: v for k, v in o.items() if k not in known}
check(rest(on) == rest(off), "switching pgAdmin on/off changes no other object")
if mode == "base":
    base = objs(renders["base"])
    check(rest(asis) == rest(base),
          f"non-pgAdmin objects identical to base ({sorted(set(rest(asis)) ^ set(rest(base)))} differ in presence)"
          if rest(asis) != rest(base) else "non-pgAdmin objects identical to base")
    if rest(asis) != rest(base):
        for k in sorted(set(rest(asis)) & set(rest(base))):
            if asis[k] != base[k]:
                print(f"     changed: {k}")
    for k in sorted(present & set(base)):
        a, b = json.loads(json.dumps(asis[k])), json.loads(json.dumps(base[k]))
        if k == ("Secret", "pgadmin-auth"):
            (a["metadata"].get("annotations") or {}).pop("helm.sh/resource-policy", None)
        check(a == b, f"{k[0]} {k[1]} identical to base (apart from the keep annotation on the Secret)")
sys.exit(1 if fail else 0)
'

for set in "${sets[@]}"; do
  name=${set%%:*}
  read -ra args <<<"${set#*:}"
  r() { helm template t "$1" --namespace issassist "${args[@]}" "${@:2}" 2>&1; }
  asis=$(r .) || { bad "$name: helm template failed: $(head -3 <<<"$asis")"; continue; }
  on=$(r . --set pgAdmin.enabled=true) || { bad "$name: render with pgAdmin on failed"; continue; }
  off=$(r . --set pgAdmin.enabled=false) || { bad "$name: render with pgAdmin off failed"; continue; }
  # The effective pgAdmin values of this set, as the chart saw them.
  # (-f files, then --set, as helm applies them; only the two keys this check needs.)
  vals=$(python3 -I - "${args[@]}" <<'EOF'
import json, sys, yaml
v = yaml.safe_load(open("values.yaml"))["pgAdmin"]
a = sys.argv[1:]
for i, x in enumerate(a):
    if x == "-f":
        v2 = (yaml.safe_load(open(a[i + 1])) or {}).get("pgAdmin") or {}
        v.update({k: w for k, w in v2.items() if k != "ingress"})
        v.setdefault("ingress", {}).update(v2.get("ingress") or {})
    elif x == "--set":
        k, w = a[i + 1].split("=", 1)
        if k == "pgAdmin.enabled": v["enabled"] = w == "true"
        if k == "pgAdmin.ingress.enabled": v["ingress"]["enabled"] = w == "true"
print(json.dumps(v))
EOF
)
  mode=plain; b='""'
  if [ -n "$base" ]; then
    mode=base
    bo=$(r "$base") || { bad "$name: base render failed: $(head -3 <<<"$bo")"; continue; }
    b=$(python3 -I -c 'import json,sys; print(json.dumps(sys.stdin.read()))' <<<"$bo")
  fi
  j() { python3 -I -c 'import json,sys; print(json.dumps(sys.stdin.read()))'; }
  printf '{"asis": %s, "on": %s, "off": %s, "base": %s, "values": %s}' \
    "$(j <<<"$asis")" "$(j <<<"$on")" "$(j <<<"$off")" "$b" "$vals" \
    | python3 -I -c "$check_py" "$name" "$mode" || fail=1
done
exit $fail
