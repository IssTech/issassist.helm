---
release: 1.6.0
date: 2026/12/12
---
### The Storage Protect agent's connection to the API: mutual TLS and a network rule (#642)

- **What it is:** hardening of the connection between the API and the IBM Storage
  Protect agent (`tsm-agent`, port 50051). Two things now protect it:
  1. **Mutual TLS.** The API and the agent present certificates to each other. The
     agent refuses a caller that has no certificate from the installation's own CA.
     The API refuses an agent whose certificate does not come from that CA, or does
     not carry the name `tsm-agent`. The certificates are the ones the chart already
     issued with cert-manager (`tsm-agent-cert`, `api-cert`, from
     `issassist-ca-issuer`). Nothing new is downloaded or installed, so Dark Site
     installations work as before.
  2. **A network rule.** A new NetworkPolicy, `tsm-agent-ingress`, lets only the API's
     pods reach port 50051. It is there whether TLS is on or off. It is a standard
     Kubernetes NetworkPolicy: Cilium's own configuration is not touched.
- **Where it is:** `values.yaml` → `tsmAgent.grpc.tls.enabled`, **default `true`**. It
  becomes `[connection] tls` in the `tsm-agent-config` ConfigMap and `[tsm_agent] tls` in
  `api-config`. The NetworkPolicy is `tsm-agent-ingress`. There are no screens.
- **What changed for them:**
  - **The default changed: TLS is on.** An upgrade, including one with
    `--reuse-values`, turns it on in one `helm upgrade`. Both the API and the agent
    restart, even if their image tag did not change.
  - **During that upgrade**, the API and the agent each restart once, in whichever
    order Kubernetes picks. Until both have restarted, the API cannot reach the agent.
    The API keeps running and retries every few seconds, at most every 15 seconds.
    Storage Protect pages may show the agent as unavailable for a few minutes: a new
    API pod may take several minutes to start (its first start runs any database
    migrations), and agent pods take traffic as soon as they start. The
    API's log shows `Could not connect to TSM agent: tsm-agent:50051`. An agent job
    that started in that window may fail; it runs again at its next scheduled time,
    or can be run again with Run now. Once both have restarted, nothing needs to be
    done.
  - **`tsmAgent.sync.useCronJobs: true` now stops the render** while TLS is on: the
    old sync CronJobs have no client certificate. **Turn `useCronJobs` off and use the
    scheduled jobs in IssAssist (the default since 1.5.0), or set
    `tsmAgent.grpc.tls.enabled: false`.**
  - `tsmAgent.grpc.tls.enabled` must be `true` or `false`. A typo, or `tls: false`
    written without `enabled`, stops the render with a message. It is not guessed.
  - **Anything else that called the agent directly is refused now**, for example a
    tool on a laptop through a `NodePort` (`tsmAgent.service.type`). `kubectl
    port-forward` and `kubectl exec` still work. Run the agent's command-line client
    inside an agent pod with its own certificate:
    `tsm-agent-cli --ca /app/data/cert/issassist-ca.crt -c /app/data/cert/tsm-agent.crt -p /app/data/cert/tsm-agent.key -H localhost <command>`.
  - **Certificates renew without anyone doing anything.** cert-manager renews both
    certificates 72 hours before they expire (yearly by default,
    `global.certDuration`). Each API and agent container notices within five minutes,
    waits a random time of up to an hour so the replicas do not all go down at once,
    and restarts to load the new certificate. Expect one restart per pod per renewal
    (`RESTARTS` goes up by one in `kubectl get pods`). The log line says
    `cert-manager renewed the certificate: restarting in N s to load it (#642)`. With
    one API replica (the default) that restart is a short API outage at a random time
    within the hour.
  - **Pods now stop cleanly.** With TLS on, a pod that is stopped (an upgrade, a node
    drain, a scale-down) passes the stop signal to the agent or the API, which shut
    down gracefully instead of being killed at the end of the grace period.
  - With TLS on, the agent's liveness check runs inside its container over TLS. The
    kubelet's built-in gRPC probe cannot do TLS. With TLS off it is unchanged.
  - With `tsmAgent.grpc.tls.enabled: false` (development only), the connection is
    unencrypted as before, but the NetworkPolicy still applies.
  - **`helm rollback` to a chart revision before this release turns TLS off again and
    removes the NetworkPolicy.** Roll forward instead where you can.
- **Where the detail is:** [docs/projects/2026-12-12-agent-grpc-mtls.md](../docs/projects/2026-12-12-agent-grpc-mtls.md)
