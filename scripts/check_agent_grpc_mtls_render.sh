#!/usr/bin/env bash
# Render checks for the tsm-agent's gRPC port (#642): mutual TLS between the API and
# the agent (tsmAgent.grpc.tls.enabled, on by default), the ingress NetworkPolicy that
# lets only the API reach port 50051, and the restart on certificate renewal; and the
# names the agent answers (tsmAgent.grpc.allowedClients, #646).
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

# --- The names the agent answers (#646) ----------------------------------------------
# allowed_client_names in the agent's config, one name per line. $@: helm args.
allowed() {
  render --show-only templates/issassist/tsm-agent/configmap.yaml "$@" \
    | sed -n 's/^    allowed_client_names = \[\(.*\)\]$/\1/p' | tr ',' '\n' | tr -d '" '
}
# api-cert's dnsNames, one per line. $@: helm args.
api_cert_names() {
  render --show-only templates/certificates/api.yaml "$@" \
    | sed -n '/^  dnsNames:/,/^  [a-z]/p' | sed -n 's/^    - "\(.*\)"$/\1/p'
}
check_allowed() {  # check_allowed <description> <expected, space-separated> -- helm args...
  local what=$1 want=$2; shift 3
  local got names missing=""
  got=$(allowed "$@" | tr '\n' ' ' | sed 's/ $//')
  if [ "$got" = "$want" ]; then ok "$what: allowed_client_names = $want"
  else bad "$what: allowed_client_names = $want (got '${got}')"; fi
  names=$(api_cert_names "$@")
  for n in $got; do grep -qxF -- "$n" <<<"$names" || missing="$missing $n"; done
  if [ -n "$got" ] && [ -z "$missing" ]; then ok "$what: every allowed name is in api-cert's dnsNames"
  else bad "$what: every allowed name is in api-cert's dnsNames (not there:${missing:- the list is empty})"; fi
  if grep -qxF localhost <<<"$(allowed "$@")"; then bad "$what: localhost is never an allowed name"
  else ok "$what: localhost is never an allowed name"; fi
}
check_allowed "default"            "api api.issassist.svc api.issassist.svc.cluster.local" -- -n issassist
check_allowed "another namespace"  "api api.backup.svc api.backup.svc.cluster.local" -- -n backup
check_allowed "allowedClients gone (older release)" "api api.issassist.svc api.issassist.svc.cluster.local" -- \
  -n issassist --set tsmAgent.grpc.allowedClients=null
check_allowed "grpc gone (older release)" "api api.issassist.svc api.issassist.svc.cluster.local" -- \
  -n issassist --set tsmAgent.grpc=null
check_allowed "narrowed to the short name" "api" -- -n issassist --set 'tsmAgent.grpc.allowedClients={api}'
check_allowed "narrowed to the long name" "api.issassist.svc.cluster.local" -- \
  -n issassist --set 'tsmAgent.grpc.allowedClients={api.issassist.svc.cluster.local}'
# TLS off (the only way the old sync CronJobs run): the agent ignores the list, and it
# still renders, so turning TLS back on needs nothing else.
check_allowed "TLS off, useCronJobs" "api api.issassist.svc api.issassist.svc.cluster.local" -- \
  -n issassist --set tsmAgent.sync.useCronJobs=true --set tsmAgent.grpc.tls.enabled=false
# The list can only narrow: any name api-cert does not carry stops the render.
msg='tsmAgent.grpc.allowedClients: every name must be one of the API'
for name in tsm-agent localhost api-postgres '*.issassist.svc' api.other.svc API; do
  expect "allowedClients {$name} stops the render" "$msg" -- -n issassist --set-string "tsmAgent.grpc.allowedClients[0]=$name"
done
expect "allowedClients as a string stops the render" 'tsmAgent.grpc.allowedClients must be a list' -- \
  --set-string tsmAgent.grpc.allowedClients=api
# No other certificate the chart issues carries an allowed name (every option on):
# `secretName dnsName` for every Certificate, then the ones naming the API.
all_certs=$(render -n issassist -f ci/all-optional-values.yaml \
  --set-string "aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)" | awk '
  /^---/ { cert=0; sec=""; dns=0; next }
  /^kind: Certificate$/ { cert=1 }
  cert && /^  secretName: / { sec=$2 }
  cert && /^  dnsNames:/ { dns=1; next }
  cert && dns && /^    - / { gsub(/"/, "", $2); print sec, $2; next }
  dns && !/^    / { dns=0 }')
holders=$(while read -r n; do awk -v n="$n" '$2 == n { print $1 }' <<<"$all_certs"; done \
  < <(allowed -n issassist) | sort -u | tr '\n' ' ' | sed 's/ $//')
if [ "$holders" = "api-cert" ]; then ok "only api-cert carries an allowed name"
else bad "only api-cert carries an allowed name (found: ${holders:-nothing})"; fi
# The probe uses the agent's own certificate, which the agent refuses: only that exact
# refusal counts as alive.
probe=$(render --show-only "$agent" | sed -n '/livenessProbe:/,/timeoutSeconds:/p')
if grep -qF 'e.code() == grpc.StatusCode.UNAUTHENTICATED' <<<"$probe" \
   && grep -qF 'e.details() == "client not allowed")' <<<"$probe"; then
  ok "agent probe: the agent's fixed refusal counts as alive, nothing else does"
else bad "agent probe: the agent's fixed refusal counts as alive, nothing else does"; fi

# NOTES.txt warns when the agent image is not this chart's release: an agent image
# from before #646 does not apply allowedClients. `helm template` does not render
# NOTES.txt, and `helm install --dry-run` needs a cluster with Helm 3, so the warning
# is the helper issassist.agentImageReleaseWarning, rendered here through a probe
# template in a throwaway copy of the chart. $@: helm args.
if grep -qF 'include "issassist.agentImageReleaseWarning" .' templates/NOTES.txt; then
  ok "NOTES.txt prints issassist.agentImageReleaseWarning"
else bad "NOTES.txt prints issassist.agentImageReleaseWarning"; fi
notes_dir=$(mktemp -d)
trap 'rm -rf "$notes_dir"' EXIT
cp -r . "$notes_dir/chart"
printf '%s\n' '# {{ include "issassist.agentImageReleaseWarning" . | replace "\n" " " }}' \
  > "$notes_dir/chart/templates/zz-notes-probe.yaml"
notes() { helm template t "$notes_dir/chart" --show-only templates/zz-notes-probe.yaml "$@" 2>&1; }
app=$(sed -n 's/^appVersion: *"\{0,1\}\([^"]*\)"\{0,1\}$/\1/p' Chart.yaml)
img=ghcr.io/isstech/issassist-tsm-agent
warn='is not tagged with this chart.s'
check_notes() {  # check_notes <description> <warn|quiet> -- helm args...
  local what=$1 want=$2; shift 3
  local out; out=$(notes "$@")
  if ! grep -q '^# ' <<<"$out"; then bad "$what: NOTES rendered"; echo "$out" | head -3; return; fi
  if grep -q "$warn" <<<"$out"; then got=warn; else got=quiet; fi
  if [ "$got" = "$want" ]; then ok "$what: NOTES $want"; else bad "$what: NOTES $want (got $got)"; fi
}
# Images are pinned by digest (#643 step 3): the tag is read in front of the digest.
D=$(printf 'b%.0s' $(seq 64))
check_notes "default image"                     quiet -- 
check_notes "image tag = appVersion"            quiet -- --set "tsmAgent.image=$img:$app@sha256:$D"
check_notes "image tag = appVersion-build"      quiet -- --set "tsmAgent.image=$img:$app-262@sha256:$D"
check_notes "older image"                       warn  -- --set "tsmAgent.image=$img:1.4.2@sha256:$D"
check_notes "older image, registry with port"   warn  -- --set "tsmAgent.image=reg.local:5000/isstech/issassist-tsm-agent:1.4.2@sha256:$D"
check_notes "digest without a tag (cannot be checked)" warn -- --set "tsmAgent.image=$img@sha256:$D"
check_notes "a sha- tag that is not the shipped image" warn -- --set "tsmAgent.image=$img:sha-0123abc@sha256:$D"
check_notes "older image, TLS off"              quiet -- --set "tsmAgent.image=$img:1.4.2@sha256:$D" --set tsmAgent.grpc.tls.enabled=false
check_notes "older image, agent off"            quiet -- --set "tsmAgent.image=$img:1.4.2@sha256:$D" --set tsmAgent.enabled=false

[ "$fail" = 0 ] && echo "all checks passed"
exit "$fail"
