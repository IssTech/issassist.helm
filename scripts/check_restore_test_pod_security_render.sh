#!/usr/bin/env bash
# Render checks for the Pod Security Admission labels on sp-restore-tests
# (isstech-issues#683 part 2). Run from the chart root:
#   bash scripts/check_restore_test_pod_security_render.sh
# Kubernetes itself enforces tsmAgent.restoreTests.podSecurity.enforce (default
# baseline) on every pod created in sp-restore-tests, so a compromised tsm-agent
# cannot start a privileged or hostPath pod there. warn and audit are always
# "restricted", for visibility only. "privileged" is accepted only when named
# outright; a missing, null or empty value is baseline, and anything else is refused.
set -u
fail=0
N=templates/namespaces.yaml
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
label() {  # label <mode> -- helm args: the label's value, "absent" if none
  # A failed render is "render-failed", never "absent": an error must not pass for
  # "no label".
  local mode=$1; shift 2
  local rendered out
  if ! rendered=$(render --show-only "$N" "$@"); then echo "render-failed"; return; fi
  out=$(sed -n "s/^    pod-security.kubernetes.io\/$mode: //p" <<<"$rendered")
  echo "${out:-absent}"
}
refused() {  # refused <helm args...>: helm exits non-zero AND with the podSecurity message
  local rendered
  if rendered=$(render "$@"); then return 1; fi
  grep -q 'tsmAgent.restoreTests.podSecurity.enforce ' <<<"$rendered"
}

expect "enforce is baseline by default" test "$(label enforce --)" = "baseline"
expect "warn is restricted" test "$(label warn --)" = "restricted"
expect "audit is restricted" test "$(label audit --)" = "restricted"
expect "values.yaml holds the default" \
  grep -qE '^      enforce: baseline$' values.yaml
# Versions are not pinned (as the Kasten restore-test namespace): "latest" of the
# cluster's own Kubernetes, so a tightened rule applies on upgrade.
for mode in enforce warn audit; do
  expect "no $mode-version label (latest)" test "$(label "$mode-version" --)" = "absent"
done
expect "null (a release from before the key, --reuse-values): baseline" \
  test "$(label enforce -- --set tsmAgent.restoreTests.podSecurity=null)" = "baseline"
expect "empty string: baseline, never privileged" \
  test "$(label enforce -- --set-string tsmAgent.restoreTests.podSecurity.enforce=)" = "baseline"
expect "privileged only when named outright" \
  test "$(label enforce -- --set tsmAgent.restoreTests.podSecurity.enforce=privileged)" = "privileged"
expect "warn stays restricted when enforce is privileged" \
  test "$(label warn -- --set tsmAgent.restoreTests.podSecurity.enforce=privileged)" = "restricted"
# restricted refuses the restore-test pod (it runs as root and needs CHOWN etc.), so
# it would only break restore tests; turn the feature off with clusterScoped.create.
for v in restricted Baseline PRIVILEGED true false 1 none "baseline "; do
  expect "refused: $v" refused --set-string "tsmAgent.restoreTests.podSecurity.enforce=$v"
done
expect "a failed render is not read as no label" \
  test "$(label enforce -- --set-string tsmAgent.restoreTests.podSecurity.enforce=restricted)" = 'render-failed'
expect "clusterScoped.create=false: no namespace, and still renders" \
  bash -c "! helm template t . --namespace issassist --set clusterScoped.create=false | grep -q 'name: sp-restore-tests$'"
exit $fail
