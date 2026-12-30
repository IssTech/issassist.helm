#!/usr/bin/env bash
# Render checks for the IBM SP restore tests in sp-restore-tests (isstech-issues#643,
# #644). Run from the chart root:
#   bash scripts/check_restore_test_secrets_render.sh
#   * #643: the client image is pinned by digest and reaches the agent with its pull
#     Secret; the chart renders that Secret in sp-restore-tests from imageCredentials,
#     never when the operator brings their own.
#   * #644: the agent may create and delete Secrets in sp-restore-tests, and nothing
#     more: no get/list/watch, no other namespace.
set -u
fail=0
T=templates/issassist/tsm-agent/restore-tests.yaml
D=templates/issassist/tsm-agent/deployment.yaml
DIGEST="ghcr.io/isstech/tsm-client-docker@sha256:f01d21e4bc97c67cd6d7e2b5416589b5f63032c89c27737245f8b712c683038d"
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
env_value() {  # env_value <name> -- helm args: the env var's value in the agent's Deployment
  local name=$1; shift 2
  render --show-only "$D" "$@" | grep -A1 -E "^            - name: $name\$" | sed -n 's/^              value: //p'
}
pull_secrets() {  # number of Secrets rendered into sp-restore-tests
  render --show-only "$T" "$@" | awk '/^kind: /{k=$2} /^  namespace: sp-restore-tests/{if(k=="Secret")n++} END{print n+0}'
}

# -- #643: image ----------------------------------------------------------------------
expect "the default image is the pinned digest" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE --)" = "\"$DIGEST\""
expect "values.yaml holds the digest" grep -qF "image: \"$DIGEST\"" values.yaml
custom="registry.example.com/ibm/tsm-client@sha256:$(printf 'a%.0s' $(seq 64))"
expect "another digest reaches the agent" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE -- --set tsmAgent.restoreTests.image=$custom)" = "\"$custom\""
expect "old values without the key still render the default" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE -- --set tsmAgent.restoreTests.image=null)" = "\"$DIGEST\""
for tagged in "ghcr.io/isstech/tsm-client-docker:latest" "ghcr.io/isstech/tsm-client-docker" \
              "ghcr.io/isstech/tsm-client-docker@sha256:abc"; do
  if render --set "tsmAgent.restoreTests.image=$tagged" | grep -q 'must be pinned by digest'; then
    ok "refused: $tagged"; else bad "refused: $tagged"; fi
done

# -- #643: pull Secret ----------------------------------------------------------------
expect "default: the agent is told isstech-repository-auth" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET --)" = '"isstech-repository-auth"'
expect "default: the chart renders it in sp-restore-tests" test "$(pull_secrets)" = 1
expect "default: it is a dockerconfigjson named isstech-repository-auth" \
  bash -c "helm template t . --namespace issassist --show-only $T | grep -A3 '^kind: Secret' | grep -q 'name: isstech-repository-auth' && helm template t . --namespace issassist --show-only $T | grep -q 'type: kubernetes.io/dockerconfigjson'"
expect "existingSecret: the agent is told that name" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- --set imageCredentials.existingSecret=ghcr-pull)" = '"ghcr-pull"'
expect "existingSecret: the chart renders no Secret there (the operator creates it)" \
  test "$(pull_secrets --set imageCredentials.existingSecret=ghcr-pull)" = 0
expect "imagePullSecret set: that name, nothing rendered" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- --set tsmAgent.restoreTests.imagePullSecret=rt-pull)/$(pull_secrets --set tsmAgent.restoreTests.imagePullSecret=rt-pull)" = '"rt-pull"/0'
expect "imagePullSecret none: no pull Secret at all" \
  test "$(env_value IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- --set tsmAgent.restoreTests.imagePullSecret=none)/$(pull_secrets --set tsmAgent.restoreTests.imagePullSecret=none)" = '""/0'
for name in Bad_Name restore-test-proxy-x; do
  if render --set "tsmAgent.restoreTests.imagePullSecret=$name" | grep -q 'tsmAgent.restoreTests.imagePullSecret must'; then
    ok "refused pull Secret name: $name"; else bad "refused pull Secret name: $name"; fi
done
expect "the release namespace keeps its own pull Secret" \
  bash -c "helm template t . --namespace issassist --show-only templates/secrets.yaml | grep -q 'name: isstech-repository-auth'"

# -- #644: Secrets RBAC ---------------------------------------------------------------
rbac=$(render --show-only "$T")
role=$(awk '/^kind: Role$/{p=1} /^---/{p=0} p' <<<"$rbac")
binding=$(awk '/^kind: RoleBinding$/{p=1} /^---/{p=0} p' <<<"$rbac")
expect "a Role in sp-restore-tests" grep -q '^  namespace: sp-restore-tests$' <<<"$role"
expect "the Role is on secrets only" \
  test "$(grep -c 'resources:' <<<"$role")/$(grep -o 'resources: .*' <<<"$role")" = '1/resources: ["secrets"]'
expect "the Role allows create and delete, nothing else" \
  test "$(grep -o 'verbs: .*' <<<"$role")" = 'verbs: ["create", "delete"]'
expect "the binding is in sp-restore-tests" grep -q '^  namespace: sp-restore-tests$' <<<"$binding"
expect "the binding is for the tsm-agent ServiceAccount of the release" \
  bash -c 'grep -A2 "kind: ServiceAccount" <<<"$1" | grep -q "name: tsm-agent" && grep -q "namespace: issassist" <<<"$1"' _ "$binding"
expect "the binding refers to that Role, not a ClusterRole" \
  bash -c 'grep -A2 "^roleRef:" <<<"$1" | grep -q "kind: Role$" && grep -A2 "^roleRef:" <<<"$1" | grep -q "name: sp-restore-test-secrets"' _ "$binding"
expect "the ClusterRole sp-restore-tester still grants no secrets" \
  bash -c "! helm template t . --namespace issassist --show-only templates/clusterroles.yaml | grep -q secrets"
expect "clusterScoped.create=false: nothing in sp-restore-tests" \
  bash -c "! helm template t . --namespace issassist --set clusterScoped.create=false 2>&1 | grep -q 'namespace: sp-restore-tests'"
expect "tsmAgent.enabled=false: no Role" \
  bash -c "! helm template t . --namespace issassist --set tsmAgent.enabled=false | grep -q 'name: sp-restore-test-secrets'"
exit $fail
