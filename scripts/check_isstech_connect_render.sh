#!/usr/bin/env bash
# Render checks for api.issTechConnect (IA-0084, isstech-issues#621): the IssTech
# Dashboard address is the default for every installation, "" switches the connection
# off, and a Dark Site never gets an address. Run from the chart root:
#   bash scripts/check_isstech_connect_render.sh
set -u
fail=0
default_url='https://dashboard.int.isstech.io'
render() { helm template t . "$@" 2>&1; }
expect() {  # expect <description> <grep pattern> -- helm args...
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
expect_not() {
  local what=$1 pattern=$2; shift 3
  if render "$@" | grep -qE -- "$pattern"; then echo "FAIL $what"; fail=1; else echo "ok   $what"; fi
}
url_of() { render "$@" | grep -A1 'name: IA_DASHBOARD_URL$' | tail -1 | sed 's/^ *//'; }
expect_url() {  # expect_url <description> <exact value line> -- helm args...
  local what=$1 want=$2; shift 3
  if [ "$(url_of "$@")" = "value: $want" ]; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
# Everything the connection renders: the env vars and the Secret.
none='IA_DASHBOARD_(URL|ACTIVATION_CODE|SECRET_KEY|CA_CERT_PATH)|name: api-isstech-connect'
dark=(--set global.darkSite=true)
ca=(--set api.issTechConnect.caCertPath=/etc/proxy-ca/ca.crt)

# 1. Default: every installation gets the IssTech Dashboard address.
expect_url "default: IA_DASHBOARD_URL is the IssTech Dashboard" "\"${default_url}\"" --
expect "default: the activation code comes from the Secret" 'name: IA_DASHBOARD_ACTIVATION_CODE' --
expect "default: the connection Secret renders"             'name: api-isstech-connect' --

# 2. Dark Site wins over the address, also over an address set explicitly.
expect_not "darkSite: nothing of the connection renders"           "$none" -- "${dark[@]}"
expect_not "darkSite + explicit url: still nothing"                "$none" -- "${dark[@]}" \
  --set api.issTechConnect.url=https://dashboard.example.test
expect_not "darkSite + caCertPath: no CA path either"              "$none" -- "${dark[@]}" "${ca[@]}"
expect_not "darkSite as the string \"true\": nothing"              "$none" -- --set-string global.darkSite=true
# Fails closed like IA_DARK_SITE (ai-analysis-configmap.yaml): only a literal false is
# not dark, so a missing or unreadable darkSite never sends an address.
expect_not "darkSite missing (older release values): nothing"      "$none" -- --set global.darkSite=null
expect_not "darkSite \"yes\" (not false): nothing"                 "$none" -- --set-string global.darkSite=yes
expect_url "darkSite as the string \"false\": the address renders" "\"${default_url}\"" -- \
  --set-string global.darkSite=false

# 3. An explicit "" switches the connection off: no env, no Secret.
expect_not "url \"\": nothing of the connection renders" "$none" -- --set api.issTechConnect.url=
expect_not "url blank: nothing"                          "$none" -- --set "api.issTechConnect.url= "
expect_not "url \"\" + caCertPath: nothing"              "$none" -- --set api.issTechConnect.url= "${ca[@]}"

# 4. A custom address is used as given.
expect_url "custom url: used as given" '"https://dashboard.example.test"' -- \
  --set api.issTechConnect.url=https://dashboard.example.test
expect "custom url + caCertPath: the CA path renders" 'name: IA_DASHBOARD_CA_CERT_PATH' -- "${ca[@]}"

# `helm upgrade --reuse-values` from a release without the key (master had none): renders, off.
expect     "issTechConnect gone (older release) renders" '^kind: Deployment' -- --set api.issTechConnect=null
expect_not "issTechConnect gone: nothing"                "$none" -- --set api.issTechConnect=null

# 5. The Secret is kept when the connection is switched off (fix/621-keep-connect-secret):
# its generated secret-key decrypts the stored enrolment, so `url: ""` or darkSite must
# not delete it. Checked inside the Secret's own document, not anywhere in the render.
keep_of() {
  render "$@" | awk '
    /^---/ { doc=0; secret=0 }
    /^kind: Secret$/ { secret=1 }
    /^kind: / && !/^kind: Secret$/ { secret=0 }
    secret && /^  name: api-isstech-connect$/ { doc=1 }
    doc && /^    helm\.sh\/resource-policy: "?keep"?$/ { found=1 }
    END { print found ? "keep" : "none" }'
}
if [ "$(keep_of)" = "keep" ]; then echo "ok   the connection Secret carries helm.sh/resource-policy: keep"
else echo "FAIL the connection Secret carries helm.sh/resource-policy: keep"; fail=1; fi

# The default address is the one documented, and only the API carries it.
if grep -qE "^    url: \"${default_url}\"" values.yaml; then echo "ok   values.yaml carries the default address"
else echo "FAIL values.yaml carries the default address"; fail=1; fi
owners=$(render | awk '
  function flush() { if (hit) print kind, name; kind=""; name=""; hit=0; meta=0 }
  /^---/ { flush(); next }
  /^kind: / { kind=$2 }
  /^metadata:/ { meta=1; next }
  meta && /^  name: / { name=$2; meta=0 }
  /IA_DASHBOARD_URL/ { hit=1 }
  END { flush() }' | sort -u)
if [ "$owners" = "Deployment api" ]; then echo "ok   only the API Deployment carries IA_DASHBOARD_URL"
else echo "FAIL only the API Deployment carries IA_DASHBOARD_URL (found: ${owners:-nothing})"; fail=1; fi

exit $fail
