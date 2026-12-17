#!/usr/bin/env bash
# Render checks for isstech-issues#682, the chart's two Postgres Deployments (api-postgres,
# tsm-agent-postgres). The API's and the agent's halves are in
# check_api_security_context_render.sh and check_agent_key_mode_render.sh. Run from the
# chart root:
#   bash scripts/check_postgres_key_mode_render.sh
#   * The start script copies the server's TLS key out of its Secret volume to
#     /etc/postgresql/certs/tls.key (postgresql.conf's ssl_key_file). The copy is 0600
#     from the moment it exists. Before, `cp -R` created it 0644 and `chmod -R 755` made
#     it 0755 before the final `chmod 600`.
#   * No recursive chmod. The directory and tls.crt keep 0755.
#   * The copies are regular files, not the Secret volume's ..data symlinks, and the
#     lines leave exactly what postgresql.conf reads: tls.crt and tls.key.
#   * Both Deployments are Recreate, one replica, and no PodDisruptionBudget selects
#     them: a rollout stops the old database before the new one opens its RWO claim.
# scripts/check_postgres_key_mode_live.sh starts the pinned Postgres image with these
# lines and checks that it serves SSL (needs docker; manual).
set -u
fail=0
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
script() {  # the Postgres container's start script as rendered: <template> -- helm args
  local t=$1; shift; [ "${1:-}" = "--" ] && shift
  render --show-only "$t" "$@" | sed -n '/^          args:/,/^          ports:/p'
}

# Runs the start script's certificate lines as rendered, in a scratch directory laid out
# as Kubernetes lays out a Secret volume (files 0644 in a timestamped directory, ..data
# and each key a symlink into it), and records tls.key's mode before every command and
# at the end (a DEBUG trap; `source` would not fire it, eval does). stat -L follows a
# symlink to the file Postgres would open. chown is replaced by `true`: the image's
# postgres user does not exist here. Prints "final=<mode> seen=<every mode> files=<...>".
key_modes() {
  local t=$1 d out; shift
  d=$(mktemp -d)
  mkdir -p "$d/etc/postgresql/_certs/..2026_12_17_00_00_00.1"
  for f in tls.key tls.crt ca.crt; do
    echo "$f" >"$d/etc/postgresql/_certs/..2026_12_17_00_00_00.1/$f"
    chmod 644 "$d/etc/postgresql/_certs/..2026_12_17_00_00_00.1/$f"
    ln -s "..data/$f" "$d/etc/postgresql/_certs/$f"
  done
  ln -s ..2026_12_17_00_00_00.1 "$d/etc/postgresql/_certs/..data"
  script "$t" "$@" \
    | sed -n '/\/etc\/postgresql\/certs/,/chmod 600 \/etc\/postgresql\/certs\/tls.key/p' \
    | sed -e 's/^ *//' -e '$s/ *&& *\\$//' -e "s#/etc/postgresql#$d/etc/postgresql#g" \
          -e 's/chown -R postgres:postgres [^&]*/true /' >"$d/certs.sh"
  if [ ! -s "$d/certs.sh" ]; then rm -rf "$d"; echo "final=none seen=none files=none"; return; fi
  out=$(bash -c '
    set -T; k=$1; lines=$(cat "$2")
    trap "stat -L -c %a \"\$k\" 2>/dev/null" DEBUG; eval "$lines"; rc=$?; trap - DEBUG
    [ "$rc" = 0 ] || echo "rc=$rc"
    stat -L -c %a "$k"' _ "$d/etc/postgresql/certs/tls.key" "$d/certs.sh" 2>&1)
  local files
  files=$(cd "$d/etc/postgresql/certs" 2>/dev/null && find . -mindepth 1 -printf '%P:%y:%m\n' | sort | tr '\n' ' ')
  rm -rf "$d"
  printf 'final=%s seen=%s files=%s\n' "$(tail -n1 <<<"$out")" "$(sort -u <<<"$out" | tr '\n' ' ')" "$files"
}

for t in templates/dependencies/api-postgres/deployment.yaml \
         templates/dependencies/tsm-agent-postgres/deployment.yaml; do
  name=$(basename "$(dirname "$t")")
  modes=$(key_modes "$t" --)
  expect "$name: the certificate lines run and leave tls.key 0600 (${modes%% files=*})" \
    test "${modes%% *}" = "final=600"
  expect "$name: tls.key is 0600 from the moment it exists, never 0644 or 0755" \
    bash -c 'test "$(sed -e "s/.* seen=//" -e "s/ files=.*//" <<<"$1")" = "600 "' _ "$modes"
  expect "$name: the copies are tls.crt 0755 and tls.key 0600, regular files (${modes##* files=})" \
    test "${modes##* files=}" = "tls.crt:f:755 tls.key:f:600 "
  s=$(script "$t" --)
  expect "$name: no recursive chmod" bash -c '! grep -qE "chmod [^&]*-R|chmod -R" <<<"$1"' _ "$s"
  expect "$name: tls.key is copied under umask 077" \
    grep -qF '(umask 077 && cp /etc/postgresql/_certs/tls.key /etc/postgresql/certs/tls.key) && \' <<<"$s"
  expect "$name: the start script still ends in docker-entrypoint.sh with postgresql.conf" \
    bash -c 'grep -qF "/usr/local/bin/docker-entrypoint.sh \\" <<<"$1" && grep -qF -- "-c config_file=/etc/postgresql/postgresql.conf" <<<"$1"' _ "$s"
done
# -- Recreate (#682 review): each database is one pod on a ReadWriteOnce claim. The
# default RollingUpdate starts the new pod before the old one stops: on another node it
# stays Pending on a Multi-Attach error and `helm upgrade --wait` times out; on the same
# node two postmasters open one data directory. Recreate stops the old pod first.
strategy() {  # the Deployment's spec.strategy as compact JSON: <template> -- helm args
  local t=$1; shift; [ "${1:-}" = "--" ] && shift
  render --show-only "$t" "$@" | python3 -I -c '
import json, sys, yaml
d = yaml.safe_load(sys.stdin)
print(json.dumps(d["spec"].get("strategy"), sort_keys=True))'
}
until="aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)"
for t in templates/dependencies/api-postgres/deployment.yaml \
         templates/dependencies/tsm-agent-postgres/deployment.yaml; do
  name=$(basename "$(dirname "$t")")
  for set in "default:" "all-optional:-f ci/all-optional-values.yaml --set-string $until" \
             "staging-like:-f ci/staging-like-values.yaml --set-string $until"; do
    read -ra args <<<"${set#*:}"
    st=$(strategy "$t" -- "${args[@]}")
    expect "$name (${set%%:*}): strategy is exactly Recreate ($st)" \
      test "$st" = '{"type": "Recreate"}'
  done
  expect "$name: one replica (Recreate assumes a single pod on the RWO claim)" \
    bash -c "helm template t . --namespace issassist --show-only $t | grep -qx '  replicas: 1'"
done
expect "no PodDisruptionBudget selects a chart Postgres pod (all-optional set)" \
  bash -c "! helm template t . --namespace issassist -f ci/all-optional-values.yaml --set-string '$until' \
    | python3 -I -c '
import sys, yaml
for d in yaml.safe_load_all(sys.stdin):
    if d and d.get(\"kind\") == \"PodDisruptionBudget\" and \"postgres\" in str(d[\"spec\"].get(\"selector\")):
        print(d[\"metadata\"][\"name\"])' | grep -q ."

expect "postgresql.conf reads exactly certs/tls.crt and certs/tls.key from the copy" \
  test "$(render --show-only templates/configmaps.yaml | grep -oE "/etc/postgresql/certs/[a-z.]+" | sort -u | tr '\n' ' ')" \
    = "/etc/postgresql/certs/tls.crt /etc/postgresql/certs/tls.key "
exit $fail
