#!/usr/bin/env bash
# Render checks for tsmAgent.restoreTests.capabilities (isstech-issues#685). Run from
# the chart root:
#   bash scripts/check_restore_test_capabilities_render.sh
# The TSM agent drops every capability in its restore-test pods and gives back only
# this list, passed as IA_K8S_RESTORE_TEST_CAPABILITIES (":"-separated). Only the 13
# capabilities Pod Security "baseline" allows may be named: the key can tighten the
# pod, never widen it. The agent refuses any other name too; the chart refuses it first.
set -u
fail=0
D=templates/issassist/tsm-agent/deployment.yaml
DEFAULT='"CHOWN:DAC_OVERRIDE:FOWNER:FSETID:MKNOD:SETFCAP"'
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
env_value() {  # env_value <name> -- helm args: the env var's value, "absent" if none
  local name=$1; shift 2
  local out
  out=$(render --show-only "$D" "$@" | grep -A1 -E "^            - name: $name\$" | sed -n 's/^              value: //p')
  echo "${out:-absent}"
}
refused() {  # refused <helm args...>: the chart stops with the capabilities message
  render "$@" | grep -q 'tsmAgent.restoreTests.capabilities '
}

expect "the default reaches the agent" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES --)" = "$DEFAULT"
expect "values.yaml holds the default list" \
  grep -qF 'capabilities: [CHOWN, DAC_OVERRIDE, FOWNER, FSETID, MKNOD, SETFCAP]' values.yaml
expect "another list reaches the agent as given" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set 'tsmAgent.restoreTests.capabilities={CHOWN,SETUID}')" = '"CHOWN:SETUID"'
expect "a name given twice is passed once" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set 'tsmAgent.restoreTests.capabilities={CHOWN,CHOWN}')" = '"CHOWN"'
# An empty list from a values file: `--set key=[]` is not a list to Helm.
empty=$(mktemp); trap 'rm -f "$empty"' EXIT
printf 'tsmAgent:\n  restoreTests:\n    capabilities: []\n' >"$empty"
expect "an empty list passes an empty value (none given back)" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- -f "$empty")" = '""'
expect "null (a release from before the key): no variable, the agent's default" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set tsmAgent.restoreTests.capabilities=null)" = 'absent'
all="AUDIT_WRITE,CHOWN,DAC_OVERRIDE,FOWNER,FSETID,KILL,MKNOD,NET_BIND_SERVICE,SETFCAP,SETGID,SETPCAP,SETUID,SYS_CHROOT"
expect "all thirteen baseline capabilities are accepted" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set "tsmAgent.restoreTests.capabilities={$all}")" = "\"${all//,/:}\""
# NET_RAW is in Docker's and containerd's default set but not in Pod Security
# "baseline", and a restore has no use for it.
for name in ALL SYS_ADMIN NET_ADMIN SYS_PTRACE DAC_READ_SEARCH NET_RAW chown CAP_CHOWN 'CHOWN:SYS_ADMIN'; do
  expect "refused: $name" refused --set "tsmAgent.restoreTests.capabilities={$name}"
done
expect "refused: a string instead of a list" \
  refused --set tsmAgent.restoreTests.capabilities=CHOWN
expect "tsmAgent.enabled=false still renders" \
  bash -c "helm template t . --namespace issassist --set tsmAgent.enabled=false >/dev/null"
exit $fail
