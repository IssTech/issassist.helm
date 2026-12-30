#!/usr/bin/env bash
# Render checks for api.publicUrlCheck.caBundleSecret (IA-0007 #372): the CA bundle the
# API trusts when saving the public API URL makes it call itself there. Run from the
# chart root:
#   bash scripts/check_public_url_check_render.sh
set -u
fail=0
render() { helm template t . "$@" 2>&1; }
expect() {  # expect <description> <grep pattern> -- helm args...
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
expect_not() {
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then echo "FAIL $what"; fail=1; else echo "ok   $what"; fi
}
# A name nothing else in the chart uses, so every object that mentions it is found.
secret="self-check-ca-$(od -An -N4 -tx1 /dev/urandom | tr -d ' \n')"
on=(--set "api.publicUrlCheck.caBundleSecret.name=${secret}")

expect_not "off by default: no env"               'IA_SELF_CHECK_CA_BUNDLE' --
expect_not "off by default: no mount"             'self-check-ca' --
expect "on: the env names the mounted file" 'value: "/etc/issassist/self-check-ca/ca.crt"' -- "${on[@]}"
expect "on: the Secret is the one named"    "secretName: \"${secret}\"" -- "${on[@]}"
expect "on: the default key is ca.crt"      'key: "ca.crt"' -- "${on[@]}"
expect "on: another key is taken as ca.crt" 'key: "bundle.pem"' -- "${on[@]}" \
  --set api.publicUrlCheck.caBundleSecret.key=bundle.pem
expect "on: a blank key falls back to ca.crt" 'key: "ca.crt"' -- "${on[@]}" \
  --set "api.publicUrlCheck.caBundleSecret.key= "
if render "${on[@]}" | grep -A2 'mountPath: "/etc/issassist/self-check-ca"' | grep -q 'readOnly: true'
then echo "ok   on: the mount is read-only"; else echo "FAIL on: the mount is read-only"; fail=1; fi
if render "${on[@]}" | grep -A3 "secretName: \"${secret}\"" | grep -q 'optional: true'
then echo "ok   on: a missing Secret does not stop the API"; else echo "FAIL on: optional"; fail=1; fi
expect_not "a blank name is off"            'self-check-ca' -- --set "api.publicUrlCheck.caBundleSecret.name= "
# `helm upgrade --reuse-values` from a release without the key: it must still render.
expect "publicUrlCheck gone (older release) renders" '^kind: Deployment' -- --set api.publicUrlCheck=null
expect_not "publicUrlCheck gone: off"       'IA_SELF_CHECK_CA_BUNDLE' -- --set api.publicUrlCheck=null
expect "caBundleSecret gone renders"        '^kind: Deployment' -- --set api.publicUrlCheck.caBundleSecret=null

# Only the API Deployment mounts it: every object that names the Secret, with every
# optional component on, must be the API Deployment.
owners=$(render -f ci/all-optional-values.yaml "${on[@]}" \
  --set-string "aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)" | awk -v s="$secret" '
  function flush() { if (hit) print kind, name; kind=""; name=""; hit=0; meta=0 }
  /^---/ { flush(); next }
  /^kind: / { kind=$2 }
  /^metadata:/ { meta=1; next }
  meta && /^  name: / { name=$2; meta=0 }
  index($0, s) { hit=1 }
  END { flush() }' | sort -u)
if [ "$owners" = "Deployment api" ]; then echo "ok   only the API Deployment mounts the CA Secret"
else echo "FAIL only the API Deployment mounts the CA Secret (found: ${owners:-nothing})"; fail=1; fi

exit $fail
