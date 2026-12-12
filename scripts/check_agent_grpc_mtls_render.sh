#!/usr/bin/env bash
# Render checks for the tsm-agent's gRPC port (#642): mutual TLS between the API and
# the agent (tsmAgent.grpc.tls.enabled, on by default), the ingress NetworkPolicy that
# lets only the API reach port 50051, and the restart on certificate renewal.
# Run from the chart root:
#   bash scripts/check_agent_grpc_mtls_render.sh
set -u
fail=0
render() { helm template t . "$@" 2>&1; }
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() {  # expect <description> <grep pattern> -- helm args...
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then ok "$what"; else bad "$what"; fi
}
expect_not() {
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then bad "$what"; else ok "$what"; fi
}
# The `tls = ` line of one ConfigMap's config.toml section. $1: show-only path,
# $2: the TOML section, rest: helm args.
tls_line() {
  local file=$1 section=$2; shift 2
  render --show-only "$file" "$@" | awk -v s="[$section]" '
    $1 == s { inside=1; next }
    /^    \[/ { inside=0 }
    inside && /^    tls = / { print $3; exit }'
}
check_tls() {  # check_tls <description> <expected> -- helm args...
  local what=$1 want=$2; shift 3
  local agent api
  agent=$(tls_line templates/issassist/tsm-agent/configmap.yaml connection "$@")
  api=$(tls_line templates/issassist/api/configmap.yaml tsm_agent "$@")
  if [ "$agent" = "$want" ]; then ok "$what: agent [connection] tls = $want"
  else bad "$what: agent [connection] tls = $want (got '${agent}')"; fi
  if [ "$api" = "$want" ]; then ok "$what: API [tsm_agent] tls = $want"
  else bad "$what: API [tsm_agent] tls = $want (got '${api}')"; fi
}

# --- TLS on both sides -------------------------------------------------------------
check_tls "default"                     true --
check_tls "enabled: true"               true -- --set tsmAgent.grpc.tls.enabled=true
check_tls "enabled: false (dev)"        false -- --set tsmAgent.grpc.tls.enabled=false
check_tls "the string \"false\""        false -- --set-string tsmAgent.grpc.tls.enabled=false
# --reuse-values from a chart without the key carries no grpc at all: on.
check_tls "grpc gone (older release)"   true -- --set tsmAgent.grpc=null
check_tls "tls gone"                    true -- --set tsmAgent.grpc.tls=null
check_tls "enabled gone"                true -- --set tsmAgent.grpc.tls.enabled=null

msg='tsmAgent.grpc.tls.enabled must be true or false'
expect "a typo fails rather than meaning on or off" "$msg" -- --set-string tsmAgent.grpc.tls.enabled=flase
expect "\"no\" fails"                               "$msg" -- --set-string tsmAgent.grpc.tls.enabled=no
expect "tls: false as a shorthand fails" 'tsmAgent.grpc.tls must be a map' -- --set tsmAgent.grpc.tls=false
expect "grpc: false as a shorthand fails" 'tsmAgent.grpc must be a map' -- --set tsmAgent.grpc=false

# The paths the two sides read are the certificates the chart issues and mounts.
for f in 'ca_cert_path = "cert/issassist-ca.crt"' 'server_cert_path = "cert/tsm-agent.crt"' \
         'server_pkey_path = "cert/tsm-agent.key"'; do
  expect "agent config: $f" "^    $f\$" -- --show-only templates/issassist/tsm-agent/configmap.yaml
done
for f in 'host = "tsm-agent"' 'client_cert_path = "cert/api.crt"' 'client_pkey_path = "cert/api.key"'; do
  expect "API config: $f" "^    $f\$" -- --show-only templates/issassist/api/configmap.yaml
done

# --- The certificates: cert-manager, the chart's own CA issuer ----------------------
for cert in tsm-agent api; do
  file="templates/certificates/${cert}.yaml"
  out=$(render --show-only "$file")
  if grep -q '^kind: Certificate$' <<<"$out" && grep -q "secretName: ${cert}-cert$" <<<"$out" \
     && grep -q 'name: issassist-ca-issuer$' <<<"$out"; then
    ok "Certificate ${cert}-cert from issassist-ca-issuer"
  else bad "Certificate ${cert}-cert from issassist-ca-issuer"; fi
done
if render --show-only templates/certificates/tsm-agent.yaml | grep -qE '^    - "tsm-agent"$'; then
  ok "the agent's certificate names tsm-agent, the host the API checks"
else bad "the agent's certificate names tsm-agent, the host the API checks"; fi
for cert in tsm-agent api; do
  if render --show-only "templates/certificates/${cert}.yaml" | grep -qE '^ +- (server|client) auth$'; then
    ok "${cert}-cert carries the usage mutual TLS needs"
  else bad "${cert}-cert carries the usage mutual TLS needs"; fi
done
if render --show-only templates/certificates/api.yaml | grep -qE '^  - client auth$'; then
  ok "api-cert is a client certificate"; else bad "api-cert is a client certificate"; fi

# --- The NetworkPolicy ---------------------------------------------------------------
np() { render --show-only templates/issassist/tsm-agent/networkpolicy.yaml "$@"; }
want_np=$(cat <<'EOF'
spec:
  podSelector:
    matchLabels:
      app.kubernetes.io/name: tsm-agent
  policyTypes:
    - Ingress
  ingress:
    - from:
        - podSelector:
            matchLabels:
              app.kubernetes.io/name: api
      ports:
        - protocol: TCP
          port: 50051
EOF
)
for args in "" "--set tsmAgent.grpc.tls.enabled=false" "--set tsmAgent.grpc=null"; do
  # shellcheck disable=SC2086
  got=$(np $args | sed -n '/^spec:/,$p')
  if [ "$got" = "$want_np" ]; then ok "NetworkPolicy: only the API pods, only TCP 50051 (${args:-default})"
  else bad "NetworkPolicy: only the API pods, only TCP 50051 (${args:-default})"; echo "$got"; fi
done
# The policy's selectors must match the pods they mean.
if render --show-only templates/issassist/tsm-agent/deployment.yaml \
   | grep -qE '^ +app.kubernetes.io/name: tsm-agent$'; then ok "the agent's pods carry the label the policy selects"
else bad "the agent's pods carry the label the policy selects"; fi
if render --show-only templates/issassist/api/deployment.yaml | awk '/^  template:/{t=1} t' \
   | grep -qE '^ +app.kubernetes.io/name: api$'; then ok "the API's pods carry the label the policy admits"
else bad "the API's pods carry the label the policy admits"; fi
# Nothing but the API Deployment runs pods with that label (every option on): every
# workload object that carries it, `kind name`.
holders=$(render -f ci/all-optional-values.yaml \
  --set-string "aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)" | awk '
  function flush() { if (hit && kind ~ /^(Deployment|StatefulSet|DaemonSet|ReplicaSet|Job|CronJob|Pod)$/) print kind, name; kind=""; name=""; hit=0; meta=0 }
  /^---/ { flush(); next }
  /^kind: / { kind=$2 }
  /^metadata:/ { meta=1; next }
  meta && /^  name: / { name=$2; meta=0 }
  /^ +app.kubernetes.io\/name: api$/ { hit=1 }
  END { flush() }' | sort -u)
if [ "$holders" = "Deployment api" ]; then ok "only the API Deployment runs pods labelled name=api"
else bad "only the API Deployment runs pods labelled name=api (found: ${holders:-nothing})"; fi
expect_not "no policy without the agent" 'name: tsm-agent-ingress' -- --set tsmAgent.enabled=false

# The old CronJobs: refused with TLS on, admitted by the policy with TLS off.
expect "useCronJobs with TLS on fails" 'tsmAgent.sync.useCronJobs cannot be used with tsmAgent.grpc.tls.enabled' -- \
  --set tsmAgent.sync.useCronJobs=true
expect "useCronJobs with TLS gone (older release) fails" 'tsmAgent.sync.useCronJobs cannot be used' -- \
  --set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc=null
cron=(--set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc.tls.enabled=false)
if np "${cron[@]}" | grep -qE '^ +app.kubernetes.io/component: tsm-agent-sync$'; then
  ok "useCronJobs, TLS off: the policy admits the sync pods"; else bad "useCronJobs, TLS off: the policy admits the sync pods"; fi
n=$(render --show-only templates/cronjobs.yaml "${cron[@]}" | grep -cE '^            app.kubernetes.io/component: tsm-agent-sync$')
if [ "$n" = 2 ]; then ok "both CronJobs' pods carry that label"; else bad "both CronJobs' pods carry that label (got $n)"; fi
expect_not "without useCronJobs the policy admits nothing else" 'tsm-agent-sync' -- \
  --show-only templates/issassist/tsm-agent/networkpolicy.yaml

# --- The pods: restart on the switch, probe, renewal ---------------------------------
for d in tsm-agent api; do
  file="templates/issassist/${d}/deployment.yaml"
  on=$(render --show-only "$file" | grep 'checksum/agent-grpc-tls:')
  off=$(render --show-only "$file" --set tsmAgent.grpc.tls.enabled=false | grep 'checksum/agent-grpc-tls:')
  if [ -n "$on" ] && [ -n "$off" ] && [ "$on" != "$off" ]; then
    ok "$d: switching TLS changes the pod template (one helm upgrade rolls it)"
  else bad "$d: switching TLS changes the pod template (one helm upgrade rolls it)"; fi
  expect "$d: TLS on restarts on certificate renewal" 'cert-manager renewed the certificate' -- --show-only "$file"
  expect_not "$d: TLS off starts as before" 'cert-manager renewed' -- --show-only "$file" --set tsmAgent.grpc.tls.enabled=false
  if render --show-only "$file" --set tsmAgent.grpc.tls.enabled=false | grep -qE '^              /entrypoint.sh$'; then
    ok "$d: TLS off still runs /entrypoint.sh"; else bad "$d: TLS off still runs /entrypoint.sh"; fi
done
expect "agent: the renewal check compares with the agent's copy" 'cat "/app/data/cert/tsm-agent.crt"' -- \
  --show-only templates/issassist/tsm-agent/deployment.yaml
expect "api: the renewal check compares with the API's copy" 'cat "/app/data/cert/api.crt"' -- \
  --show-only templates/issassist/api/deployment.yaml

# The start script as PID 1 (security review F2/F5/F7). Behaviour, with docker:
# scripts/check_start_script_signals.sh.
for d in tsm-agent api; do
  file="templates/issassist/${d}/deployment.yaml"
  expect "$d: TERM and INT are passed on to the server (bash is PID 1)" \
    "^ +trap 'stopping=1; kill -TERM \"\\\$server\" 2>/dev/null' TERM INT\$" -- --show-only "$file"
  expect "$d: the script waits until the server has exited" '^ +while kill -0 "\$server" 2>/dev/null; do$' -- --show-only "$file"
  expect "$d: server or watcher ending ends the container" '^ +wait -n "\$server" "\$watcher"$' -- --show-only "$file"
  expect "$d: the mounted path is quoted" 'cat "/mnt/certs/tls.crt" 2>/dev/null' -- --show-only "$file"
done
agent=templates/issassist/tsm-agent/deployment.yaml
# The kubelet's gRPC probe cannot do TLS: with TLS on it would kill every agent.
probe_on=$(render --show-only "$agent" | sed -n '/livenessProbe:/,/timeoutSeconds:/p')
if grep -q 'grpc.secure_channel("localhost:50051"' <<<"$probe_on" && ! grep -qE '^ +grpc:$' <<<"$probe_on"; then
  ok "agent, TLS on: liveness is a TLS health check, not the kubelet's plaintext gRPC probe"
else bad "agent, TLS on: liveness is a TLS health check, not the kubelet's plaintext gRPC probe"; fi
for f in /app/data/cert/issassist-ca.crt /app/data/cert/tsm-agent.crt /app/data/cert/tsm-agent.key; do
  if grep -qE -- "^ +- ${f}\$" <<<"$probe_on"; then ok "agent probe reads $f"; else bad "agent probe reads $f"; fi
done
probe_off=$(render --show-only "$agent" --set tsmAgent.grpc.tls.enabled=false | sed -n '/livenessProbe:/,/timeoutSeconds:/p')
if grep -qE '^ +grpc:$' <<<"$probe_off" && ! grep -q 'exec:' <<<"$probe_off"; then
  ok "agent, TLS off: the kubelet's gRPC probe as before"; else bad "agent, TLS off: the kubelet's gRPC probe as before"; fi

[ "$fail" = 0 ] && echo "all checks passed"
exit "$fail"
