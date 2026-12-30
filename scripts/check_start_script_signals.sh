#!/usr/bin/env bash
# Behaviour checks for the start script the chart renders when the agent's gRPC runs
# mutual TLS (issassist.certRenewalRestart, #642). Needs docker; not run by the chart
# workflow (it runs only check_*_render.sh). Run from the chart root:
#   bash scripts/check_start_script_signals.sh
#
# The script runs as PID 1 in python:3.14-slim (bash 5.2, as in the agent and API
# images), exactly as rendered, with only these stand-ins: /entrypoint.sh is a small
# Python server that exits 0 on SIGTERM, the certificate paths point at files in the
# container, and the watcher's 300 s / 3600 s waits are cut to 1 s.
#
#   1. `docker stop` (SIGTERM to PID 1) stops the server gracefully within 3 s.
#      PID 1 ignores a signal it has no handler for: without the trap every pod stop
#      was a SIGKILL after the grace period (exit 137).
#   2. A renewed certificate ends the container.
#   3. A watcher that dies ends the container (and stops the server).
#   4. A server that dies ends the container with the server's exit code.
set -u
fail=0
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
image=${IMAGE:-python:3.14-slim}
name="start-script-check-$$"

script=$(helm template t . --show-only templates/issassist/tsm-agent/deployment.yaml \
  | python3 -c '
import sys, yaml
d = yaml.safe_load(sys.stdin)
args = d["spec"]["template"]["spec"]["containers"][0]["args"][1]
print(args[args.index("true || exit 1"):])')
if [ -z "$script" ]; then echo "FAIL could not extract the start script"; exit 1; fi
script=${script//\/entrypoint.sh/\/t\/entry.sh}
script=${script//\/mnt\/certs\/tls.crt/\/t\/mounted.crt}
script=${script//\/app\/data\/cert\/tsm-agent.crt/\/t\/copy.crt}
script=${script//sleep 300/sleep 1}
script=${script//RANDOM % 3600/RANDOM % 1}

setup='mkdir -p /t && echo A > /t/mounted.crt && echo A > /t/copy.crt
cat > /t/entry.sh <<"EOF"
#!/bin/bash
exec python3 -c "
import signal, sys, time
def stop(*_):
    open(\"/t/got-term\", \"w\").close(); sys.exit(0)
signal.signal(signal.SIGTERM, stop)
while True: time.sleep(0.2)
"
EOF
chmod +x /t/entry.sh
'
run() {  # start the container; the rendered script is PID 1
  docker rm -f "$name" >/dev/null 2>&1
  docker run -d --name "$name" "$image" bash -c "$setup
exec bash -c $(printf '%q' "$script")" >/dev/null
  sleep 2
}
gone_within() {  # gone_within <seconds>: the container stopped in time
  local i
  for ((i = 0; i < $1 * 5; i++)); do
    [ "$(docker inspect -f '{{.State.Running}}' "$name" 2>/dev/null)" = true ] || return 0
    sleep 0.2
  done
  return 1
}
code() { docker inspect -f '{{.State.ExitCode}}' "$name"; }
got_term() { docker cp "$name:/t/got-term" - >/dev/null 2>&1; }

# 1. SIGTERM to PID 1
run
start=$(date +%s)
docker stop -t 8 "$name" >/dev/null
took=$(( $(date +%s) - start ))
if [ "$took" -le 3 ] && [ "$(code)" = 0 ] && got_term; then
  ok "SIGTERM to PID 1 reaches the server: stopped in ${took} s, exit 0"
else bad "SIGTERM to PID 1 reaches the server (took ${took} s, exit $(code))"; fi

# 2. renewal
run
docker exec "$name" sh -c 'echo B > /t/mounted.crt'
if gone_within 6 && got_term; then ok "a renewed certificate stops the server and ends the container (exit $(code))"
else bad "a renewed certificate stops the server and ends the container"; fi

# 3. the watcher dies
run
# The watcher is the only bash whose parent is PID 1 (/entrypoint.sh became python).
docker exec "$name" bash -c 'for p in /proc/[0-9]*; do
  [ "$(cat "$p/comm" 2>/dev/null)" = bash ] && [ "$(cut -d" " -f4 "$p/stat")" = 1 ] && kill -9 "${p#/proc/}"
done'
if gone_within 4 && got_term; then ok "a watcher that dies stops the server and ends the container"
else bad "a watcher that dies stops the server and ends the container"; fi

# 4. the server dies
run
docker exec "$name" sh -c 'kill -9 $(for p in /proc/[0-9]*; do grep -q python "$p/comm" 2>/dev/null && echo ${p#/proc/}; done)'
if gone_within 4 && [ "$(code)" = 137 ]; then ok "a server that dies ends the container with its exit code (137)"
else bad "a server that dies ends the container with its exit code (got $(code))"; fi

docker rm -f "$name" >/dev/null 2>&1
[ "$fail" = 0 ] && echo "all checks passed"
exit "$fail"
