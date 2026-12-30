#!/usr/bin/env bash
# Render checks for the image-pull key IssTech manages (isstech-issues#643 step 2,
# imageCredentials.managedByIssTech). Run from the chart root:
#   bash scripts/check_managed_pull_render.sh
#   * on by default: an empty dockerconfigjson Secret isstech-managed-pull in the
#     release namespace and in sp-restore-tests, and a Role per namespace that lets the
#     API's ServiceAccount get, update and patch exactly that Secret;
#   * chart pods list the installation's own pull Secret first and this one second, and
#     the restore-test pods get both through the agent's environment;
#   * the API is told the Secret, its namespaces and the one registry a key may be for;
#   * managedByIssTech: false renders none of it.
#   * the Secret is a hook (pre-* in the release namespace, post-* in sp-restore-tests) rendered only when `lookup` finds none,
#     never deleted before hook creation, and nothing read from the cluster is rendered;
#   * the API's time limits (imageCredentials.managedTimeouts).
# That install/upgrade/rollback keep what the API wrote, and that it never enters the
# release history, needs a cluster: scripts/check_managed_pull_live.sh.
set -u
fail=0
M=templates/managed-pull.yaml
API=templates/issassist/api/deployment.yaml
AGENT=templates/issassist/tsm-agent/deployment.yaml
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
objects() {  # objects <kind> -- helm args: "<namespace>/<name>" of each rendered object of a kind
  local kind=$1; shift 2
  render --show-only "$M" "$@" | awk -v k="$kind" '
    /^kind: /{kind=$2} /^  name: /{name=$2} /^  namespace: /{ns=$2}
    /^---/{if(kind==k)print ns"/"name; kind=""; name=""; ns=""}
    END{if(kind==k)print ns"/"name}' | sort | tr '\n' ' '
}
pull_list() {  # pull_list <template> -- helm args: the imagePullSecrets names, in order
  local t=$1; shift 2
  render --show-only "$t" "$@" | awk '
    /imagePullSecrets:/{p=1; next}
    p && /- name: /{sub(/.*- name: /,""); printf "%s ", $0; next}
    p {p=0}'
}
env_value() {  # env_value <template> <name> -- helm args
  local t=$1 name=$2; shift 3
  render --show-only "$t" "$@" | grep -A1 -E "^            - name: $name\$" | sed -n 's/^              value: //p'
}

# -- on by default ----------------------------------------------------------------------
expect "values.yaml: managedByIssTech defaults to true" \
  bash -c "grep -A40 '^imageCredentials:' values.yaml | grep -qE '^  managedByIssTech: true'"
expect "default: the Secret in the release namespace and in sp-restore-tests" \
  test "$(objects Secret --)" = "issassist/isstech-managed-pull sp-restore-tests/isstech-managed-pull "
expect "default: the Secrets are dockerconfigjson with no credential in them" \
  test "$(render --show-only $M | grep -c '^type: kubernetes.io/dockerconfigjson$')/$(render --show-only $M | grep -c '^  .dockerconfigjson: eyJhdXRocyI6e319$')" = "2/2"
expect "default: a Role in each namespace" \
  test "$(objects Role --)" = "issassist/api-managed-pull sp-restore-tests/api-managed-pull "
expect "default: a RoleBinding in each namespace" \
  test "$(objects RoleBinding --)" = "issassist/api-managed-pull sp-restore-tests/api-managed-pull "

# -- the Secret is created once, by a hook, and never carries the key (#643) ----------------
hooks=$(render --show-only "$M" | awk '/^---/{if(k=="Secret")print b; b=""; k=""} {b=b"\n"$0} /^kind: /{k=$2} END{if(k=="Secret")print b}')
expect "release namespace Secret: a pre-install,pre-upgrade hook" \
  test "$(grep -c '^    helm.sh/hook: pre-install,pre-upgrade$' <<<"$hooks")" = "1"
expect "sp-restore-tests Secret: a post-install,post-upgrade hook (its Namespace is a release object)" \
  bash -c 'grep -A12 "namespace: sp-restore-tests" <<<"$1" | grep -qx "    helm.sh/hook: post-install,post-upgrade"' _ "$hooks"
expect "each Secret: deleted only if the hook failed (never before-hook-creation)" \
  test "$(grep -c '^    helm.sh/hook-delete-policy: hook-failed$' <<<"$hooks")/$(grep -c 'before-hook-creation' <<<"$hooks")" = "2/0"
expect "the Roles and RoleBindings are release objects, not hooks" \
  test "$(render --show-only "$M" | grep -c 'helm.sh/hook:')" = "2"
expect "template: the Secret is rendered only when lookup finds none" \
  grep -qE '^\{\{- if not \(lookup "v1" "Secret" \$ns \$name\) \}\}$' "$M"
expect "template: nothing read from the cluster is rendered (no lookup .data)" \
  bash -c '! grep -nE "\.data|index .*dockerconfigjson|\$existing" "$1"' _ "$M"

rbac=$(render --show-only "$M")
expect "each Role: secrets only" \
  test "$(grep -c '^    resources: \["secrets"\]$' <<<"$rbac")/$(grep -c 'resources:' <<<"$rbac")" = "2/2"
expect "each Role: exactly the managed Secret, by name" \
  test "$(grep -c '^    resourceNames: \["isstech-managed-pull"\]$' <<<"$rbac")/$(grep -c 'resourceNames:' <<<"$rbac")" = "2/2"
expect "each Role: get, update and patch, nothing else" \
  test "$(grep -c '^    verbs: \["get", "update", "patch"\]$' <<<"$rbac")/$(grep -c 'verbs:' <<<"$rbac")" = "2/2"
expect "no Role grants create, list, watch or delete" \
  bash -c '! grep -E "verbs:.*(create|list|watch|delete|\"\*\")" <<<"$1"' _ "$rbac"
expect "each RoleBinding: the API's ServiceAccount of the release, to that Role" \
  test "$(grep -c '^    name: api$' <<<"$rbac")/$(grep -c '^    namespace: issassist$' <<<"$rbac")/$(grep -A2 '^roleRef:' <<<"$rbac" | grep -c 'kind: Role$')" = "2/2/2"

# -- pull Secret order (K3) ------------------------------------------------------------
for t in templates/issassist/api/deployment.yaml templates/issassist/webgui/deployment.yaml \
         templates/issassist/tsm-agent/deployment.yaml templates/issassist/tsm-agent/serviceaccount.yaml; do
  expect "$t: own pull Secret first, managed second" \
    test "$(pull_list "$t" --)" = "isstech-repository-auth isstech-managed-pull "
  expect "$t: existingSecret first, managed second" \
    test "$(pull_list "$t" -- --set imageCredentials.existingSecret=ghcr-pull)" = "ghcr-pull isstech-managed-pull "
done
expect "CronJobs: own first, managed second" \
  test "$(pull_list templates/cronjobs.yaml -- --set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc.tls.enabled=false)" = "isstech-repository-auth isstech-managed-pull isstech-repository-auth isstech-managed-pull "
expect "image references are unchanged by the switch" \
  test "$(render | grep -E '^ +image: ' | sort | sha256sum)" = "$(render --set imageCredentials.managedByIssTech=false | grep -E '^ +image: ' | sort | sha256sum)"

# -- what the API and the agent are told -----------------------------------------------
expect "API: managed on" test "$(env_value $API IA_REGISTRY_CREDENTIAL_MANAGED --)" = '"true"'
expect "API: the Secret's name" test "$(env_value $API IA_REGISTRY_CREDENTIAL_SECRET --)" = '"isstech-managed-pull"'
expect "API: both namespaces" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_NAMESPACES --)" = '"issassist,sp-restore-tests"'
expect "values.yaml: managedRegistry defaults to registry.isstech.io" \
  bash -c "grep -A60 '^imageCredentials:' values.yaml | grep -qE '^  managedRegistry: \"registry.isstech.io\"'"
expect "API: the one registry a delivered key may be for" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_REGISTRY --)" = '"registry.isstech.io"'
expect "API: managedRegistry is passed as set" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_REGISTRY -- --set imageCredentials.managedRegistry=registry.example.invalid:5000)" = '"registry.example.invalid:5000"'
expect "--reuse-values from a release without managedRegistry: registry.isstech.io" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_REGISTRY -- --set imageCredentials.managedRegistry=null)" = '"registry.isstech.io"'
expect "values.yaml: managedTimeouts 30 and 210 seconds" \
  bash -c "grep -A80 '^imageCredentials:' values.yaml | grep -A2 '^  managedTimeouts:' | tr -d ' \n' | grep -qx 'managedTimeouts:requestSeconds:30installSeconds:210'"
expect "API: the time limits, by default" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_REQUEST_TIMEOUT --)/$(env_value $API IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT --)" = '"30"/"210"'
expect "API: the time limits as set" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_REQUEST_TIMEOUT -- --set imageCredentials.managedTimeouts.requestSeconds=12)/$(env_value $API IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT -- --set imageCredentials.managedTimeouts.installSeconds=90.5)" = '"12"/"90.5"'
expect "--reuse-values from a release without managedTimeouts: the defaults" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT -- --set imageCredentials.managedTimeouts=null)" = '"210"'
for bad_value in requestSeconds=0 requestSeconds=601 installSeconds=3601 installSeconds=soon installSeconds=-5; do
  if render --set "imageCredentials.managedTimeouts.$bad_value" | grep -q 'managedTimeouts.* must be a number of seconds'; then
    ok "refused: managedTimeouts.$bad_value"; else bad "refused: managedTimeouts.$bad_value"; fi
done
expect "agent: the restore-test pods get the managed Secret second" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET --)/$(env_value $AGENT IA_K8S_RESTORE_TEST_MANAGED_PULL_SECRET --)" = '"isstech-repository-auth"/"isstech-managed-pull"'

# -- no cluster-scoped objects: release namespace only ---------------------------------
expect "clusterScoped.create=false: the release namespace only" \
  test "$(objects Secret -- --set clusterScoped.create=false)/$(objects Role -- --set clusterScoped.create=false)" = "issassist/isstech-managed-pull /issassist/api-managed-pull "
expect "clusterScoped.create=false: the API is told the release namespace only" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_NAMESPACES -- --set clusterScoped.create=false)" = '"issassist"'
expect "clusterScoped.create=false: the agent is not told a Secret it has none of" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_MANAGED_PULL_SECRET -- --set clusterScoped.create=false)" = ""
expect "api.enabled=false: the Secrets, no Role for an account that does not exist" \
  test "$(objects Role -- --set api.enabled=false)" = ""

# -- off ---------------------------------------------------------------------------------
off=(--set imageCredentials.managedByIssTech=false)
expect "off: nothing of it is rendered" test -z "$(render --show-only $M "${off[@]}" | grep '^kind:')"
expect "off: no object anywhere is named isstech-managed-pull" \
  bash -c '! helm template t . --namespace issassist --set imageCredentials.managedByIssTech=false | grep -q isstech-managed-pull'
expect "off: the API is told managed is off, and nothing else" \
  test "$(env_value $API IA_REGISTRY_CREDENTIAL_MANAGED -- "${off[@]}")/$(env_value $API IA_REGISTRY_CREDENTIAL_SECRET -- "${off[@]}")/$(env_value $API IA_REGISTRY_CREDENTIAL_REGISTRY -- "${off[@]}")/$(env_value $API IA_REGISTRY_CREDENTIAL_INSTALL_TIMEOUT -- "${off[@]}")" = '"false"///'
expect "off: chart pods list only their own pull Secret" \
  test "$(pull_list $API -- "${off[@]}")" = "isstech-repository-auth "
expect "off: a string \"false\" is off too" \
  test -z "$(render --show-only $M --set-string imageCredentials.managedByIssTech=false | grep '^kind:')"
expect "--reuse-values from a release without the key: on" \
  test "$(objects Secret -- --set imageCredentials.managedByIssTech=null)" = "issassist/isstech-managed-pull sp-restore-tests/isstech-managed-pull "
if render --set imageCredentials.managedRegistry= | grep -q 'managedRegistry must be'; then
  ok "refused: managed on with no managedRegistry"; else bad "refused: managed on with no managedRegistry"; fi
if render --set imageCredentials.managedRegistry=https://registry.isstech.io | grep -q 'managedRegistry must be'; then
  ok "refused: managedRegistry with a scheme"; else bad "refused: managedRegistry with a scheme"; fi
if render --set imageCredentials.existingSecret=isstech-managed-pull | grep -q 'must not be isstech-managed-pull'; then
  ok "refused: existingSecret named like the managed Secret"; else bad "refused: existingSecret named like the managed Secret"; fi

exit $fail
