#!/usr/bin/env bash
# Render checks for restore-test-account/ (2026/11/30, mockup 2026-11-30-restore-test-key-
# setup R4): the restore-test account alone, for a Kasten cluster that does not run
# IssAssist. Run from the chart root:   bash scripts/check_restore_test_account_render.sh
set -u
fail=0
ok() { echo "ok   $1"; }
no() { echo "FAIL $1"; fail=1; }
acct() { helm template issassist-rt restore-test-account -n issassist "$@" 2>&1; }
main() { helm template issassist . -n issassist -s templates/kasten/restore-tests.yaml \
           --set kastenConnector.restoreTests.enabled=true "$@" 2>&1; }
body() { grep -v '^# Source: ' | sed '/^$/d'; }

# One template, never two that drift: the file is the main chart's, byte for byte.
cmp -s templates/kasten/restore-tests.yaml restore-test-account/templates/restore-tests.yaml \
  && ok "the template is the main chart's, byte for byte" || no "the template is the main chart's, byte for byte"
v() { grep -E "^$1:" "$2" | head -1; }
[ "$(v version Chart.yaml)" = "$(v version restore-test-account/Chart.yaml)" ] \
  && [ "$(v appVersion Chart.yaml)" = "$(v appVersion restore-test-account/Chart.yaml)" ] \
  && ok "the same version as the main chart" || no "the same version as the main chart"

# Renders what the main chart renders for restore tests, and nothing else.
for args in "" "--set kastenConnector.restoreTests.createNamespace=true" \
            "--set kastenConnector.restoreTests.namespace=rt-lab --set kastenConnector.restoreTests.serviceAccountName=rt-key"; do
  # shellcheck disable=SC2086
  if [ "$(acct $args | body | md5sum)" = "$(main $args | body | md5sum)" ]
  then ok "the same objects as the main chart (${args:-defaults})"; else no "the same objects as the main chart (${args:-defaults})"; fi
done
kinds=$(acct --set kastenConnector.restoreTests.createNamespace=true | grep '^kind:' | sort -u | tr '\n' ' ')
want="kind: ClusterRole kind: ClusterRoleBinding kind: LimitRange kind: Namespace kind: NetworkPolicy kind: ResourceQuota kind: Role kind: RoleBinding kind: Secret kind: ServiceAccount "
[ "$kinds" = "$want" ] && ok "only the account's kinds" || { no "only the account's kinds"; echo "     got: $kinds"; }
out=$(acct --set kastenConnector.restoreTests.createNamespace=true)
if echo "$out" | grep -qE '^kind: (Deployment|StatefulSet|Service|Ingress|ConfigMap|Certificate|Issuer|Job|CronJob|PersistentVolumeClaim)$'
then no "nothing of IssAssist itself"; else ok "nothing of IssAssist itself"; fi
[ "$(echo "$out" | grep -c '^kind: Secret$')" = 1 ] && echo "$out" | grep -q 'type: kubernetes.io/service-account-token' \
  && ok "one Secret: the ServiceAccount token" || no "one Secret: the ServiceAccount token"
echo "$out" | grep -q 'kasten-connector' && no "not the read-only connector" || ok "not the read-only connector"
echo "$out" | grep -qE 'name: issassist-restore-test-token$' && ok "the token Secret the GUI's command reads" || no "the token Secret the GUI's command reads"
acct | grep -q '^kind: Namespace$' && no "no Namespace unless asked" || ok "no Namespace unless asked"
acct --set kastenConnector.restoreTests.enabled=false | grep -q '^kind:' && no "enabled=false renders nothing" || ok "enabled=false renders nothing"
for bad in default kube-system kasten-io issassist; do
  if acct --set kastenConnector.restoreTests.namespace=$bad | grep -q 'must be a namespace set aside'
  then ok "namespace $bad is refused"; else no "namespace $bad is refused"; fi
done
# The command shown in the Web UI's "Another Kasten cluster" tab, as written there.
helm lint --strict restore-test-account >/dev/null 2>&1 && ok "helm lint --strict" || no "helm lint --strict"
# The main chart does not package it: it is a chart of its own.
grep -qx 'restore-test-account/' .helmignore && ok "not packaged inside the main chart" || no "not packaged inside the main chart"
exit $fail
