---
name: secret-hygiene
description: Stop secrets reaching any IssTech repository. Run before EVERY git commit and git push, in every repo (IssControl, IssCRM, IssDev, issassist-*, demo-app, scripts), and whenever writing test fixtures, k8s manifests, .env files, logs or docs that mention credentials. Includes the pre-push scan script and what to do when something was already pushed.
---

# Secret hygiene — nothing secret-shaped leaves this machine

Written 2026/10/18 after a scan of all 39 IssTech repositories. These are what
actually happened. Each rule below exists because of one of them:

| What was committed | Where | Rule |
|---|---|---|
| `.env` with an Anthropic key and a GitHub PAT | IssDev, 2026/06/18 | 1 |
| `.env-obs` with a GitHub PAT | IssDev, 2026/07/02 | 1 |
| `data/debug.log` with a token inside a `git clone https://…@github.com` URL | IssDev, 2026/07/02 | 1, 3 |
| k8s `Secret` with base64 Postgres password **and** the plaintext in a comment | demo-app (public) | 2 |
| A default `staticPassword` in install scripts | tsm-client-scripts (public) | 2 |
| Realistic-looking fake tokens in tests (Slack, Bearer, JWT, AWS, PEM) | IssControl, IssCRM, IssDev — 9 GitGuardian incidents | 4 |

Deleting a file later does **not** remove it from history. Anything ever pushed is leaked.

## The gate: run this before every push

```bash
bash <skills>/secret-hygiene/scripts/secret-check.sh           # before git push
bash <skills>/secret-hygiene/scripts/secret-check.sh --staged  # before git commit
```

It scans every local commit no remote has yet, using:
- gitleaks (pinned Docker image, the repo's `.gitleaks.toml` if present);
- ggshield, when `GITGUARDIAN_API_KEY` is set;
- a list of file types that are never allowed;
- the shapes GitGuardian flags but gitleaks misses (Bearer, `ghp_`, `github_pat_`, `sk-ant-`, `xox?-`, `AKIA`, PEM keys, `user:pass@` URLs, `# Password is: …`).

It never prints a value.

- **Exit 1:** do not push. Fix the cause and run it again.
- **Exit 2:** the check could not run. Do not push either. "The scanner was missing" is not a pass.
- **Never** use `--no-verify`, delete a check, or add an allow-list entry just to get a push through. If you believe a hit is a false positive, say so to the person and let them decide.

## Rules

1. **Never commit these file types**, whatever they contain:
   - `.env` and `.env.*`, except `*.example`;
   - `*.log` and agent `data/` dumps;
   - `*.pem`, `*.key`, `*.p12`, `*.kdb`, `*.sth`;
   - kubeconfigs and `*.tfstate`.

   Every repo's `.gitignore` lists them. Check that it does before the first commit in a repo.
2. **No real value in a manifest, script or doc, ever.**
   - A k8s `Secret` in git holds no data. Use Sealed Secrets or ExternalSecrets, or have the Secret created at deploy time from the vault.
   - Never write a password in a comment "for convenience".
   - Install scripts take passwords from a prompt or an environment variable. A default password shipped in a public script is a password every customer shares.
3. **Logs and error messages carry no credentials.**
   - Build clone URLs with a credential helper, never `https://token@…`.
   - Scrub `Authorization` headers and `user:pass@` from anything logged.
   - Agents must not write debug logs inside the repository.
4. **Test fixtures are built at runtime, not written as literals.** A scanner flags a fake token by its *shape*, however clearly the comment says it is fake. GitGuardian then opens an incident a human has to close.

   ```python
   import secrets
   FAKE_GH = "gh" + "p_" + secrets.token_hex(18)    # shape exists only at runtime
   FAKE_BEARER = "Bearer test-only-" + secrets.token_hex(8)
   KEY = Fernet.generate_key()                       # never a fixed Fernet/PEM literal
   ```

   PEM keys: generate them in the test with `cryptography`.
5. **Secrets come from env or the vault.** They are listed by name in `.env.example` and never given a default in code.

## If something was already pushed

The order matters. Do not start by rewriting history.

1. **Rotate first.** Revoke the credential at its issuer, such as GitHub, Anthropic, Slack, AWS or the database. Then issue a new one and put it where it belongs, in the vault or the k8s Secret. Until it is revoked, it is live in every clone and fork.
2. Tell the owner: the repo, the file, the commit and the credential type. **Never the value.**
3. Remove it from the current tree, and add the path to `.gitignore`.
4. Only then, and only if the owner decides, rewrite history (`git filter-repo`) and force-push. Ask each branch's owner first, because this is destructive.
5. Mark the GitGuardian incident resolved, with the reason "revoked".

## For the security agents

Every security review runs `secret-check.sh` on the change and reports any hit as the most severe finding. A review that could not run the check says so; it does not pass the change.
