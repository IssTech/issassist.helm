#!/usr/bin/env bash
# The Kasten connector stays read-only, whatever its switches say (IA-0086, #623).
# Renders templates/kasten/connector.yaml with every combination of inventory, podLogs
# and supportBundle, and FAILS if any Role or ClusterRole rule names secrets, configmaps,
# pods/exec, pods/attach, pods/portforward, a `*` resource, verb or API group, or any
# verb other than get/list/watch. Then checks the support-bundle rules (on by default,
# gone only with an explicit false). The restore-test key (templates/kasten/restore-tests.yaml)
# has its own, wider rights and its own script; it is deliberately not rendered here.
# Run from the chart root:   bash scripts/check_kasten_connector_rbac_render.sh
set -u
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
render() { helm template t . -s templates/kasten/connector.yaml --set kastenConnector.enabled=true "$@" 2>&1; }

# One line per rule item of every Role/ClusterRole: "<kind>/<name> <field> <value>".
# Handles both inline lists (resources: ["a", "b"]) and block lists (- "a").
rule_items() {
  awk '
    /^---/ { kind=""; name=""; inrules=0; field=""; next }
    /^kind: / { kind=$2; next }
    /^  name: / && name == "" { name=$2 }
    /^rules:/ { inrules=(kind == "Role" || kind == "ClusterRole"); next }
    /^[a-zA-Z]/ { inrules=0 }
    !inrules { next }
    {
      line=$0; sub(/^ *- /, "  ", line)
      if (match(line, /^ *(apiGroups|resources|verbs|nonResourceURLs|resourceNames):/)) {
        f=line; sub(/^ */, "", f); sub(/:.*/, "", f); field=f
        rest=line; sub(/^[^:]*: */, "", rest)
        if (rest ~ /^\[/) {
          gsub(/[\[\]" ]/, "", rest); n=split(rest, a, ","); if (n == 0) { n=1; a[1]="" }
          for (i=1; i<=n; i++) print kind "/" name, field, (a[i] == "" ? "<core>" : a[i])
          field=""
        }
        next
      }
      if (field != "" && $0 ~ /^ +- /) { v=$0; sub(/^ +- */, "", v); gsub(/"/, "", v); print kind "/" name, field, (v == "" ? "<core>" : v) }
    }'
}

combos=(
  ""
  "--set kastenConnector.inventory=true"
  "--set kastenConnector.podLogs.enabled=true"
  "--set kastenConnector.supportBundle.enabled=false"
  "--set kastenConnector.inventory=true --set kastenConnector.podLogs.enabled=true"
  "--set kastenConnector.inventory=true --set kastenConnector.podLogs.enabled=true --set kastenConnector.supportBundle.enabled=false"
  "--set kastenConnector.inventory=true --set kastenConnector.podLogs.enabled=true --set kastenConnector.supportBundle.enabled=true"
  "--set kastenConnector.podLogs.enabled=true --set kastenConnector.podLogs.namespace=k10"
)
for c in "${combos[@]}"; do
  # shellcheck disable=SC2086
  out=$(render $c)
  label="[${c:-defaults}]"
  if ! grep -q '^kind: ClusterRole$' <<<"$out"; then no "$label renders the connector ($(head -1 <<<"$out"))"; continue; fi
  items=$(rule_items <<<"$out")
  n=$(grep -c . <<<"$items")
  if [ "$n" -lt 20 ]; then no "$label rule items parsed ($n)"; continue; fi
  bad_verbs=$(awk '$2 == "verbs" && $3 !~ /^(get|list|watch)$/' <<<"$items")
  [ -z "$bad_verbs" ] && ok "$label only get/list/watch ($n rule items)" || no "$label only get/list/watch: $(tr '\n' ';' <<<"$bad_verbs")"
  bad_res=$(awk '$2 == "resources" && $3 ~ /^(secrets|configmaps|pods\/exec|pods\/attach|pods\/portforward|.*\*.*)$/' <<<"$items")
  [ -z "$bad_res" ] && ok "$label no secrets, configmaps, exec, attach, portforward or * resources" || no "$label forbidden resource: $(tr '\n' ';' <<<"$bad_res")"
  bad_any=$(awk '$3 ~ /\*/ || $2 == "nonResourceURLs"' <<<"$items")
  [ -z "$bad_any" ] && ok "$label no * API group and no nonResourceURLs" || no "$label wildcard: $(tr '\n' ';' <<<"$bad_any")"
done

# The support bundle (default on).
has() { local what=$1 pattern=$2; shift 2
  if render "$@" | rule_items | grep -qE -- "$pattern"; then ok "$what"; else no "$what"; fi; }
hasnt() { local what=$1 pattern=$2; shift 2
  if render "$@" | rule_items | grep -qE -- "$pattern"; then no "$what"; else ok "$what"; fi; }
cr='^ClusterRole/issassist-kasten-connector resources'
sr='^Role/issassist-kasten-connector-support resources'
off=(--set kastenConnector.supportBundle.enabled=false)
for r in csidrivers volumesnapshotclasses apiservices; do
  has   "support bundle on by default: ClusterRole $r"   "$cr $r\$"
  hasnt "supportBundle.enabled=false: no ClusterRole $r" "$cr $r\$" "${off[@]}"
done
for r in pods services events deployments storagerepositories; do
  has   "support bundle on by default: Role $r"          "$sr $r\$"
  hasnt "supportBundle.enabled=false: no Role $r"        "$sr $r\$" "${off[@]}"
done
if [ "$(render | rule_items | grep -c '^Role/issassist-kasten-connector-support resources events$')" = "2" ]
then ok "events from both core and events.k8s.io"; else no "events from both core and events.k8s.io"; fi
has "storagerepositories in repositories.kio.kasten.io" '^Role/issassist-kasten-connector-support apiGroups repositories.kio.kasten.io$'
d=$(render); s=$(render "${off[@]}")
grep -q 'name: issassist-kasten-connector-support' <<<"$d" && ok "support RoleBinding on by default" || no "support RoleBinding on by default"
grep -q 'kasten-connector-support' <<<"$s" && no "supportBundle.enabled=false renders no support Role/RoleBinding" || ok "supportBundle.enabled=false renders no support Role/RoleBinding"
# Only an explicit false switches it off: an older release (key absent / null) keeps it.
for v in "kastenConnector.supportBundle=null" "kastenConnector.supportBundle.enabled=null" "kastenConnector.supportBundle.enabled=no"; do
  grep -q 'kasten-connector-support' <<<"$(render --set "$v")" && ok "$v keeps the support rules" || no "$v keeps the support rules"
done
grep -q 'kasten-connector-support' <<<"$(render --set kastenConnector.supportBundle=false)" \
  && no "supportBundle=false (scalar) removes them" || ok "supportBundle=false (scalar) removes them"
# In K10's namespace, the same value as the pod-log Role.
render | awk '/^kind: Role$/,/^---/' | grep -q 'namespace: kasten-io$' && ok "support Role in kasten-io by default" || no "support Role in kasten-io by default"
render --set kastenConnector.podLogs.namespace=k10 | awk '/^kind: Role$/,/^---/' | grep -q 'namespace: k10$' \
  && ok "support Role in podLogs.namespace" || no "support Role in podLogs.namespace"
render --set kastenConnector.podLogs.namespace=Bad_NS | grep -q 'must be a Kubernetes namespace name' \
  && ok "a bad namespace fails the render with the support bundle on" || no "a bad namespace fails the render with the support bundle on"
# The support bundle never adds pods/log: the logs stay behind the opt-in podLogs Role.
hasnt "no pods/log without podLogs" 'resources pods/log$'
exit $fail
