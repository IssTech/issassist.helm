#!/usr/bin/env bash
# Live check of the image-pull key IssTech manages (isstech-issues#643 step 2), against a
# throwaway Kubernetes API server: k3s, kind or k3d. Never staging, never a customer.
#
#   KUBECTL="kubectl --kubeconfig /path/to/throwaway.yaml" HELM_KUBE="--kubeconfig /path/to/throwaway.yaml" \
#     REL=mp-check bash scripts/check_managed_pull_live.sh
#
# It installs a minimal copy of this chart: templates/managed-pull.yaml and
# templates/_helpers.tpl with this chart's values.yaml, and no dependencies, so it needs
# no cert-manager or other operator on the cluster. With real `helm install`,
# `helm upgrade` (twice) and `helm rollback`, it checks:
#   * the Secret is created once, empty, by the pre-install hook, and only then;
#   * what the API's ServiceAccount writes is kept by every upgrade and by the rollback,
#     and the rollback succeeds;
#   * the key is in no release revision (`helm get all --revision N`), and the Secret is
#     not a release object (`helm get manifest`);
#   * the Role lets the API's ServiceAccount get, update and patch that Secret and
#     nothing else (kubectl auth can-i --as);
#   * `helm uninstall` leaves the Secret (documented; removed here afterwards).
# It creates the namespace $REL and deletes it again at the end. Only the release
# namespace is checked: sp-restore-tests is the same template with another namespace.
set -u
K=${KUBECTL:-kubectl}
H=${HELM_KUBE:-}
REL=${REL:-mp-check}
API="system:serviceaccount:${REL}:api"
SECRET=isstech-managed-pull
EMPTY='{"auths":{}}'
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
cleanup() {
  # shellcheck disable=SC2086
  helm uninstall "$REL" --namespace "$REL" $H >/dev/null 2>&1
  $K delete namespace "$REL" --wait=false >/dev/null 2>&1
  rm -rf "$work"
}
trap cleanup EXIT

# -- the minimal chart -------------------------------------------------------------------
chart="$work/chart"
mkdir -p "$chart/templates"
cat > "$chart/Chart.yaml" <<'EOF'
apiVersion: v2
name: issassist
description: Minimal copy for scripts/check_managed_pull_live.sh
type: application
version: 0.0.0-check
EOF
cp "$here/values.yaml" "$chart/values.yaml"
cp "$here/templates/_helpers.tpl" "$here/templates/managed-pull.yaml" "$here/templates/namespaces.yaml" "$chart/templates/"

h() {  # helm against the throwaway cluster, in the release namespace
  # shellcheck disable=SC2086
  helm "$@" --namespace "$REL" $H
}
set_args=(--set clusterScoped.create=false --wait --timeout 2m)
data() { $K -n "$REL" get secret "$SECRET" -o jsonpath='{.data.\.dockerconfigjson}' 2>/dev/null; }

$K create namespace "$REL" >/dev/null || { echo "FAIL could not create namespace $REL"; exit 1; }
$K -n "$REL" create serviceaccount api >/dev/null

# -- install: the hook creates the Secret, empty -----------------------------------------
if h install "$REL" "$chart" "${set_args[@]}" >/dev/null; then
  ok "helm install"; else bad "helm install"; exit 1; fi
expect "install: the Secret exists and is empty" \
  test "$(data | base64 -d 2>/dev/null)" = "$EMPTY"
expect "install: the Secret came from the pre-install,pre-upgrade hook" \
  test "$($K -n "$REL" get secret "$SECRET" -o jsonpath='{.metadata.annotations.helm\.sh/hook}')" = "pre-install,pre-upgrade"
expect "install: the hook is in revision 1's hooks" \
  bash -c 'grep -q "name: '"$SECRET"'" <<<"$1"' _ "$(h get hooks "$REL" --revision 1)"

# -- what the API writes. Made up at runtime: a literal would be flagged by scanners. ----
made_up=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
cfg=$(printf '{"auths":{"registry.example.invalid":{"username":"check","password":"%s"}}}' "$made_up" | base64 -w0)
if $K -n "$REL" --as="$API" patch secret "$SECRET" --type=merge \
     -p "{\"data\":{\".dockerconfigjson\":\"$cfg\"}}" >/dev/null; then
  ok "the API's account may patch the Secret"; else bad "the API's account may patch the Secret"; fi

# -- two upgrades and a rollback keep it -------------------------------------------------
for rev in 2 3; do
  if h upgrade "$REL" "$chart" "${set_args[@]}" --set-string "check.revision=$rev" >/dev/null; then
    ok "helm upgrade (revision $rev)"; else bad "helm upgrade (revision $rev)"; fi
  expect "upgrade $rev: the key the API wrote is still there" test "$(data)" = "$cfg"
  expect "upgrade $rev: no hook Secret rendered (lookup found it)" \
    bash -c '! grep -q "name: '"$SECRET"'" <<<"$1"' _ "$(h get hooks "$REL" --revision "$rev")"
done
if h rollback "$REL" 1 --wait --timeout 2m >/dev/null 2>"$work/rollback.err"; then
  ok "helm rollback to revision 1 succeeds"
else
  bad "helm rollback to revision 1 succeeds: $(head -c 300 "$work/rollback.err")"
fi
expect "rollback: the key the API wrote is still there" test "$(data)" = "$cfg"

# -- the key is in no revision, and the Secret is no release object ----------------------
last=$(h history "$REL" -o json | grep -o '"revision":[0-9]*' | tail -1 | cut -d: -f2)
expect "four revisions (install, two upgrades, rollback)" test "${last:-0}" = 4
for rev in $(seq 1 "${last:-0}"); do
  all=$(h get all "$REL" --revision "$rev" 2>/dev/null)
  expect "revision $rev: the key is not in the release (base64 or clear)" \
    bash -c '! grep -qF -e "$1" -e "$2" <<<"$3"' _ "$cfg" "$made_up" "$all"
  expect "revision $rev: the Secret is not in the manifest" \
    bash -c '! grep -q "name: '"$SECRET"'" <<<"$1"' _ "$(h get manifest "$REL" --revision "$rev")"
done

# -- RBAC ----------------------------------------------------------------------------------
can() { $K -n "$REL" auth can-i --as="$API" "$@" 2>/dev/null; }
for verb in get update patch; do
  expect "API may $verb $SECRET" test "$(can "$verb" "secret/$SECRET")" = yes
done
for verb in create list watch delete; do
  expect "API may not $verb secrets" \
    test "$(can "$verb" secrets)/$(can "$verb" "secret/$SECRET")" = "no/no"
done
expect "API may not get another Secret" test "$(can get secret/some-other-secret)" = no

# -- uninstall leaves the Secret (a hook object) -----------------------------------------
if h uninstall "$REL" --wait --timeout 2m >/dev/null; then ok "helm uninstall"; else bad "helm uninstall"; fi
expect "uninstall: the Secret is left, as documented" test "$(data)" = "$cfg"
$K -n "$REL" delete secret "$SECRET" >/dev/null 2>&1 \
  && ok "manual cleanup: kubectl -n $REL delete secret $SECRET" \
  || bad "manual cleanup: kubectl -n $REL delete secret $SECRET"

# -- a first install that also creates sp-restore-tests (clusterScoped.create=true) --------
# The Namespace is a release object, so the sp-restore-tests copy must be a post-* hook:
# a pre-install hook there fails with "namespaces not found". Skipped when the cluster
# already has sp-restore-tests (the release would not own it).
if $K get namespace sp-restore-tests >/dev/null 2>&1; then
  echo "skip first install with clusterScoped.create=true: sp-restore-tests already exists"
else
  rt() { $K -n "$1" get secret "$SECRET" -o jsonpath='{.data.\.dockerconfigjson}' 2>/dev/null | base64 -d 2>/dev/null; }
  if h install "$REL" "$chart" --set clusterScoped.create=true --wait --timeout 2m >/dev/null; then
    ok "first install with clusterScoped.create=true"; else bad "first install with clusterScoped.create=true"; fi
  expect "both namespaces: the Secret exists and is empty" \
    test "$(rt "$REL")/$(rt sp-restore-tests)" = "$EMPTY/$EMPTY"
  h uninstall "$REL" --wait --timeout 2m >/dev/null 2>&1
  $K delete namespace sp-restore-tests --wait=true --timeout=120s >/dev/null 2>&1
  $K -n "$REL" delete secret "$SECRET" >/dev/null 2>&1
fi

exit $fail
