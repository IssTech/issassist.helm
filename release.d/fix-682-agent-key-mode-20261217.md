---
release: 1.6.0
date: 2026/12/17
---
### The tsm-agent's private keys are readable only by the agent from the start (#682)

- **What it is:** a hardening fix found by a security review. When the tsm-agent starts,
  it copies its two private keys (the one for the API connection and the one for
  messaging) out of their Kubernetes Secrets. Before, each copy was briefly readable by
  every user in the container until the start script locked it down. Now each copy is
  readable only by the agent's user from the moment it is created. The same fix was made
  for the API in #682 (helm#65).
- **Where it is:** the `tsm-agent` Deployment's start script. There is no new
  `values.yaml` key.
- **What changed for them:** **nothing to do.** With a plain `helm upgrade`, the
  tsm-agent restarts once to take on the new start script. The certificates and the
  agent's behaviour are otherwise unchanged.
- **Where the detail is:** isstech-issues#682. `scripts/check_agent_key_mode_render.sh`
  runs the start script's certificate lines and checks the keys' permissions; CI runs
  it on every pull request.
