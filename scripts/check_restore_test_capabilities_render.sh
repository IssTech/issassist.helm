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
  # A failed render is "render-failed", never "absent" (security review I-2): an
  # error must not pass for "no variable".
  local name=$1; shift 2
  local rendered out
  if ! rendered=$(render --show-only "$D" "$@"); then echo "render-failed"; return; fi
  out=$(grep -A1 -E "^            - name: $name\$" <<<"$rendered" | sed -n 's/^              value: //p')
  echo "${out:-absent}"
}
refused() {  # refused <helm args...>: helm exits non-zero AND with the capabilities message
  local rendered
  if rendered=$(render "$@"); then return 1; fi
  grep -q 'tsmAgent.restoreTests.capabilities ' <<<"$rendered"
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
# The allowlist is exactly Pod Security "baseline" (security review I-1): every Linux
# capability outside it is refused, one by one, so a name added to $allowed in
# _helpers.tpl fails here. NET_RAW is in Docker's and containerd's default set but
# not in "baseline", and a restore has no use for it.
beyond="ALL AUDIT_CONTROL AUDIT_READ BLOCK_SUSPEND BPF CHECKPOINT_RESTORE DAC_READ_SEARCH
  IPC_LOCK IPC_OWNER LEASE LINUX_IMMUTABLE MAC_ADMIN MAC_OVERRIDE NET_ADMIN NET_BROADCAST
  NET_RAW PERFMON SYS_ADMIN SYS_BOOT SYS_MODULE SYS_NICE SYS_PACCT SYS_PTRACE SYS_RAWIO
  SYS_RESOURCE SYS_TIME SYS_TTY_CONFIG SYSLOG WAKE_ALARM"
for name in $beyond chown CAP_CHOWN 'CHOWN:SYS_ADMIN'; do
  expect "refused: $name" refused --set "tsmAgent.restoreTests.capabilities={$name}"
done
# Each baseline name alone is accepted, so a name dropped from $allowed fails too.
for name in ${all//,/ }; do
  expect "accepted: $name" \
    test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set "tsmAgent.restoreTests.capabilities={$name}")" = "\"$name\""
done
expect "refused: a string instead of a list" \
  refused --set tsmAgent.restoreTests.capabilities=CHOWN
expect "a failed render is not read as no variable" \
  test "$(env_value IA_K8S_RESTORE_TEST_CAPABILITIES -- --set tsmAgent.restoreTests.capabilities=CHOWN)" = 'render-failed'
expect "tsmAgent.enabled=false still renders" \
  bash -c "helm template t . --namespace issassist --set tsmAgent.enabled=false >/dev/null"
exit $fail
