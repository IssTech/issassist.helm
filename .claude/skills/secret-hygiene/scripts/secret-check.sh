#!/usr/bin/env bash
# secret-check.sh — run before every `git push` in any IssTech repository.
#
#   bash secret-check.sh            # scan what this push would send
#   bash secret-check.sh --staged   # scan only what is staged (pre-commit)
#
# Exit 0 = clean. Exit 1 = something looks like a secret: do NOT push.
# Exit 2 = the check could not run (no docker/gitleaks): do NOT push either.
#
# Never prints a secret value: gitleaks runs with --redact, and the extra
# shape checks print file:line and the rule name only.
set -uo pipefail

MODE="${1:-push}"
TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || { echo "secret-check: not a git repository" >&2; exit 2; }
cd "$TOP" || exit 2
GITLEAKS_IMAGE="zricethezav/gitleaks:v8.24.3"
fail=0

# What this push sends: every local commit that no remote has yet.
# (`HEAD --branches --not --remotes` also covers a brand-new branch with no upstream.)
if [ "$MODE" = "--staged" ]; then
  FILES="$(git diff --cached --name-only --diff-filter=ACMR)"
else
  COMMITS="$(git rev-list HEAD --branches --not --remotes)"
  if [ -z "$COMMITS" ]; then echo "secret-check: nothing unpushed"; exit 0; fi
  FILES="$(git log HEAD --branches --not --remotes --name-only --diff-filter=ACMR --format= | sort -u)"
fi

# 1. gitleaks (same tool and pinned image as the repos' secret-scan.yml).
CFG=""; [ -f .gitleaks.toml ] && CFG="--config /repo/.gitleaks.toml"
if command -v gitleaks >/dev/null 2>&1; then
  if [ "$MODE" = "--staged" ]; then gitleaks git --staged --redact --no-banner -v . || fail=1
  else gitleaks git --redact --no-banner -v --log-opts="HEAD --branches --not --remotes" . || fail=1; fi
elif command -v docker >/dev/null 2>&1; then
  # Mount the repo AND its common git dir at their real paths, so a git
  # worktree (whose .git is a pointer to the main checkout) resolves too.
  COMMON="$(cd "$(git rev-parse --git-common-dir)" && pwd)"
  [ -n "$CFG" ] && CFG="--config $TOP/.gitleaks.toml"
  DOCKER=(docker run --rm --user "$(id -u):$(id -g)" -v "$TOP:$TOP:ro" -w "$TOP"
          -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0='*')
  case "$COMMON" in "$TOP"/*) ;; *) DOCKER+=(-v "$COMMON:$COMMON:ro");; esac
  if [ "$MODE" = "--staged" ]; then
    "${DOCKER[@]}" "$GITLEAKS_IMAGE" git --staged --redact --no-banner -v $CFG "$TOP" || fail=1
  else
    "${DOCKER[@]}" "$GITLEAKS_IMAGE" git --redact --no-banner -v $CFG \
      --log-opts="HEAD --branches --not --remotes" "$TOP" || fail=1
  fi
else
  echo "secret-check: neither gitleaks nor docker is available — cannot check, do not push" >&2
  exit 2
fi

# 2. GitGuardian's own CLI, when a key is configured (it finds things gitleaks
#    does not, e.g. the generic "Bearer Token" in IssDev #668).
if command -v ggshield >/dev/null 2>&1 && [ -n "${GITGUARDIAN_API_KEY:-}" ]; then
  if [ "$MODE" = "--staged" ]; then ggshield secret scan pre-commit || fail=1
  else ggshield secret scan commit-range "$(git rev-list HEAD --branches --not --remotes | tail -1)~1..HEAD" || fail=1; fi
fi

# 3. Files that must never be committed, whatever they contain.
while IFS= read -r f; do
  [ -z "$f" ] && continue
  case "$f" in
    .env|*/.env|.env.*|*/.env.*|*.env-*|*/.env-*)
      case "$f" in *.example|*.sample|*.template) ;; *) echo "BLOCKED  $f  (env file)"; fail=1;; esac;;
    *.log|*/data/debug.log|*.pem|*.key|*.p12|*.pfx|*.kdb|*.sth|*id_rsa*|*kubeconfig*|*.tfstate)
      echo "BLOCKED  $f  (log, key, keystore or state file)"; fail=1;;
  esac
done <<< "$FILES"

# 4. Shapes GitGuardian flags that gitleaks' defaults miss. Checks added lines only.
if [ "$MODE" = "--staged" ]; then DIFF="$(git diff --cached -U0)"
else DIFF="$(git log HEAD --branches --not --remotes -p -U0 --format=)"; fi
printf '%s\n' "$DIFF" | awk '
  /^\+\+\+ b\// { file=substr($0,7); next }
  /^@@/ { split($3,a,","); line=substr(a[1],2)-1; next }
  /^\+/ { line++; s=substr($0,2)
    if (s ~ /gitleaks:allow|ggignore/) next
    # A value that says what it is (test-only, example, ${VAR}) is not what the
    # scanners flag; GitGuardian let 31 "Bearer test-only-..." fixtures through.
    low=tolower(s)
    if (s ~ /[Bb]earer [A-Za-z0-9._~+\/-]{20,}/ && low !~ /bearer (test|fake|example|dummy|not-real)/) r="bearer-token"
    else if (s ~ /(ghp|gho|ghs|ghu)_[A-Za-z0-9]{30,}|github_pat_[A-Za-z0-9_]{40,}/) r="github-token"
    else if (s ~ /sk-ant-[A-Za-z0-9_-]{20,}/)                r="anthropic-key"
    else if (s ~ /xox[abprs]-[A-Za-z0-9-]{20,}/)             r="slack-token"
    else if (s ~ /AKIA[0-9A-Z]{16}/)                         r="aws-key"
    else if (s ~ /-----BEGIN [A-Z ]*PRIVATE KEY-----/)       r="private-key"
    else if (s ~ /https?:\/\/[^\/ :@]+:[^\/ @$%{<]{6,}@/)   r="password-in-url"
    else if (s ~ /^[[:space:]]*(#|\/\/).*[Pp]assword( is:?|:|=) *[^[:space:]]{6,}[[:space:]]*$/ && s !~ /[Pp]assword( is:?|:|=) *[a-z]+[.,;:]?[[:space:]]*$/) r="password-in-comment"
    else next
    print "SHAPE    " file ":" line "  (" r ")"; bad=1 }
  END { exit bad }' || fail=1

if [ "$fail" -ne 0 ]; then
  cat >&2 <<'EOF'

secret-check: STOP — do not push.
  * A real credential: remove it, and if it was EVER pushed, rotate it first (see SKILL.md).
  * A test fixture: build it at runtime instead of writing the literal (see SKILL.md).
EOF
  exit 1
fi
echo "secret-check: clean"
