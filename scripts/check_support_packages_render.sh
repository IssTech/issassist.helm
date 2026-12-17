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
[ "$(wc -w <<<"$pvcs")" -ge 9 ] && echo "ok   the chart renders $(wc -w <<<"$pvcs") PVCs" || { echo "FAIL PVC list ($pvcs)"; fail=1; }
for c in $pvcs; do
  refused "existingClaim $c (rendered by the chart) stops the render" -- "${on[@]}" --set "support.packages.existingClaim=$c"
done
refused "a bad claim name stops the render"    -- "${on[@]}" --set-string support.packages.existingClaim=My_Claim

exit $fail
