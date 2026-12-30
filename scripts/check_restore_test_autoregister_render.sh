#!/usr/bin/env bash
# Render checks for kastenConnector.restoreTests.autoRegister (2026/11/30, mockup
# 2026-11-30-restore-test-key-setup R1): the API registers the restore-test key Helm
# mounted. Run from the chart root:   bash scripts/check_restore_test_autoregister_render.sh
set -u
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
render() { helm template t . -n issassist-staging "$@" 2>&1; }
dep() { render -s templates/issassist/api/deployment.yaml "$@"; }
cm() { render -s templates/issassist/api/kasten-configmap.yaml "$@"; }
rt=(--set kastenConnector.restoreTests.enabled=true)
on=("${rt[@]}" --set kastenConnector.restoreTests.autoRegister=true)
same() { if [ "$(render "${@:2}" | md5sum)" = "$(render "${rt[@]}" | md5sum)" ]; then ok "$1"; else no "$1"; fi; }

# Off renders exactly as before: no key, false, anything but an explicit true, or on
# without restore tests, is the same render as restore tests without the key at all.
same "autoRegister false renders as without it"   "${rt[@]}" --set kastenConnector.restoreTests.autoRegister=false
same "autoRegister null (older release) renders as without it" "${rt[@]}" --set kastenConnector.restoreTests.autoRegister=null
same "only an explicit true switches it on"        "${rt[@]}" --set kastenConnector.restoreTests.autoRegister=yes
same "autoRegisterCluster alone changes nothing"   "${rt[@]}" --set kastenConnector.restoreTests.autoRegisterCluster=x
if [ "$(render --set kastenConnector.restoreTests.autoRegister=true | md5sum)" = "$(render | md5sum)" ]
then ok "on without restore tests renders nothing new"; else no "on without restore tests renders nothing new"; fi
for args in "" "${rt[*]}"; do
  # shellcheck disable=SC2086
  out=$(render $args)
  if echo "$out" | grep -qE 'IA_KASTEN_RT_AUTO_|restore-test-key|fsGroup:|checksum/kasten-rt-auto'
  then no "off ($args): no mount, env or fsGroup"; else ok "off (${args:-defaults}): no mount, env or fsGroup"; fi
done

# On: the token Secret mounted read-only, 0440, with the pod's fsGroup, and the paths
# and identity values -> ConfigMap -> env.
d=$(dep "${on[@]}")
echo "$d" | grep -A2 'mountPath: "/etc/issassist-restore-test-key"' | grep -q 'readOnly: true' \
  && ok "on: mounted read-only at /etc/issassist-restore-test-key" || no "on: mounted read-only at /etc/issassist-restore-test-key"
vol=$(echo "$d" | awk '/^      volumes:/{v=1} v && /- name: restore-test-key$/{f=1} f' | sed -n '1,12p')
echo "$vol" | grep -q 'secretName: "issassist-restore-test-token"' && ok "on: the chart's token Secret" || no "on: the chart's token Secret"
echo "$vol" | grep -q 'defaultMode: 0440' && ok "on: mode 0440" || no "on: mode 0440"
if echo "$vol" | grep -q 'key: token' && echo "$vol" | grep -q 'key: ca.crt' && ! echo "$vol" | grep -q 'key: namespace'
then ok "on: only token and ca.crt"; else no "on: only token and ca.crt"; fi
echo "$vol" | grep -q 'optional' && no "on: not optional (the pod waits for the token)" || ok "on: not optional (the pod waits for the token)"
echo "$d" | grep -qE '^        fsGroup: 1000$' && ok "on: fsGroup 1000 (the image's group)" || no "on: fsGroup 1000 (the image's group)"
llm=(--set aiAnalysis.providers.local.clientTls.secretName=s --set aiAnalysis.providers.local.clientTls.caConfigMap=c
     --set aiAnalysis.providers.local.clientTls.caKey=k --set aiAnalysis.providers.local.clientTls.fsGroup=2000)
[ "$(dep "${on[@]}" "${llm[@]}" | grep -c 'fsGroup:')" = 1 ] && dep "${on[@]}" "${llm[@]}" | grep -qE '^        fsGroup: 2000$' \
  && ok "on with the LLM key: one fsGroup, the LLM's" || no "on with the LLM key: one fsGroup, the LLM's"
echo "$d" | grep -q 'checksum/kasten-rt-auto-register' && ok "on: restarts when the settings change" || no "on: restarts when the settings change"
c=$(cm "${on[@]}")
echo "$c" | grep -q 'IA_KASTEN_RT_AUTO_REGISTER: "true"' && ok "on: API told to register" || no "on: API told to register"
echo "$c" | grep -q 'IA_KASTEN_RT_AUTO_TOKEN_FILE: "/etc/issassist-restore-test-key/token"' && ok "on: token path" || no "on: token path"
echo "$c" | grep -q 'IA_KASTEN_RT_AUTO_CA_FILE: "/etc/issassist-restore-test-key/ca.crt"' && ok "on: CA path" || no "on: CA path"
echo "$c" | grep -q 'IA_KASTEN_RT_AUTO_IDENTITY: "system:serviceaccount:issassist-staging:issassist-restore-test"' \
  && ok "on: who the key must be" || no "on: who the key must be"
echo "$c" | grep -q 'IA_KASTEN_RT_AUTO_CLUSTER: ""' && ok "on: no cluster named by default" || no "on: no cluster named by default"
cm "${on[@]}" --set kastenConnector.restoreTests.autoRegisterCluster=issassist-staging | grep -q 'IA_KASTEN_RT_AUTO_CLUSTER: "issassist-staging"' \
  && ok "on: the named cluster passed" || no "on: the named cluster passed"
# A renamed ServiceAccount: the mount and the identity follow the Secret the chart makes.
r=$(render "${on[@]}" --set kastenConnector.restoreTests.serviceAccountName=rt-key)
if echo "$r" | grep -q 'secretName: "rt-key-token"' && echo "$r" | grep -q 'name: rt-key-token$' \
   && echo "$r" | grep -q 'system:serviceaccount:issassist-staging:rt-key"'
then ok "on: a renamed ServiceAccount is followed"; else no "on: a renamed ServiceAccount is followed"; fi
render "${on[@]}" --set "kastenConnector.restoreTests.autoRegisterCluster=$(printf 'x%.0s' {1..256})" | grep -q 'at most 255 characters' \
  && ok "a cluster name longer than IssAssist's is refused" || no "a cluster name longer than IssAssist's is refused"
# The key itself is never a value or an env var: only a path.
if echo "$d" | awk '/env:/,/volumeMounts:/' | grep -q 'issassist-restore-test-token'
then no "on: the token never reaches an env var"; else ok "on: the token never reaches an env var"; fi
exit $fail
