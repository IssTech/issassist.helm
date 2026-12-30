#!/usr/bin/env bash
# Render checks for isstech-issues#682, the tsm-agent's half (the API's is in
# check_api_security_context_render.sh, helm#65). Run from the chart root:
#   bash scripts/check_agent_key_mode_render.sh
#   * The agent's start script copies two private keys out of their Secret volumes:
#     /app/data/cert/tsm-agent.key (gRPC) and /app/data/messaging.key (messaging).
#     Each is 0600 from the moment it exists. Before, both were created 0644 and the
#     gRPC key went through 0755 (`chmod 755 -R`) before the final `chmod 600`.
#   * No recursive chmod over the certificate directory; the directory and the public
#     files keep 0755 as before.
#   * The certificate lines still run end to end, with and without gRPC TLS, and run
#     again over an existing directory (mkdir -p).
set -u
fail=0
D=templates/issassist/tsm-agent/deployment.yaml
render() { helm template t . --namespace issassist "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <command...>: passes when the command succeeds
  local what=$1; shift
  if "$@"; then ok "$what"; else bad "$what"; fi
}
script() {  # the agent container's start script as rendered -- helm args
  [ "${1:-}" = "--" ] && shift
  render --show-only "$D" "$@" | sed -n '/^          args:/,/^          livenessProbe:/p'
}

# Runs the start script's certificate lines as rendered, in a scratch directory, with
# the source keys 0644 as a Secret volume gives them, and records both keys' modes
# before every command and at the end (a DEBUG trap; `source` would not fire it, eval
# does). chown is replaced by `true`: the tsm_agent user exists only in the image.
# With "twice" the lines run a second time over the result, as after a restart that
# keeps /app/data. Prints "final=<gRPC mode>/<messaging mode> seen=<every pair>".
key_modes() {
  local runs=1 d out
  [ "${1:-}" = "twice" ] && { runs=2; shift; }
  [ "${1:-}" = "--" ] && shift
  d=$(mktemp -d)
  mkdir -p "$d/mnt/certs" "$d/mnt/messaging-certs" "$d/app/data"
  echo key >"$d/mnt/certs/tls.key"; echo crt >"$d/mnt/certs/tls.crt"; echo ca >"$d/mnt/ca.crt"
  echo mkey >"$d/mnt/messaging-certs/tls.key"; echo mcrt >"$d/mnt/messaging-certs/tls.crt"
  chmod 644 "$d/mnt/certs/"* "$d/mnt/messaging-certs/"* "$d/mnt/ca.crt"
  script -- "$@" \
    | sed -n '/mkdir.*\/app\/data\/cert/,/chmod 600 \/app\/data\/messaging.key/p' \
    | sed -e 's/^ *//' -e '$s/ *&& *\\$//' \
          -e "s#/mnt/certs#$d/mnt/certs#g; s#/mnt/messaging-certs#$d/mnt/messaging-certs#g" \
          -e "s#/mnt/issassist-ca.crt#$d/mnt/ca.crt#g; s#/app/data#$d/app/data#g" \
          -e 's/chown -R tsm_agent:tsm_agent [^&]*/true /; s/chown tsm_agent:tsm_agent [^&]*/true /' \
          >"$d/certs.sh"
  if [ ! -s "$d/certs.sh" ]; then rm -rf "$d"; echo "final=none seen=none"; return; fi
  out=$(bash -c '
    set -T; k=$1; m=$2
    modes() { echo "$(stat -c %a "$k" 2>/dev/null || echo -)/$(stat -c %a "$m" 2>/dev/null || echo -)"; }
    lines=$(cat "$3")
    for _ in $(seq "$4"); do
      trap "modes" DEBUG; eval "$lines"; rc=$?; trap - DEBUG
      [ "$rc" = 0 ] || echo "rc=$rc"
    done
    modes' _ "$d/app/data/cert/tsm-agent.key" "$d/app/data/messaging.key" "$d/certs.sh" "$runs" 2>&1)
  rm -rf "$d"
  printf 'final=%s seen=%s\n' "$(tail -n1 <<<"$out")" \
    "$(grep -v '^-/-$' <<<"$out" | sort -u | tr '\n' ' ')"
}

for set in "default:" "gRPC TLS off:--set tsmAgent.grpc.tls.enabled=false"; do
  name=${set%%:*}; read -ra args <<<"${set#*:}"
  modes=$(key_modes -- "${args[@]}")
  expect "$name: the certificate lines run and leave both keys 0600 ($modes)" \
    test "${modes%% *}" = "final=600/600"
  # Before either key exists the pair is "-/-" (filtered); after that each half is
  # "-" (not yet copied) or 600, never anything else.
  expect "$name: both keys are 0600 from the moment they exist, never 0644 or 0755" \
    bash -c 'grep -q "600/600" <<<"$1" && ! grep -oE "[0-9-]+/[0-9-]+" <<<"${1#* seen=}" | grep -qvE "^(-|600)/(-|600)$"' _ "$modes"
done
modes=$(key_modes twice --)
expect "a second run over an existing /app/data/cert succeeds and keeps 0600 ($modes)" \
  bash -c 'test "${1%% *}" = "final=600/600" && ! grep -q "rc=" <<<"$1" && ! grep -oE "[0-9-]+/[0-9-]+" <<<"${1#* seen=}" | grep -qvE "^(-|600)/(-|600)$"' _ "$modes"

s=$(script --)
expect "no recursive chmod in the agent's start script" \
  bash -c '! grep -qE "chmod [^&]*-R|chmod -R" <<<"$1"' _ "$s"
expect "the gRPC key is copied under umask 077" \
  grep -qF '(umask 077 && cp /mnt/certs/tls.key /app/data/cert/tsm-agent.key) && \' <<<"$s"
expect "the messaging key is copied under umask 077" \
  grep -qF '(umask 077 && cp /mnt/messaging-certs/tls.key /app/data/messaging.key) && \' <<<"$s"
expect "the directory and public files keep 0755" \
  grep -qF 'chmod 755 /app/data/cert /app/data/cert/tsm-agent.crt /app/data/cert/issassist-ca.crt && \' <<<"$s"
expect "mkdir -p for the certificate directory" \
  grep -qxF '              mkdir -p /app/data/cert' <<<"$s"
exit $fail
