#!/usr/bin/env bash
# Render checks for where IssTech's images are pulled from and how they are pinned
# (isstech-issues#643 step 3, imageCredentials.imageRegistry). Run from the chart root:
#   bash scripts/check_image_registry_render.sh
#   * the rewrite: only references that start with ghcr.io/isstech/ move to
#     <imageRegistry>/isstech/..., with the digest kept; a customer mirror, another
#     organisation and every supporting image are never changed. Default ghcr.io;
#     registry.isstech.io; a custom mirror; an own PAT (existingSecret);
#   * the restore-test image the chart passes to the agent is moved the same way;
#   * digests: api.image, webGUI.image, tsmAgent.image and tsmAgent.restoreTests.image
#     are refused unless pinned by digest, with an error that names the key and never
#     repeats the value;
#   * the pull Secret follows the host: on the managed registry isstech-managed-pull is
#     listed first in the release namespace and is the restore tests' pull Secret in
#     sp-restore-tests; on ghcr.io everything is as before, the operator's own
#     existingSecret first (K3);
#   * the API is told which images it runs (#643 step 4).
set -u
fail=0
API=templates/issassist/api/deployment.yaml
WEB=templates/issassist/webgui/deployment.yaml
AGENT=templates/issassist/tsm-agent/deployment.yaml
SA=templates/issassist/tsm-agent/serviceaccount.yaml
CRON=templates/cronjobs.yaml
RT=templates/issassist/tsm-agent/restore-tests.yaml
M=templates/managed-pull.yaml
ISS=registry.isstech.io
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
image_of() {  # image_of <template> -- helm args: the first container image, unquoted
  local t=$1; shift 2
  render --show-only "$t" "$@" | sed -n 's/^ *image: "\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' | head -1
}
env_value() {  # env_value <template> <name> -- helm args: an env var's value, unquoted
  local t=$1 name=$2; shift 3
  render --show-only "$t" "$@" | grep -A1 -E "^            - name: $name\$" | sed -n 's/^              value: "\{0,1\}\([^"]*\)"\{0,1\}$/\1/p'
}
pull_list() {  # pull_list <template> -- helm args: the imagePullSecrets names, in order
  local t=$1; shift 2
  render --show-only "$t" "$@" | awk '
    /imagePullSecrets:/{p=1; next}
    p && /- name: /{sub(/.*- name: /,""); printf "%s ", $0; next}
    p {p=0}'
}
secrets_in() {  # secrets_in <template> <namespace> -- helm args: names of rendered Secrets there
  local t=$1 ns=$2; shift 3
  render --show-only "$t" "$@" | awk -v want="$ns" '
    /^---/{if(k=="Secret" && n==want)print name; k=""; name=""; n=""}
    /^kind: /{k=$2} /^  name: /{name=$2} /^  namespace: /{n=$2}
    END{if(k=="Secret" && n==want)print name}' | sort | tr '\n' ' '
}
refused() {  # refused <description> <message> -- helm args: render fails with that message
  local what=$1 msg=$2; shift 3
  local out; out=$(render "$@")
  if grep -qF -- "$msg" <<<"$out"; then ok "$what"; else bad "$what"; echo "$out" | grep -m2 -i error; fi
}

# The values.yaml defaults, read from the file, so the expectations follow a bump.
val() { grep -E "^  $1: " values.yaml | head -1 | sed -E "s/^  $1: ['\"]?([^'\"]*)['\"]?$/\1/"; }
API_IMG=$(grep -A10 '^api:' values.yaml | grep -m1 -E "^  image: " | sed -E "s/^  image: ['\"]?([^'\"]*)['\"]?$/\1/")
WEB_IMG=$(grep -A10 '^webGUI:' values.yaml | grep -m1 -E "^  image: " | sed -E "s/^  image: ['\"]?([^'\"]*)['\"]?$/\1/")
AGENT_IMG=$(grep -A10 '^tsmAgent:' values.yaml | grep -m1 -E "^  image: " | sed -E "s/^  image: ['\"]?([^'\"]*)['\"]?$/\1/")
RT_IMG=$(grep -A200 '^tsmAgent:' values.yaml | grep -A10 '^  restoreTests:' | grep -m1 -E "^    image: " | sed -E "s/^    image: ['\"]?([^'\"]*)['\"]?$/\1/")
moved() { sed "s|^ghcr.io/isstech/|$1/isstech/|" <<<"$2"; }
D=$(printf 'c%.0s' $(seq 64))

# -- values.yaml: every private product image pinned by digest ------------------------
for pair in "api.image:$API_IMG" "webGUI.image:$WEB_IMG" "tsmAgent.image:$AGENT_IMG" \
            "tsmAgent.restoreTests.image:$RT_IMG"; do
  key=${pair%%:*}; img=${pair#*:}
  expect "values.yaml: $key is ghcr.io/isstech/ and pinned by digest" \
    bash -c '[[ $1 =~ ^ghcr\.io/isstech/[a-z0-9._/:-]+@sha256:[0-9a-f]{64}$ ]]' _ "$img"
done
expect "values.yaml: imageRegistry defaults to ghcr.io" \
  bash -c "grep -A80 '^imageCredentials:' values.yaml | grep -qE '^  imageRegistry: \"ghcr.io\"$'"
expect "values.yaml: tsmAgent.image is the chart's issassist.shippedAgentImage (change both together)" \
  bash -c 'grep -A3 "define \"issassist.shippedAgentImage\"" templates/_helpers.tpl | grep -qxF "$1"' _ "$AGENT_IMG"

# -- the rewrite: default ghcr.io leaves every image as given -------------------------
expect "default: api image as in values.yaml" test "$(image_of $API --)" = "$API_IMG"
expect "default: webGUI image as in values.yaml" test "$(image_of $WEB --)" = "$WEB_IMG"
expect "default: agent image as in values.yaml" test "$(image_of $AGENT --)" = "$AGENT_IMG"
expect "tsmAgent.restoreTests.image \"\": the chart's default digest" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE -- --set-string tsmAgent.restoreTests.image=)" = "$RT_IMG"
expect "default: restore-test image to the agent as in values.yaml" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE --)" = "$RT_IMG"
expect "--reuse-values from a release without imageRegistry: ghcr.io" \
  test "$(image_of $API -- --set imageCredentials.imageRegistry=null)" = "$API_IMG"
expect "imageRegistry: ghcr.io renders byte for byte what the default renders" \
  test "$(render | sha256sum)" = "$(render --set imageCredentials.imageRegistry=ghcr.io | sha256sum)"

# -- registry.isstech.io ---------------------------------------------------------------
on=(--set imageCredentials.imageRegistry=$ISS)
expect "$ISS: api image moved, digest kept" test "$(image_of $API -- "${on[@]}")" = "$(moved $ISS "$API_IMG")"
expect "$ISS: webGUI image moved, digest kept" test "$(image_of $WEB -- "${on[@]}")" = "$(moved $ISS "$WEB_IMG")"
expect "$ISS: agent image moved, digest kept" test "$(image_of $AGENT -- "${on[@]}")" = "$(moved $ISS "$AGENT_IMG")"
expect "$ISS: both sync CronJobs moved" \
  test "$(render --show-only $CRON "${on[@]}" --set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc.tls.enabled=false | grep -cF "image: \"$(moved $ISS "$AGENT_IMG")\"")" = 2
expect "$ISS: restore-test image to the agent moved, digest kept" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE -- "${on[@]}")" = "$(moved $ISS "$RT_IMG")"
expect "$ISS: no ghcr.io/isstech/ image is left in the whole render" \
  test "$(render "${on[@]}" | grep -cE '^ +image: .*ghcr\.io/isstech/')" = 0
expect "$ISS: every image that is not IssTech's on ghcr.io is unchanged" \
  test "$(render | grep -E '^ +image: ' | grep -v 'ghcr.io/isstech/' | sort | sha256sum)" = "$(render "${on[@]}" | grep -E '^ +image: ' | grep -v "$ISS/isstech/" | sort | sha256sum)"
expect "$ISS: the Kasten probe image (public, pulled without a Secret) is not moved" \
  bash -c 'grep -qx "  IA_KASTEN_RT_IMAGE: \"ghcr.io/isstech/issassist-restore-scanner@sha256:$1\"" <<<"$2"' _ "$D" \
  "$(render "${on[@]}" --show-only templates/issassist/api/kasten-configmap.yaml --set kastenConnector.enabled=true --set kastenConnector.restoreTests.enabled=true --set kastenConnector.restoreTests.image=ghcr.io/isstech/issassist-restore-scanner@sha256:$D)"

# -- a customer mirror or any other reference is never moved --------------------------
for ref in "mirror.customer.example/isstech/issassist-api@sha256:$D" \
           "mirror.customer.example:5000/ghcr.io/isstech/issassist-api@sha256:$D" \
           "ghcr.io/isstechx/issassist-api@sha256:$D" \
           "ghcr.io/other/isstech/issassist-api@sha256:$D" \
           "ghcr.io.customer.example/isstech/issassist-api@sha256:$D"; do
  expect "$ISS: api.image $ref is left as given" \
    test "$(image_of $API -- "${on[@]}" --set "api.image=$ref")" = "$ref"
done
mirror_rt="mirror.customer.example/ibm/tsm-client:8.1.24@sha256:$D"
expect "$ISS: a customer's restore-test image is left as given" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE -- "${on[@]}" --set "tsmAgent.restoreTests.image=$mirror_rt")" = "$mirror_rt"

# -- a pull-through mirror of the customer's own as imageRegistry ---------------------
mir=(--set imageCredentials.imageRegistry=mirror.customer.example:5000 --set imageCredentials.existingSecret=mirror-pull)
expect "custom imageRegistry: api image moved there" \
  test "$(image_of $API -- "${mir[@]}")" = "$(moved mirror.customer.example:5000 "$API_IMG")"
expect "custom imageRegistry: restore-test image moved there" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE -- "${mir[@]}")" = "$(moved mirror.customer.example:5000 "$RT_IMG")"
expect "custom imageRegistry: pods list the operator's Secret first, managed second (as before)" \
  test "$(pull_list $API -- "${mir[@]}")" = "mirror-pull isstech-managed-pull "
expect "custom imageRegistry: restore tests pull with the operator's Secret" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${mir[@]}")" = "mirror-pull"

# -- imageRegistry refused when it is not a host --------------------------------------
for v in "https://registry.isstech.io" "registry.isstech.io/isstech" "Registry.IsStech.io" \
         "registry.isstech.io:" "-bad.example" "a b"; do
  refused "imageRegistry '$v' refused" 'imageCredentials.imageRegistry must be a registry hostname[:port]' -- \
    --set-string "imageCredentials.imageRegistry=$v"
done
refused "imageRegistry '' refused" 'imageCredentials.imageRegistry must be a registry hostname[:port]' -- \
  --set-string imageCredentials.imageRegistry=
refused "managedRegistry ghcr.io refused (the own credential's host)" \
  'imageCredentials.managedRegistry must be IssTech' -- --set imageCredentials.managedRegistry=ghcr.io
refused "$ISS with managedByIssTech: false refused (nothing else can log in there)" \
  'imageCredentials.imageRegistry is the managed registry' -- "${on[@]}" --set imageCredentials.managedByIssTech=false

# -- the pull Secret follows the host --------------------------------------------------
for t in $API $WEB $AGENT $SA; do
  expect "default: $t lists own first, managed second" \
    test "$(pull_list $t --)" = "isstech-repository-auth isstech-managed-pull "
  expect "own PAT (existingSecret) on ghcr.io: $t lists it first (K3)" \
    test "$(pull_list $t -- --set imageCredentials.existingSecret=ghcr-pull)" = "ghcr-pull isstech-managed-pull "
  expect "$ISS: $t lists the managed Secret first" \
    test "$(pull_list $t -- "${on[@]}")" = "isstech-managed-pull isstech-repository-auth "
  expect "$ISS with existingSecret: $t lists managed first, the operator's second" \
    test "$(pull_list $t -- "${on[@]}" --set imageCredentials.existingSecret=ghcr-pull)" = "isstech-managed-pull ghcr-pull "
done
expect "$ISS: CronJobs list the managed Secret first" \
  test "$(pull_list $CRON -- "${on[@]}" --set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc.tls.enabled=false)" = "isstech-managed-pull isstech-repository-auth isstech-managed-pull isstech-repository-auth "
expect "a managedRegistry of another host: the managed Secret first when imageRegistry is that host" \
  test "$(pull_list $API -- --set imageCredentials.managedRegistry=reg.test.example --set imageCredentials.imageRegistry=reg.test.example)" = "isstech-managed-pull isstech-repository-auth "
expect "a managedRegistry of another host: $ISS is then an ordinary host (own first)" \
  test "$(pull_list $API -- --set imageCredentials.managedRegistry=reg.test.example "${on[@]}")" = "isstech-repository-auth isstech-managed-pull "

# restore tests, in sp-restore-tests
expect "default: restore tests pull with isstech-repository-auth, rendered there" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET --)/$(secrets_in $RT sp-restore-tests --)" = "isstech-repository-auth/isstech-repository-auth "
expect "own PAT on ghcr.io: restore tests pull with existingSecret, nothing rendered" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- --set imageCredentials.existingSecret=ghcr-pull)/$(secrets_in $RT sp-restore-tests -- --set imageCredentials.existingSecret=ghcr-pull)" = "ghcr-pull/"
expect "$ISS: restore tests pull with isstech-managed-pull" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}")/$(env_value $AGENT IA_K8S_RESTORE_TEST_MANAGED_PULL_SECRET -- "${on[@]}")" = "isstech-managed-pull/isstech-managed-pull"
expect "$ISS: restore-tests.yaml renders no pull Secret (never the managed one as a release object)" \
  test "$(secrets_in $RT sp-restore-tests -- "${on[@]}")" = ""
expect "$ISS: the managed Secret in sp-restore-tests is still only the empty hook" \
  test "$(secrets_in $M sp-restore-tests -- "${on[@]}")/$(render --show-only $M "${on[@]}" | grep -c 'helm.sh/hook: post-install,post-upgrade')" = "isstech-managed-pull /1"
expect "$ISS: the whole render has no isstech-managed-pull Secret that is not a hook" \
  test "$(render "${on[@]}" | awk '/^---/{if(k=="Secret"&&n=="isstech-managed-pull"&&!h)c++; k="";n="";h=0} /^kind: /{k=$2} /^  name: /{n=$2} /helm.sh\/hook:/{h=1} END{if(k=="Secret"&&n=="isstech-managed-pull"&&!h)c++; print c+0}')" = 0
expect "$ISS with existingSecret: restore tests still pull with isstech-managed-pull" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}" --set imageCredentials.existingSecret=ghcr-pull)" = "isstech-managed-pull"
expect "$ISS: tsmAgent.restoreTests.imagePullSecret set wins" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}" --set tsmAgent.restoreTests.imagePullSecret=rt-pull)" = "rt-pull"
expect "$ISS: tsmAgent.restoreTests.imagePullSecret none wins" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}" --set tsmAgent.restoreTests.imagePullSecret=none)" = ""
expect "$ISS: a customer's restore-test image is pulled as before (isstech-repository-auth)" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}" --set "tsmAgent.restoreTests.image=$mirror_rt")" = "isstech-repository-auth"
expect "$ISS, clusterScoped.create false (no managed Secret there): restore tests as before" \
  test "$(env_value $AGENT IA_K8S_RESTORE_TEST_IMAGE_PULL_SECRET -- "${on[@]}" --set clusterScoped.create=false)" = "isstech-repository-auth"

# -- digests required -------------------------------------------------------------------
for key in api.image webGUI.image tsmAgent.image tsmAgent.restoreTests.image; do
  for v in "ghcr.io/isstech/x:1.5.0-marker42" "ghcr.io/isstech/x" "ghcr.io/isstech/x@sha256:abc" \
           "ghcr.io/isstech/x@sha256:$(printf 'C%.0s' $(seq 64))" "ghcr.io/isstech/x@sha512:$D" \
           " ghcr.io/isstech/x@sha256:$D" "GHCR.IO/isstech/x@sha256:$D"; do
    refused "$key '$v' refused" "$key must be pinned by digest" -- --set-string "$key=$v"
  done
  # tsmAgent.restoreTests.image "" means the chart's default digest (as before #643 step 3).
  [ "$key" = tsmAgent.restoreTests.image ] || \
    refused "$key '' refused" "$key must be pinned by digest" -- --set-string "$key="
  out=$(render --set-string "$key=ghcr.io/isstech/x:1.5.0-marker42")
  expect "$key: the refusal does not repeat the value" bash -c '! grep -q marker42 <<<"$1"' _ "$out"
  expect "$key: the refusal says how to find the digest" grep -q 'docker buildx imagetools inspect' <<<"$out"
done
expect "a tag in front of the digest is accepted and kept" \
  test "$(image_of $API -- --set "api.image=ghcr.io/isstech/issassist-api:1.6.0-12@sha256:$D")" = "ghcr.io/isstech/issassist-api:1.6.0-12@sha256:$D"
expect "a digest without a tag is accepted" \
  test "$(image_of $WEB -- --set "webGUI.image=ghcr.io/isstech/issassist-webgui@sha256:$D")" = "ghcr.io/isstech/issassist-webgui@sha256:$D"
expect "tsmAgent.enabled false: a tag-only agent image does not stop the render" \
  test "$(render --set tsmAgent.enabled=false --set tsmAgent.image=ghcr.io/isstech/issassist-tsm-agent:1.5.0 | grep -c 'must be pinned')" = 0

# -- what the API is told (#643 step 4) -------------------------------------------------
expect "API: IA_API_IMAGE is the API image as pulled" \
  test "$(env_value $API IA_API_IMAGE --)/$(env_value $API IA_API_IMAGE -- "${on[@]}")" = "$API_IMG/$(moved $ISS "$API_IMG")"
expect "API: IA_RESTORE_TEST_IMAGE is the restore-test image as pulled" \
  test "$(env_value $API IA_RESTORE_TEST_IMAGE --)/$(env_value $API IA_RESTORE_TEST_IMAGE -- "${on[@]}")" = "$RT_IMG/$(moved $ISS "$RT_IMG")"
expect "API: no IA_RESTORE_TEST_IMAGE with the agent off" \
  bash -c '! grep -q "name: IA_RESTORE_TEST_IMAGE$" <<<"$1"' _ "$(render --show-only $API --set tsmAgent.enabled=false)"

# -- the render sets in ci/ still lint with the registry moved --------------------------
until="aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)"
for f in ci/*-values.yaml; do
  expect "helm lint --strict $f with $ISS" \
    bash -c 'helm lint --strict . -f "$1" --set-string "$2" --set imageCredentials.imageRegistry=registry.isstech.io >/dev/null 2>&1' _ "$f" "$until"
done

[ "$fail" = 0 ] && echo "all checks passed"
exit "$fail"
