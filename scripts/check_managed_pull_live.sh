#!/usr/bin/env bash
# Live check of the image-pull key IssTech manages (isstech-issues#643 step 2), against a
# throwaway Kubernetes API server: k3s, kind or k3d. Never staging, never a customer.
#
#   KUBECTL="kubectl --kubeconfig /path/to/throwaway.yaml" HELM_KUBE="--kubeconfig /path/to/throwaway.yaml" \
#     REL=mp-check bash scripts/check_managed_pull_live.sh
#
# What only a cluster can show:
#   * `helm upgrade` keeps what the API wrote: the template reads the Secret back with
#     `lookup` (rendered here with --dry-run=server, which runs the lookups);
#   * the Role lets the API's ServiceAccount get, update and patch that Secret and
#     nothing else (kubectl auth can-i --as).
# It creates the namespace $REL and deletes it again at the end. Only the release
# namespace is checked: sp-restore-tests is the same template with another namespace.
set -u
K=${KUBECTL:-kubectl}
H=${HELM_KUBE:-}
REL=${REL:-mp-check}
API="system:serviceaccount:${REL}:api"
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
work=$(mktemp -d)
cleanup() { $K delete namespace "$REL" --wait=false >/dev/null 2>&1; rm -rf "$work"; }
trap cleanup EXIT

render() {  # the managed pull objects as `helm upgrade` would send them now
  # shellcheck disable=SC2086
  helm template t . --namespace "$REL" $H --dry-run=server --set clusterScoped.create=false \
    --show-only templates/managed-pull.yaml
}
data_of() { awk '/^  .dockerconfigjson: /{print $2}' | head -1; }

$K create namespace "$REL" >/dev/null || { echo "FAIL could not create namespace $REL"; exit 1; }
$K -n "$REL" create serviceaccount api >/dev/null

render > "$work/first.yaml" || { echo "FAIL could not render with lookup"; exit 1; }
first=$(data_of < "$work/first.yaml")
if [ "$(printf %s "$first" | base64 -d)" = '{"auths":{}}' ]; then
  ok "first install: the Secret is empty"; else bad "first install: the Secret is empty"; fi
$K apply -n "$REL" -f "$work/first.yaml" >/dev/null || bad "the chart's objects apply"

# What the API writes. Made up at runtime: a literal would be flagged by secret scanners.
made_up=$(od -An -N12 -tx1 /dev/urandom | tr -d ' \n')
cfg=$(printf '{"auths":{"registry.example.invalid":{"username":"check","password":"%s"}}}' "$made_up" | base64 -w0)
if $K -n "$REL" --as="$API" patch secret isstech-managed-pull --type=merge \
     -p "{\"data\":{\".dockerconfigjson\":\"$cfg\"}}" >/dev/null; then
  ok "the API's account may patch the Secret"; else bad "the API's account may patch the Secret"; fi

render > "$work/upgrade.yaml"
if [ "$(data_of < "$work/upgrade.yaml")" = "$cfg" ]; then
  ok "upgrade: what the API wrote is rendered as it is"; else bad "upgrade: what the API wrote is rendered as it is"; fi
$K apply -n "$REL" -f "$work/upgrade.yaml" >/dev/null
if [ "$($K -n "$REL" get secret isstech-managed-pull -o jsonpath='{.data.\.dockerconfigjson}')" = "$cfg" ]; then
  ok "upgrade applied: the key is still there"; else bad "upgrade applied: the key is still there"; fi

can() { $K -n "$REL" auth can-i --as="$API" "$@" 2>/dev/null; }
for verb in get update patch; do
  if [ "$(can "$verb" secret/isstech-managed-pull)" = yes ]; then
    ok "API may $verb isstech-managed-pull"; else bad "API may $verb isstech-managed-pull"; fi
done
for verb in create list watch delete; do
  if [ "$(can "$verb" secrets)" = no ] && [ "$(can "$verb" secret/isstech-managed-pull)" = no ]; then
    ok "API may not $verb secrets"; else bad "API may not $verb secrets"; fi
done
if [ "$(can get secret/some-other-secret)" = no ]; then
  ok "API may not get another Secret"; else bad "API may not get another Secret"; fi

exit $fail
