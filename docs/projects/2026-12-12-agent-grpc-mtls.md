# tsm-agent gRPC: mutual TLS and an ingress NetworkPolicy (#642)

Issue: [IssTech/isstech-issues#642](https://github.com/IssTech/isstech-issues/issues/642), P1, 1.6.0.
Found in the #632 security design review (blocker B1), pre-existing. Blocks #632.
Mockup: R1 and R4 approved by the owner 2026/12/12,
<https://claude.ai/artifact/HwAj6z4QRqFfTPgJhUmv5y> (private). It is deliberately not
copied into this repository: this repository is public, and the same mockup covers
fixes that have not shipped yet.

## The problem

The `tsm-agent-config` ConfigMap set `[connection] tls = false`, and `api-config` set
`[tsm_agent] tls = false`. So the shared gRPC server in issassist-utils used
`add_insecure_port`. No NetworkPolicy selected the agent's pods. Any pod in any
namespace could therefore call every RPC on `tsm-agent:50051`, including the ones that
run with the Operations Center's credential.

## What was already there, and is now used

- **Server.** `issassist_utils.grpc.server.run_grpc_server` with `tls = true` calls
  `ssl_server_credentials(root_certificates=<CA>, require_client_auth=True)`. The
  agent's config already pointed at `cert/issassist-ca.crt`, `cert/tsm-agent.crt` and
  `cert/tsm-agent.key`, which the start script copies from `tsm-agent-cert` and
  `issassist-ca-cert`.
- **Client.** `issassist.tsm.use_tsm_agent` with `tls = true` reads the CA, the client
  certificate and the key, and opens `grpc.aio.secure_channel("tsm-agent:50051")`. gRPC
  checks the server's name, so the agent's certificate must name `tsm-agent`, and it
  does.
- **Certificates.** `tsm-agent-cert` (SAN `tsm-agent`, `localhost`) and `api-cert` both
  carry server and client auth, from `issassist-ca-issuer`. No new Certificate was
  needed, and cert-manager is not reconfigured.

So no Python code changed. The fix is the chart, plus tests in issassist-tsm-agent
and issassist-api that pin the behaviour the chart now relies on.

## What the chart does now

| Piece | Where |
|---|---|
| `tsmAgent.grpc.tls.enabled` (default `true`; missing = `true`; only true/false accepted) | `values.yaml`, helper `issassist.agentGrpcTls` |
| `tls = …` on both sides | `templates/issassist/tsm-agent/configmap.yaml`, `templates/issassist/api/configmap.yaml` |
| `checksum/agent-grpc-tls` on both pod templates | both Deployments: `config.toml` is a subPath mount and never sees a ConfigMap update, so without this a chart upgrade that keeps the image tag would leave the old setting running |
| NetworkPolicy `tsm-agent-ingress`: TCP 50051 from `app.kubernetes.io/name: api` pods only (plus `app.kubernetes.io/component: tsm-agent-sync` when `useCronJobs`) | `templates/issassist/tsm-agent/networkpolicy.yaml`, rendered whatever TLS says |
| Liveness over TLS | the kubelet's `grpc:` probe has no TLS. With TLS on, an `exec` probe runs the same health check with the agent's own certificate to `localhost:50051` |
| Restart on renewal | helper `issassist.certRenewalRestart`, in both start scripts when TLS is on |
| `useCronJobs` with TLS on | fails the render: `sync_client.py` has no certificate options |

### Callers of the agent, found by grep

`host = "tsm-agent"` in `api-config` is the API. `sync-client … --host=tsm-agent` is the
two CronJobs, off by default. Nothing else: restore-test pods are started by the agent
and driven through the Kubernetes API (exec), so the agent connects out, not in. Bob
runs are in another namespace. The web GUI only mounts the agent's public messaging
certificate. Agent replicas coordinate through Valkey, not through each other's gRPC.
The probe runs inside the container, so the policy does not apply to it.

## Certificate rotation

Both processes read their certificate once, from a copy the start script makes. A
hash annotation cannot follow a renewal: the Secret's content is made by cert-manager
after the render, and the next `helm upgrade` may be months away. So, while TLS is on,
each start script runs `/entrypoint.sh` in the background with a small loop next to
it. Every 300 s the loop compares the mounted `/mnt/certs/tls.crt` (a directory mount,
which Kubernetes updates) with the copy. When they differ, it waits `RANDOM % 3600`
seconds, then sends SIGTERM to the server. The container exits with 143, and the
kubelet starts it again with the new copy. The random wait keeps the three agent
replicas, which share one Secret, from restarting together. The 72 h `renewBefore`
leaves ample margin.

Rejected:

- **In-process reload** (`grpc.dynamic_ssl_server_credentials` on the server, and a
  channel rebuild on the client). It lives in issassist-utils, a fourth repository
  with two consumers. Its behaviour under `grpc.aio` is unproven here.
- **A liveness probe that fails on a changed certificate.** The kubelet would restart
  every replica within the same minute.
- **Reloader-style controllers.** A new third-party component at every customer and
  Dark Site.

## Rollout

The annotation changes on both Deployments, so both roll in the same upgrade, in
whichever order. The API never hard-fails on an unreachable agent:
`use_tsm_agent` logs `Could not connect to TSM agent` and keeps the client. gRPC then
reconnects with backoff (1 s, at most 15 s). While the agent's RollingUpdate is half
done, a new connection may land on an old, plaintext replica and fail. The next try
lands elsewhere. `issassist-api/src/issassist/tests/test_tsm_agent_tls.py` pins the
no-crash behaviour.

## Traps

- **gRPC aborts the process** (not an exception) when given a private key without a
  certificate chain. The API's config therefore needs both `client_cert_path` and
  `client_pkey_path`, which the chart always sets.
- **`IA_SERVER_TLS`** (agent) overrides `[connection] tls`. The chart does not set it.
  An operator who adds it by hand can turn TLS off on one side only.
- **CA rotation** (`issassist-ca`, 10 years, `rotationPolicy: Always`) re-keys the CA.
  cert-manager does not re-issue leaf certificates when that happens. This is
  pre-existing and affects every internal TLS link in the chart, not only this one.

## Tests

- `scripts/check_agent_grpc_mtls_render.sh`: 57 checks. 31 fail on origin/review. The
  26 that pass there check things that already existed (the certificates and the
  labels) or TLS-off behaviour that must stay the same.
- issassist-tsm-agent `src/tsm_agent/tests/test_grpc_mtls.py`: 7 tests against the
  real `run_grpc_server` with runtime-generated certificates. Each was seen to fail:
  with `tls=False` (the old chart value), 3 fail. With `require_client_auth=False`,
  2 fail. A misnamed certificate given the right name fails 1. A client given the
  right CA fails 1.
- issassist-api `src/issassist/tests/test_tsm_agent_tls.py`: 4 tests. Each was seen
  to fail under a mutation of `use_tsm_agent`.
- Done by hand: the rendered probe script run against a live mTLS server (exit 0), a
  plaintext server (1) and no server (1). The rendered renewal loop simulated with
  shortened sleeps: it stays up while the certificate is unchanged, and exits 143
  after it changes.
