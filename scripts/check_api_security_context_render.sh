#!/usr/bin/env bash
# Render checks for isstech-issues#682. Run from the chart root:
#   bash scripts/check_api_security_context_render.sh
#   * The API container runs hardened by default (api.securityContext): non-root as
#     uid/gid 1000, no privilege escalation, no capabilities, RuntimeDefault seccomp and
#     a read-only root filesystem. An upgrade with --reuse-values from a chart without
#     the key gets the same. Each key can be loosened on its own.
#   * With the root filesystem read-only, every path the API writes is a volume:
#     /app/data (the start script's certificate copies) and /tmp (TMPDIR).
#   * The start script's copy of the API's private key is 0600 from the moment it exists.
#   * The ClusterRole sp-restore-tester grants the verbs the tsm-agent's Kubernetes
#     restore test uses (issassist-tsm-agent restore_testing/env/linux_k8s.py, both the
#     Deployment and the StatefulSet agent lines) and nothing more: no "*", no PVCs or PVs.
set -u
fail=0
D=templates/issassist/api/deployment.yaml
C=templates/clusterroles.yaml
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
csc() {  # csc -- helm args: the api container's securityContext, one key per line
  [ "${1:-}" = "--" ] && shift
  render --show-only "$D" "$@" | awk '
    /^          securityContext:$/ {p=1; next}
    p && !/^            / {p=0}
    p {sub(/^            /, ""); print}'
}
has() {  # has <line> -- helm args: the api container's securityContext has that line
  local line=$1; shift 2
  csc "$@" | grep -qxF -- "$line"
}
refused() {  # refused <message part> -- helm args
  local msg=$1; shift 2
  render --show-only "$D" "$@" | grep -qF -- "$msg"
}

# -- the API container's securityContext ---------------------------------------------
want=(
  "allowPrivilegeEscalation: false"
  "capabilities:"
  "  drop:"
  "  - ALL"
  "readOnlyRootFilesystem: true"
  "runAsGroup: 1000"
  "runAsNonRoot: true"
  "runAsUser: 1000"
  "seccompProfile:"
  "  type: RuntimeDefault"
)
expect "default: the api container's securityContext is exactly the hardened set" \
  test "$(csc --)" = "$(printf '%s\n' "${want[@]}")"
expect "an upgrade with --reuse-values (no api.securityContext) renders the same" \
  test "$(csc -- --set api.securityContext=null)" = "$(printf '%s\n' "${want[@]}")"
expect "readOnlyRootFilesystem=false is honoured" \
  has "readOnlyRootFilesystem: false" -- --set api.securityContext.readOnlyRootFilesystem=false
expect "readOnlyRootFilesystem=false keeps the rest" \
  bash -c 'test "$(helm template t . --namespace issassist --show-only '"$D"' --set api.securityContext.readOnlyRootFilesystem=false | grep -cE "^            (runAsNonRoot: true|allowPrivilegeEscalation: false|  - ALL|  type: RuntimeDefault|runAsUser: 1000)$")" = 5'
# Security review of helm#65 (L1): a partial map must keep every other hardened key. An
# upgrade with --reuse-values plus one --set gives exactly that map: the old release's
# values have no api.securityContext, so values.yaml's defaults are not there to fill
# it. Simulated by nulling every other key that values.yaml carries.
partial=(--set api.securityContext.readOnlyRootFilesystem=false
  --set api.securityContext.runAsNonRoot=null --set api.securityContext.runAsUser=null
  --set api.securityContext.runAsGroup=null --set api.securityContext.allowPrivilegeEscalation=null
  --set api.securityContext.capabilities=null --set api.securityContext.seccompProfile=null)
want_partial=("${want[@]}"); want_partial[4]="readOnlyRootFilesystem: false"
expect "a partial map {readOnlyRootFilesystem: false} keeps every other hardened key" \
  test "$(csc -- "${partial[@]}")" = "$(printf '%s\n' "${want_partial[@]}")"
# Helm drops a null before the template sees it, so "" is the way to remove a key.
expect "runAsUser=\"\" removes only runAsUser" \
  bash -c '! grep -q runAsUser <<<"$1" && test "$(grep -c . <<<"$1")" = 9' _ "$(csc -- --set-string api.securityContext.runAsUser=)"
expect "runAsUser=null cannot strip the default (Helm drops the null)" \
  has "runAsUser: 1000" -- --set api.securityContext.runAsUser=null
expect "a string \"false\" is refused, never taken as true or false" \
  refused "api.securityContext.readOnlyRootFilesystem must be true or false" -- --set-string api.securityContext.readOnlyRootFilesystem=false
expect "runAsNonRoot as a string is refused" \
  refused "api.securityContext.runAsNonRoot must be true or false" -- --set-string api.securityContext.runAsNonRoot=yes
expect "a non-map api.securityContext is refused" \
  refused "api.securityContext must be a map" -- --set api.securityContext=hardened
expect "every container of the API pod has a read-only root filesystem" \
  bash -c 'd=$(helm template t . --namespace issassist --show-only '"$D"' | awk "/^      (containers|initContainers):\$/{p=1;next} /^      [a-zA-Z]/{p=0} p"); n=$(grep -c "^        - name: " <<<"$d"); test "$n" -ge 1 && test "$n" = "$(grep -c "^            readOnlyRootFilesystem: true\$" <<<"$d")"'

# -- what the API writes is a volume -------------------------------------------------
mounts() { render --show-only "$D" "$@" | grep -A1 -E '^            - name: (api-data|api-tmp)$'; }
expect "/app/data is an emptyDir mount (the certificate copies)" \
  bash -c 'grep -A1 "name: api-data$" <<<"$1" | grep -q "mountPath: \"/app/data\""' _ "$(mounts --)"
expect "/tmp is an emptyDir mount (TMPDIR)" \
  bash -c 'grep -A1 "name: api-tmp$" <<<"$1" | grep -q "mountPath: \"/tmp\""' _ "$(mounts --)"
vols() { render --show-only "$D" "$@" | awk '/^      volumes:$/{p=1} p'; }
expect "api-data is in memory, size-limited: the private key copy never touches node disk" \
  bash -c 'grep -A3 "name: api-data$" <<<"$1" | grep -q "medium: Memory" && grep -A3 "name: api-data$" <<<"$1" | grep -q "sizeLimit: 16Mi"' _ "$(vols --)"
expect "api-tmp is an emptyDir" \
  bash -c 'grep -A1 "name: api-tmp$" <<<"$1" | grep -q "emptyDir:"' _ "$(vols --)"
expect "config.toml is still mounted inside /app/data" \
  bash -c "helm template t . --namespace issassist --show-only $D | grep -q 'mountPath: \"/app/data/config.toml\"'"
expect "every directory the start script writes is under /app/data" \
  bash -c "! helm template t . --namespace issassist --show-only $D | sed -n '/^          args:/,/^          startupProbe:/p' | grep -E '^ *\(?(umask [0-7]+ && )?(mkdir|cp|chown|chmod) ' | grep -vE '/app/data/cert|/var/lib/issassist/support'"
expect "support.packages: its directories stay on the package volume, TMPDIR there" \
  bash -c "d=\$(helm template t . --namespace issassist --show-only $D --set support.packages.enabled=true); grep -q 'mountPath: \"/var/lib/issassist/support\"' <<<\"\$d\" && grep -A1 'name: TMPDIR' <<<\"\$d\" | grep -q '/var/lib/issassist/support/tmp'"

# -- the private key copy is never readable by group or others (helm#65 review I1) ----
# Runs the start script's certificate lines as rendered, in a scratch directory, with the
# source key 0644 as a Secret volume gives it, and records api.key's mode before every
# command and at the end (a DEBUG trap; `source` would not fire it, eval does). chown is
# replaced by `true`: the issassist user exists only in
# the image.
key_modes() {
  local d out
  d=$(mktemp -d)
  mkdir -p "$d/mnt/certs" "$d/app/data"
  echo key >"$d/mnt/certs/tls.key"; echo crt >"$d/mnt/certs/tls.crt"; echo ca >"$d/mnt/ca.crt"
  chmod 644 "$d/mnt/certs/tls.key" "$d/mnt/certs/tls.crt" "$d/mnt/ca.crt"
  render --show-only "$D" "$@" \
    | sed -n '/^          args:/,/^          startupProbe:/p' \
    | sed -n '/mkdir.*\/app\/data\/cert/,/chmod 600 \/app\/data\/cert\/api.key/p' \
    | sed -e 's/^ *//' -e '$s/ *&& *\\$//' \
          -e "s#/mnt/certs#$d/mnt/certs#g; s#/mnt/issassist-ca.crt#$d/mnt/ca.crt#g; s#/app/data#$d/app/data#g" \
          -e 's/chown -R issassist:issassist [^&]*/true /' >"$d/certs.sh"
  out=$(bash -c 'set -T; k=$1; trap "stat -c %a \"\$k\" 2>/dev/null" DEBUG; eval "$(cat "$2")"; trap - DEBUG; stat -c %a "$k"' \
    _ "$d/app/data/cert/api.key" "$d/certs.sh" 2>&1)
  rm -rf "$d"
  # "final=<mode> seen=<every mode it had>"
  printf 'final=%s seen=%s\n' "$(tail -n1 <<<"$out")" "$(sort -u <<<"$out" | tr '\n' ' ')"
}
modes=$(key_modes --)
expect "the certificate lines run and leave api.key 0600 ($modes)" \
  test "${modes%% *}" = "final=600"
expect "api.key is 0600 from the moment it exists: never 0644 or 0755 on the way" \
  test "$modes" = "final=600 seen=600 "
expect "no recursive chmod over the certificate directory" \
  bash -c "! helm template t . --namespace issassist --show-only $D | sed -n '/^          args:/,/^          startupProbe:/p' | grep -qE 'chmod [^&]*-R|chmod -R'"

# -- the restore tests' ClusterRole --------------------------------------------------
role=$(render --show-only "$C")
want_rules='rules:
  - apiGroups: ["apps"]
    resources: ["deployments"]
    verbs: ["create", "get", "delete"]
  - apiGroups: ["apps"]
    resources: ["statefulsets"]
    verbs: ["create", "get", "list", "watch", "delete"]
  - apiGroups: [""]
    resources: ["pods"]
    verbs: ["list", "watch"]
  - apiGroups: [""]
    resources: ["pods/log"]
    verbs: ["get"]
  - apiGroups: [""]
    resources: ["pods/exec"]
    verbs: ["create", "get"]
  - apiGroups: [""]
    resources: ["configmaps"]
    verbs: ["create", "delete"]'
expect "sp-restore-tester has exactly the verbs both agent lines use" \
  test "$(sed -n '/^rules:/,$p' <<<"$role")" = "$want_rules"
expect "sp-restore-tester grants no \"*\"" bash -c '! grep -q "\*" <<<"$1"' _ "$role"
expect "sp-restore-tester grants nothing on PVCs or PVs" \
  bash -c '! grep -qE "persistentvolume" <<<"$1"' _ "$role"
expect "clusterScoped.create=false: no ClusterRole" \
  bash -c "! helm template t . --namespace issassist --set clusterScoped.create=false --show-only $C 2>&1 | grep -q 'kind: ClusterRole'"
exit $fail
