# The tsm-agent answers only the API's certificate (#646)

Builds on [2026-12-12-agent-grpc-mtls.md](2026-12-12-agent-grpc-mtls.md) (#642).

## What

With mutual TLS on, the agent checks the DNS names (subject alternative names) of the
caller's certificate against `[connection] allowed_client_names` and answers only a
match. The check lives in issassist-utils (`run_grpc_server` installs it whenever TLS
is on), so other gRPC servers built on it get the same behaviour.

- **Fail-closed.** With TLS on, an empty or invalid list stops the agent at start-up.
  The chart never renders an empty list.
- **Exact names.** Case-insensitive, no wildcards, `localhost` not accepted (every
  certificate the chart issues carries it). The subject's common name is not used.
- **One answer for every refusal:** `UNAUTHENTICATED`, `client not allowed`.
- **Logged** as a WARNING with the certificate's SHA-256 fingerprint and issuer, once
  a minute per certificate.

## Chart

| | |
|---|---|
| `issassist.apiCertNames` (`_helpers.tpl`) | `api`, `api.<ns>.svc`, `api.<ns>.svc.cluster.local` |
| `api-cert` dnsNames | `issassist.apiCertNames` + `localhost` |
| `tsmAgent.grpc.allowedClients` | `[]` = `issassist.apiCertNames`; a list may only narrow it |
| `tsm-agent-config` | `allowed_client_names = [...]` |

Because the list and the certificate come from one helper they cannot drift apart.
`scripts/check_agent_grpc_mtls_render.sh` asserts that every rendered name is in
`api-cert`'s dnsNames, that no other Certificate in the chart carries one of them
(with every option on), that `localhost` is never rendered, and that any other name
stops the render.

## Liveness probe

The exec probe added in #642 calls the health service over localhost with the agent's
own certificate. The agent refuses that certificate like any other, so the probe
counts the exact refusal as alive: it still fails on a closed port, a failed TLS
handshake or no answer within the timeout. The agent logs its own certificate from a
loopback address at DEBUG, so the probe does not write a warning each time.

## Upgrade

`api-cert` gains two names, so cert-manager re-issues it and the API restarts once
within the hour (the #642 renewal watcher). The old certificate already carries `api`,
which is on the list, so the API is answered throughout. Chart and agent image of this
release must be installed together.
