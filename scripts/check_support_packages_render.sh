#!/usr/bin/env bash
# Render checks for support.packages (isstech-issues#658): the support package volume,
# where a package may be uploaded to (IA_SUPPORT_PACKAGE_STORAGE_HOSTS), TMPDIR on the
# volume and the API's limits (review L6). Run from the chart root:
#   bash scripts/check_support_packages_render.sh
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
refused() {  # refused <description> -- helm args...: the render must stop
  local what=$1; shift 2
  if helm template t . "$@" >/dev/null 2>&1; then echo "FAIL $what (rendered)"; fail=1
  else echo "ok   $what"; fi
}
on=(--set support.packages.enabled=true)

# Off (the default, and an upgrade from a chart without the key): nothing new renders.
expect_not "off by default: no package env"      'IA_SUPPORT_PACKAGE_' --
expect_not "off by default: no TMPDIR"           'name: TMPDIR' --
expect_not "off by default: no PVC"              'api-support-packages' --
expect_not "off by default: no limits"           'ephemeral-storage' --
expect "support gone (older release) renders"    '^kind: Deployment' -- --set support=null
expect_not "support.packages gone: off"          'IA_SUPPORT_PACKAGE_' -- --set support.packages=null

# On, with the defaults.
expect "on: the package directory"   'value: "/var/lib/issassist/support/packages"' -- "${on[@]}"
expect "on: the default storage host" 'value: "s3.sto1.safedc.net"' -- "${on[@]}"
expect "on: TMPDIR on the volume"    'value: "/var/lib/issassist/support/tmp"' -- "${on[@]}"
expect "on: both directories made at start" 'mkdir -p /var/lib/issassist/support/packages /var/lib/issassist/support/tmp' -- "${on[@]}"
expect "on: the volume is mounted"   'mountPath: "/var/lib/issassist/support"' -- "${on[@]}"
expect "on: an RWX PVC is created"   'ReadWriteMany' -- "${on[@]}"
expect "on: 32Gi by default"         'storage: "32Gi"' -- "${on[@]}"
expect "on: fsGroup 1000"            'fsGroup: 1000' -- "${on[@]}"
expect "on: a memory limit"          'memory: 4Gi' -- "${on[@]}"
expect "on: an ephemeral-storage limit" 'ephemeral-storage: 2Gi' -- "${on[@]}"
expect_not "on: retention defaults are the API's" 'IA_SUPPORT_PACKAGE_(KEEP_DAYS|MAX_COUNT|MAX_GB)' -- "${on[@]}"

# On, configured.
expect "a StorageClass is used"      'storageClassName: "fast-rwx"' -- "${on[@]}" --set support.packages.storageClass=fast-rwx
expect "an own size is used"         'storage: "50Gi"' -- "${on[@]}" --set support.packages.size=50Gi
expect "an existing claim is mounted" 'claimName: "my-packages"' -- "${on[@]}" --set support.packages.existingClaim=my-packages
expect_not "an existing claim: no PVC created" 'name: api-support-packages' -- "${on[@]}" \
  --set support.packages.existingClaim=my-packages
expect "an existing claim still renders"     '^kind: Deployment' -- "${on[@]}" --set support.packages.existingClaim=my-packages
expect "retention is passed on"      'IA_SUPPORT_PACKAGE_MAX_GB' -- "${on[@]}" --set-string support.packages.maxGb=22
expect "hosts are trimmed and lower-cased" 'value: "s3.sto1.safedc.net,s3.sto2.safedc.net"' -- "${on[@]}" \
  --set-string 'support.packages.storageHosts=S3.STO1.safedc.net\, s3.sto2.safedc.net.'
expect "no hosts: the env is empty (Send refused)" 'IA_SUPPORT_PACKAGE_STORAGE_HOSTS' -- "${on[@]}" --set-string support.packages.storageHosts=
expect_not "a blank limit is no limit" 'memory: 4Gi' -- "${on[@]}" --set-string support.packages.resources.limits.memory=
llm=(--set aiAnalysis.providers.local.clientTls.secretName=x --set aiAnalysis.providers.local.clientTls.caConfigMap=y
     --set aiAnalysis.providers.local.clientTls.caKey=ca.crt --set aiAnalysis.providers.local.clientTls.fsGroup=2000)
expect "with clientTls too: the LLM's fsGroup is used" 'fsGroup: 2000' -- "${on[@]}" "${llm[@]}"
expect_not "with clientTls too: not 1000"    'fsGroup: 1000' -- "${on[@]}" "${llm[@]}"

# Refused: a storage host that is not a plain host name, and a malformed switch.
refused "a wildcard host stops the render"     -- "${on[@]}" --set-string 'support.packages.storageHosts=*.safedc.net'
refused "an IP address stops the render"       -- "${on[@]}" --set-string 'support.packages.storageHosts=10.0.0.5'
refused "a scheme stops the render"            -- "${on[@]}" --set-string 'support.packages.storageHosts=https://s3.sto1.safedc.net'
refused "a port stops the render"              -- "${on[@]}" --set-string 'support.packages.storageHosts=s3.sto1.safedc.net:443'
refused "a path stops the render"              -- "${on[@]}" --set-string 'support.packages.storageHosts=s3.sto1.safedc.net/bucket'
refused "a single label stops the render"      -- "${on[@]}" --set-string 'support.packages.storageHosts=localhost'
refused "enabled: \"yes\" stops the render"    -- --set-string support.packages.enabled=yes
refused "a bad retention number stops the render" -- "${on[@]}" --set-string support.packages.keepDays=two
# The volume must hold maxGb plus one package being written.
expect "size = maxGb + 10 renders"            'storage: "40Gi"' -- "${on[@]}" --set-string support.packages.maxGb=30 --set support.packages.size=40Gi
expect "maxGb 20 fits the default size"       'IA_SUPPORT_PACKAGE_MAX_GB' -- "${on[@]}" --set-string support.packages.maxGb=20
refused "size below maxGb + 10 stops the render" -- "${on[@]}" --set-string support.packages.maxGb=30 --set support.packages.size=39Gi
refused "another unit with maxGb stops the render" -- "${on[@]}" --set-string support.packages.maxGb=20 --set support.packages.size=40G
refused "Ti with maxGb stops the render"     -- "${on[@]}" --set-string support.packages.maxGb=20 --set support.packages.size=1Ti
expect "an existing claim skips the size check" 'claimName: "my-packages"' -- "${on[@]}" \
  --set support.packages.existingClaim=my-packages --set-string support.packages.maxGb=500
refused "maxGb unset counts as 20: 10Gi stops the render" -- "${on[@]}" --set support.packages.size=10Gi
refused "maxGb unset counts as 20: 29Gi stops the render" -- "${on[@]}" --set support.packages.size=29Gi
expect "maxGb unset: 30Gi (20 + 10) renders"  'storage: "30Gi"' -- "${on[@]}" --set support.packages.size=30Gi
refused "another unit without maxGb stops the render" -- "${on[@]}" --set support.packages.size=100G
expect "on: fsGroupChangePolicy OnRootMismatch" 'fsGroupChangePolicy: OnRootMismatch' -- "${on[@]}"
expect_not "off: no fsGroupChangePolicy"      'fsGroupChangePolicy' --
expect "with clientTls too: OnRootMismatch"   'fsGroupChangePolicy: OnRootMismatch' -- "${on[@]}" "${llm[@]}"
refused "existingClaim api-postgres stops the render" -- "${on[@]}" --set support.packages.existingClaim=api-postgres
# Drift guard: every PVC the chart renders, with every optional component on, must be
# refused as existingClaim -- a PVC added without updating the helper's list fails here.
pvcs=$(render -f ci/all-optional-values.yaml "${on[@]}" \
  --set-string "aiAnalysis.providers.local.ownInfrastructureUntil=$(date -u -d '+30 days' +%Y/%m/%d)" \
  | awk '/^kind: PersistentVolumeClaim/{f=1} f&&/^  name:/{print $2; f=0}' | sort -u)
# 8 since webgui-static-files stopped rendering; the helper still refuses that name,
# which earlier charts created.
[ "$(wc -w <<<"$pvcs")" -ge 8 ] && echo "ok   the chart renders $(wc -w <<<"$pvcs") PVCs" || { echo "FAIL PVC list ($pvcs)"; fail=1; }
for c in $pvcs; do
  refused "existingClaim $c (rendered by the chart) stops the render" -- "${on[@]}" --set "support.packages.existingClaim=$c"
done
refused "a bad claim name stops the render"    -- "${on[@]}" --set-string support.packages.existingClaim=My_Claim

# accessMode (#658 follow-up): ReadWriteOnce for block-only storage (Cinder), single
# replica only, and then the API Deployment is Recreate so an upgrade cannot deadlock
# on the volume. The API Deployment alone, so another component's strategy cannot match.
api_dep() { render "$@" | awk '/^# Source: /{f=($0 ~ /\/issassist\/api\/deployment\.yaml$/)} f'; }
pkg_pvc() { render "$@" | awk '/^# Source: /{f=($0 ~ /\/issassist\/api\/support-packages-pvc\.yaml$/)} f'; }
pvc_expect() {  # pvc_expect <description> <pattern> -- helm args...: the package PVC only
  local what=$1 pattern=$2; shift 3
  if pkg_pvc "$@" | grep -qE -- "$pattern"; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
pvc_expect_not() {
  local what=$1 pattern=$2; shift 3
  if pkg_pvc "$@" | grep -qE -- "$pattern"; then echo "FAIL $what"; fail=1; else echo "ok   $what"; fi
}
dep_expect() {  # dep_expect <description> <pattern> -- helm args...
  local what=$1 pattern=$2; shift 3
  if api_dep "$@" | grep -qE -- "$pattern"; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
dep_expect_not() {
  local what=$1 pattern=$2; shift 3
  if api_dep "$@" | grep -qE -- "$pattern"; then echo "FAIL $what"; fail=1; else echo "ok   $what"; fi
}
same() {  # same <description> <args A> -- <args B>: the two renders are byte-identical
  local what=$1; shift; local a=() b=(); while [ "$1" != -- ]; do a+=("$1"); shift; done; shift; b=("$@")
  if cmp -s <(render "${a[@]}") <(render "${b[@]}"); then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
rwo=(--set support.packages.accessMode=ReadWriteOnce)
# Default: RWX and the Deployment's strategy as before (none, Kubernetes' RollingUpdate).
pvc_expect "accessMode default: RWX"           '^    - ReadWriteMany$' -- "${on[@]}"
pvc_expect_not "accessMode default: no RWO"    'ReadWriteOnce' -- "${on[@]}"
dep_expect_not "accessMode default: no strategy on the API" '^  strategy:' -- "${on[@]}"
dep_expect_not "off: no strategy on the API"   '^  strategy:' --
same "accessMode missing (--reuse-values) = the default" "${on[@]}" -- "${on[@]}" --set support.packages.accessMode=null
same "explicit ReadWriteMany = the default"    "${on[@]}" -- "${on[@]}" --set support.packages.accessMode=ReadWriteMany
same "off: accessMode RWO changes nothing"     -- "${rwo[@]}"
same "off: accessMode RWO + 3 replicas changes nothing" --set api.replicas=3 -- "${rwo[@]}" --set api.replicas=3
# RWO with one replica (api.replicas unset = Kubernetes' 1, or 1).
pvc_expect "RWO: the PVC is ReadWriteOnce"     '^    - ReadWriteOnce$' -- "${on[@]}" "${rwo[@]}"
pvc_expect_not "RWO: no ReadWriteMany PVC"     'ReadWriteMany' -- "${on[@]}" "${rwo[@]}"
dep_expect "RWO, replicas unset: Recreate"     '^    type: Recreate$' -- "${on[@]}" "${rwo[@]}"
dep_expect "RWO, replicas 1: Recreate"         '^    type: Recreate$' -- "${on[@]}" "${rwo[@]}" --set api.replicas=1
dep_expect_not "RWO: no RollingUpdate"         '^ +(type: RollingUpdate|rollingUpdate:|maxSurge:)' -- "${on[@]}" "${rwo[@]}"
# Refused.
refused "RWO with 2 replicas stops the render" -- "${on[@]}" "${rwo[@]}" --set api.replicas=2
refused "RWO with 3 replicas stops the render" -- "${on[@]}" "${rwo[@]}" --set api.replicas=3
refused "RWO with 0 replicas stops the render" -- "${on[@]}" "${rwo[@]}" --set api.replicas=0
refused "RWO with autoscaling stops the render" -- "${on[@]}" "${rwo[@]}" --set api.autoscaling.enabled=true
refused "a bad accessMode stops the render"    -- "${on[@]}" --set support.packages.accessMode=ReadWriteOncePod
refused "accessMode RWX in lower case stops the render" -- "${on[@]}" --set support.packages.accessMode=readwritemany
refused "accessMode ReadOnlyMany stops the render" -- "${on[@]}" --set support.packages.accessMode=ReadOnlyMany
if render "${on[@]}" "${rwo[@]}" --set api.replicas=2 | grep -q 'different nodes'; then
  echo "ok   RWO + 2 replicas: the message says why"; else echo "FAIL RWO + 2 replicas: the message"; fail=1; fi
# existingClaim: the operator's claim decides; accessMode is not read.
same "existingClaim: accessMode RWO is ignored" "${on[@]}" --set support.packages.existingClaim=my-packages -- \
  "${on[@]}" "${rwo[@]}" --set support.packages.existingClaim=my-packages
expect "existingClaim + RWO + 3 replicas renders" '^kind: Deployment' -- "${on[@]}" "${rwo[@]}" \
  --set support.packages.existingClaim=my-packages --set api.replicas=3

# --reuse-values (#658 follow-up, found on staging): Helm 3 then renders the NEW chart's
# templates with the OLD chart's values.yaml, so every support.packages key the old
# chart did not have is missing, not defaulted. Simulated with a copy of this chart
# whose values.yaml has no support.packages block, plus only what the operator --set.
# The helper must default each key itself: a missing size refused the upgrade, and a
# missing storageHosts rendered IA_SUPPORT_PACKAGE_STORAGE_HOSTS empty.
reuse=$(mktemp -d); trap 'rm -rf "$reuse"' EXIT
cp -r Chart.yaml Chart.lock templates charts "$reuse"/ 2>/dev/null
[ -f .helmignore ] && cp .helmignore "$reuse"/
awk '/^  packages:$/{s=1;next} s && (/^[^ #]/ || /^  [^ ]/ || /^  #/){s=0} !s' values.yaml > "$reuse/values.yaml"
if grep -q 'storageHosts\|^  packages:' "$reuse/values.yaml" || ! grep -q '^  send: true' "$reuse/values.yaml"; then
  echo "FAIL the --reuse-values copy still has support.packages (or lost support.send)"; fail=1
else echo "ok   the --reuse-values copy has no support.packages"; fi
printf 'support:\n  packages:\n    enabled: true\n' > "$reuse/on.yaml"
printf 'support:\n  packages:\n    enabled: true\n    accessMode: ReadWriteOnce\n' > "$reuse/rwo.yaml"
printf 'support:\n  packages:\n    enabled: true\n    storageHosts: ""\n' > "$reuse/nohosts.yaml"
rrender() { helm template t "$reuse" "$@" 2>&1; }
rexpect() {  # rexpect <description> <pattern> -- helm args... (on the --reuse-values copy)
  local what=$1 pattern=$2; shift 3
  if rrender "$@" | grep -qE -- "$pattern"; then echo "ok   $what"; else echo "FAIL $what"; fail=1; fi
}
rexpect "reuse-values, on: renders"                 '^kind: Deployment' -- -f "$reuse/on.yaml"
rexpect "reuse-values, on: the default storage host" 'value: "s3.sto1.safedc.net"' -- -f "$reuse/on.yaml"
rexpect "reuse-values, on: 32Gi"                    'storage: "32Gi"' -- -f "$reuse/on.yaml"
rexpect "reuse-values, on: the memory limit"        'memory: 4Gi' -- -f "$reuse/on.yaml"
rexpect "reuse-values, on: the ephemeral-storage request" 'ephemeral-storage: 512Mi' -- -f "$reuse/on.yaml"
rexpect "reuse-values, RWO: renders"                '^kind: Deployment' -- -f "$reuse/rwo.yaml"
rexpect "reuse-values, RWO: the default storage host" 'value: "s3.sto1.safedc.net"' -- -f "$reuse/rwo.yaml"
rexpect "reuse-values, RWO: Recreate"               '^    type: Recreate$' -- -f "$reuse/rwo.yaml"
rexpect "reuse-values, RWO: an RWO PVC of 32Gi"     'storage: "32Gi"' -- -f "$reuse/rwo.yaml"
rexpect "reuse-values: an explicit empty storageHosts stays empty" 'value: ""$' -- -f "$reuse/nohosts.yaml"
if rrender -f "$reuse/nohosts.yaml" | grep -q 's3.sto1.safedc.net'; then
  echo "FAIL reuse-values: an explicit empty storageHosts got the default"; fail=1
else echo "ok   reuse-values: an explicit empty storageHosts is not defaulted"; fi
# One source of truth: the helper's defaults are values.yaml's. Packages on with every
# key missing must render byte for byte what packages on with values.yaml renders,
# with RWX and with RWO. A default changed in one place only fails here.
for m in on rwo; do
  if cmp -s <(render -f "$reuse/$m.yaml") <(rrender -f "$reuse/$m.yaml"); then
    echo "ok   helper defaults = values.yaml defaults ($m)"
  else echo "FAIL helper defaults differ from values.yaml ($m):"
    diff <(render -f "$reuse/$m.yaml") <(rrender -f "$reuse/$m.yaml") | head -10; fail=1; fi
done

exit $fail
