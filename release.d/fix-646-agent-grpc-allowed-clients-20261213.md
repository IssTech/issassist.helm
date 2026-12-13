---
release: 1.6.0
date: 2026/12/13
---
### The Storage Protect agent answers only the API (#646)

- **What it is:** with mutual TLS on (`tsmAgent.grpc.tls.enabled`, the default), the
  IBM Storage Protect agent (`tsm-agent`, port 50051) now also checks the name in the
  caller's certificate. It answers the API and refuses every other certificate,
  including the other certificates the chart issues from the same CA and the agent's
  own.
- **Where it is:** a new key, `tsmAgent.grpc.allowedClients`, **default `[]`**, which
  means the API's own names: `api`, `api.<namespace>.svc` and
  `api.<namespace>.svc.cluster.local`. It is rendered as `[connection]
  allowed_client_names` in the `tsm-agent-config` ConfigMap. No screens.
- **What changed for them:**
  - **Nothing to set.** Leave `allowedClients` empty. A list you set may only narrow
    the API's names; any other name, `localhost` or a wildcard stops the render with a
    message. There is no setting that turns the check off.
  - **The API's certificate gets two more names** (`api.<namespace>.svc` and
    `api.<namespace>.svc.cluster.local`, in `api-cert`). cert-manager re-issues it on
    the upgrade, and the API restarts once within the following hour to load it, as on
    any renewal (log line `cert-manager renewed the certificate: restarting in N s to
    load it (#642)`). The API is answered before and after that restart.
  - A refused caller gets `UNAUTHENTICATED` with the text `client not allowed`, and the
    agent logs one WARNING per certificate per minute, with the certificate's SHA-256
    fingerprint and issuer: `grpc: refused a client certificate not on the allowed list
    (sha256 …, issuer …) (#646)`.
  - **The agent's command-line client cannot call an agent that runs TLS**, not even
    inside the agent's pod with the agent's own certificate.
  - The agent's liveness check runs with the agent's own certificate. The agent refuses
    it like any other caller, and the check counts exactly that answer as alive.
  - **Install the chart and the agent image of the same release together.** The agent
    of this release does not start with TLS on unless the chart gives it the list.
  - With `tsmAgent.grpc.tls.enabled: false` (development only) nothing changes.
- **Where the detail is:** [docs/projects/2026-12-13-agent-allowed-clients.md](../docs/projects/2026-12-13-agent-allowed-clients.md)
