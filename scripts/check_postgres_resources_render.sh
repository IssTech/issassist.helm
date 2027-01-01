#!/usr/bin/env bash
# Render checks for the Postgres memory requests (2027/01/01). Run from the chart root:
#   bash scripts/check_postgres_resources_render.sh
# Without requests a Postgres pod is BestEffort, the first thing the kernel kills when the
# node runs short: staging's tsm-agent-postgres was SIGKILLed (exit 137) during upgrades on
# 2026/12/29 and 2026/12/31, while three agent pods started and migrated. A request makes
# it Burstable. No limit by default: a database hitting a memory limit is killed outright.
set -u
fail=0
render() { helm template t . "$@" 2>&1; }
dep() {  # dep <name> -- helm args: the rendered Deployment only
  local name=$1; shift
  render "$@" | awk -v n="$name" '
    /^---/ { if (doc ~ /kind: Deployment\n/ && doc ~ ("\n  name: " n "\n")) print doc; doc=""; next }
    { doc = doc $0 "\n" }
    END { if (doc ~ /kind: Deployment\n/ && doc ~ ("\n  name: " n "\n")) print doc }'
}
check() {  # check <description> <deployment> <pattern> <want 0|1> -- helm args
  local what=$1 name=$2 pattern=$3 want=$4; shift 5
  if dep "$name" "$@" | tr '\n' '~' | grep -qE -- "$pattern"; then got=1; else got=0; fi
  if [ "$got" = "$want" ]; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
REQ='resources:~ +requests:~ +cpu: '
check "api-postgres requests memory 512Mi by default"       api-postgres       "requests:~ +cpu: [^~]+~ +memory: 512Mi"  1 --
check "tsm-agent-postgres requests memory 1Gi by default"   tsm-agent-postgres "requests:~ +cpu: [^~]+~ +memory: 1Gi"    1 --
check "api-postgres has a cpu request by default"           api-postgres       "$REQ"                                     1 --
check "api-postgres has no limit by default"                api-postgres       'limits:'                                  0 --
check "tsm-agent-postgres has no limit by default"          tsm-agent-postgres 'limits:'                                  0 --
check "an operator's request is used"                       tsm-agent-postgres 'memory: 3Gi'                              1 -- --set tsmAgent.postgres.resources.requests.memory=3Gi
check "an operator may set a limit"                         api-postgres       'limits:~ +memory: 2Gi'                    1 -- --set api.postgres.resources.limits.memory=2Gi
check "requests: null renders no resources"                  api-postgres       'resources:'                               0 -- --set api.postgres.resources.requests=null
check "old values without the key still render requests"    tsm-agent-postgres 'memory: 1Gi'                              1 -- --set tsmAgent.postgres.resources=null
exit $fail
