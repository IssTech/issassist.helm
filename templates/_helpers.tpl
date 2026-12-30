{{/*
Name of the image pull secret to reference.

Two ways to supply registry credentials:

  imageCredentials.existingSecret   a docker-registry Secret you created yourself.
                                    Preferred — the credential never becomes a Helm
                                    value, so it stays out of the release secret and
                                    out of `helm get values`.

  imageCredentials.username/password  templated into a Secret by this chart.
                                    Works, but Helm stores user-supplied values in
                                    plaintext in the release secret, where every
                                    revision keeps a copy. A live token was found
                                    sitting there in 2026-09; that is why the option
                                    above exists.
*/}}
{{- define "issassist.imagePullSecretName" -}}
{{- default "isstech-repository-auth" .Values.imageCredentials.existingSecret -}}
{{- end }}

{{/*
The pull Secret IssTech manages for this installation (isstech-issues#643 step 2), or ""
when imageCredentials.managedByIssTech is false.

The chart creates it empty; the API fills it with the per-installation key the IssTech
Dashboard delivers in its daily exchange (templates/managed-pull.yaml). On by default:
only a literal `false` switches it off, so an upgrade with --reuse-values from a release
without the key gets it too. The installation's own pull Secret (above) always comes
first; this one is second (K3).
*/}}
{{- define "issassist.managedPullSecret" -}}
{{- $creds := .Values.imageCredentials | default dict -}}
{{- if not (and (hasKey $creds "managedByIssTech") (eq (toString $creds.managedByIssTech) "false")) -}}
{{- if eq (include "issassist.imagePullSecretName" .) "isstech-managed-pull" -}}
{{- fail "imageCredentials.existingSecret must not be isstech-managed-pull: that name is the Secret IssTech manages" -}}
{{- end -}}
{{- $_ := include "issassist.managedRegistry" . -}}
isstech-managed-pull
{{- end -}}
{{- end }}

{{/*
The one registry host a managed key may be for (imageCredentials.managedRegistry),
hostname[:port] in lowercase, with no scheme or path. The API refuses a delivered key
for any other host. Fails the render when the managed key is on and this is not a host.
A release whose values predate the key (`--reuse-values`) gets the default; a value set
to "" is refused.
*/}}
{{- define "issassist.managedRegistry" -}}
{{- $creds := .Values.imageCredentials | default dict -}}
{{- $registry := "registry.isstech.io" -}}
{{- if and (hasKey $creds "managedRegistry") (not (kindIs "invalid" $creds.managedRegistry)) -}}
{{- $registry = toString $creds.managedRegistry -}}
{{- end -}}
{{- if not (regexMatch "^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*(:[0-9]{1,5})?$" $registry) -}}
{{- fail "imageCredentials.managedRegistry must be a registry hostname[:port] in lowercase, e.g. registry.isstech.io (no scheme, no path)" -}}
{{- end -}}
{{- /* GitHub's registry is where the installation's own credential works: a managed key
       for it would be listed before that credential (#643 step 3, security review L2). */ -}}
{{- if eq $registry "ghcr.io" -}}
{{- fail "imageCredentials.managedRegistry must be IssTech's registry (registry.isstech.io), not ghcr.io: on ghcr.io your own pull Secret is the login" -}}
{{- end -}}
{{- $registry -}}
{{- end }}

{{/*
A managed-key time limit in seconds (imageCredentials.managedTimeouts.<key>), as a
string, or the default when unset. Fails the render for anything but a positive number
up to the maximum; the API applies the same limits.
Call with (list . "<key>" <default> <max>).
*/}}
{{- define "issassist.managedTimeout" -}}
{{- $root := index . 0 -}}{{- $key := index . 1 -}}{{- $default := index . 2 -}}{{- $max := index . 3 -}}
{{- $timeouts := (($root.Values.imageCredentials | default dict).managedTimeouts) | default dict -}}
{{- $value := $default -}}
{{- if and (hasKey $timeouts $key) (not (kindIs "invalid" (index $timeouts $key))) -}}
{{- $value = toString (index $timeouts $key) -}}
{{- end -}}
{{- if or (not (regexMatch "^[0-9]+(\\.[0-9]+)?$" $value)) (le (float64 $value) 0.0) (gt (float64 $value) (float64 $max)) -}}
{{- fail (printf "imageCredentials.managedTimeouts.%s must be a number of seconds above 0 and at most %v" $key $max) -}}
{{- end -}}
{{- $value -}}
{{- end }}

{{/*
Whether the managed pull Secret is also rendered in sp-restore-tests: where the chart
renders the restore-test RBAC (templates/issassist/tsm-agent/restore-tests.yaml).
"true" or "".
*/}}
{{- define "issassist.managedPullInRestoreTests" -}}
{{- if and (include "issassist.managedPullSecret" .) .Values.clusterScoped.create .Values.tsmAgent.enabled -}}
true
{{- end -}}
{{- end }}

{{/*
The imagePullSecrets entries of a pod the chart runs in the release namespace: the
installation's own Secret first, then the managed one when it is on (K3). Use with
nindent at the list's position.
*/}}
{{- define "issassist.imagePullSecrets" -}}
{{- if include "issassist.pullsFromManagedRegistry" . -}}
- name: {{ include "issassist.managedPullSecret" . }}
- name: {{ include "issassist.imagePullSecretName" . }}
{{- else -}}
- name: {{ include "issassist.imagePullSecretName" . }}
{{- with include "issassist.managedPullSecret" . }}
- name: {{ . }}
{{- end }}
{{- end -}}
{{- end }}

{{/*
The registry IssTech's own images are pulled from (imageCredentials.imageRegistry,
isstech-issues#643 step 3): hostname[:port] in lowercase, no scheme or path. Default
ghcr.io, also for a release whose values predate the key (`--reuse-values`); a value
set to "" is refused. Only image references that start with `ghcr.io/isstech/` are
moved to it (issassist.productImage); every other reference is left exactly as given.
*/}}
{{- define "issassist.imageRegistry" -}}
{{- $creds := .Values.imageCredentials | default dict -}}
{{- $registry := "ghcr.io" -}}
{{- if and (hasKey $creds "imageRegistry") (not (kindIs "invalid" $creds.imageRegistry)) -}}
{{- $registry = toString $creds.imageRegistry -}}
{{- end -}}
{{- if not (regexMatch "^[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?)*(:[0-9]{1,5})?$" $registry) -}}
{{- fail "imageCredentials.imageRegistry must be a registry hostname[:port] in lowercase, e.g. ghcr.io or registry.isstech.io (no scheme, no path)" -}}
{{- end -}}
{{- $registry -}}
{{- end }}

{{/*
"true" when IssTech's images are pulled from the registry the managed key is for
(imageCredentials.imageRegistry equals imageCredentials.managedRegistry), else "".
The pull Secret follows the host: there the managed key is the credential, so it is
listed first. Fails the render when that host is chosen with the managed key off:
nothing else could log in to it.
*/}}
{{- define "issassist.pullsFromManagedRegistry" -}}
{{- if eq (include "issassist.imageRegistry" .) (include "issassist.managedRegistry" .) -}}
{{- if not (include "issassist.managedPullSecret" .) -}}
{{- fail "imageCredentials.imageRegistry is the managed registry (imageCredentials.managedRegistry), whose only login is the key IssTech manages: set imageCredentials.managedByIssTech: true, or imageCredentials.imageRegistry: ghcr.io to pull with your own credential" -}}
{{- end -}}
true
{{- end -}}
{{- end }}

{{/*
A product image the chart runs, refused unless pinned by digest, then moved to
imageCredentials.imageRegistry when it is one of IssTech's own on ghcr.io
(isstech-issues#643 step 3). Call with (list . "<values key>" <image>).
  * Pinned by digest: `<name>[:<tag>]@sha256:<64 hex>`. A tag may stay in front of the
    digest so the build version (x.y.z-<build>) can be read; the runtime pulls by the
    digest. A tag alone is refused: it can be moved to other contents, and a registry
    in between (the proxy, a mirror) could serve something else under it.
  * Moved only when it starts with exactly `ghcr.io/isstech/`: that prefix becomes
    `<imageRegistry>/isstech/`. A customer mirror, another organisation on ghcr.io or
    any other reference is returned unchanged. The digest is kept, so the image pulled
    is the same bytes whichever registry serves it.
The value is not quoted in the error: say which key, never echo what was given.
*/}}
{{- define "issassist.productImage" -}}
{{- $root := index . 0 -}}{{- $key := index . 1 -}}
{{- $image := toString (index . 2 | default "") -}}
{{- if not (regexMatch "^[a-z0-9][a-z0-9._/:-]*@sha256:[0-9a-f]{64}$" $image) -}}
{{- fail (printf "%s must be pinned by digest: <image>[:<tag>]@sha256:<64 hex>, e.g. ghcr.io/isstech/issassist-api:1.6.0-12@sha256:<digest> (isstech-issues#643). A tag alone can be moved to other contents and is refused. Find the digest with: docker buildx imagetools inspect <image>:<tag>" $key) -}}
{{- end -}}
{{- if hasPrefix "ghcr.io/isstech/" $image -}}
{{- printf "%s/isstech/%s" (include "issassist.imageRegistry" $root) (trimPrefix "ghcr.io/isstech/" $image) -}}
{{- else -}}
{{- $image -}}
{{- end -}}
{{- end }}

{{/*
The IssTech Dashboard address this installation reports to (IA-0084, #621), or "" for
none. Every template that renders part of the connection gates on this, never on
`api.issTechConnect.url` directly, so the rules cannot drift apart:
  * `api.issTechConnect.url` defaults to https://dashboard.int.isstech.io in values.yaml;
    "" (or blank) switches the connection off;
  * a Dark Site never gets an address, also when one is set explicitly. Fails closed
    like IA_DARK_SITE (ai-analysis-configmap.yaml): only a literal `global.darkSite:
    false` is not dark, so a missing or unreadable value renders no address.
Read through `default dict`: `--reuse-values` from a release without these keys.
*/}}
{{- define "issassist.issTechConnectUrl" -}}
{{- $global := .Values.global | default dict -}}
{{- $connect := (.Values.api | default dict).issTechConnect | default dict -}}
{{- $url := $connect.url | default "" | toString | trim -}}
{{- if and $url (hasKey $global "darkSite") (eq (toString $global.darkSite) "false") -}}
{{- $url -}}
{{- end -}}
{{- end }}

{{/*
The registry Secret IBM Bob's run pods pull their images with, in the run namespace
(#463 slice 4, 2026/11/04): "" for none.
  * bob.imagePullSecret set: that name ("none": images the nodes can pull without one);
  * else imageCredentials.existingSecret: the same name, which the operator also
    creates in the run namespace;
  * else isstech-repository-auth, which the chart renders there from
    imageCredentials, as it does in the release namespace.
*/}}
{{- define "issassist.bobPullSecret" -}}
{{- $bob := ((.Values.aiAnalysis | default dict).providers | default dict).bob | default dict -}}
{{- $name := toString ($bob.imagePullSecret | default "") -}}
{{- if ne $name "none" -}}
{{- if not $name -}}{{- $name = include "issassist.imagePullSecretName" . -}}{{- end -}}
{{- $problem := "" -}}
{{- if or (gt (len $name) 253) (not (regexMatch "^[a-z0-9]([-a-z0-9]*[a-z0-9])?([.][a-z0-9]([-a-z0-9]*[a-z0-9])?)*$" $name)) -}}
{{- $problem = "aiAnalysis.providers.bob.imagePullSecret must be a Secret name or \"none\"" -}}
{{- /* The API's account may create and delete bob-run-* Secrets, and holds Helm's key. */ -}}
{{- else if or (hasPrefix "bob-run-" $name) (eq $name (include "issassist.aiKeySecretName" (dict "id" "bob" "p" $bob))) -}}
{{- $problem = "aiAnalysis.providers.bob.imagePullSecret must not start with bob-run- or be Bob's key Secret" -}}
{{- end -}}
{{- /* Refused only where Bob runs: an upgrade with Bob off never stops on it. */ -}}
{{- if $problem -}}
{{- if eq (toString $bob.allowed) "true" -}}{{- fail $problem -}}{{- end -}}
{{- else -}}
{{- $name -}}
{{- end -}}
{{- end -}}
{{- end }}

{{/*
The registry Secret the IBM SP restore-test pods pull their image with, in
sp-restore-tests (isstech-issues#643): "" for none. Same rules as Bob's run pods:
  * tsmAgent.restoreTests.imagePullSecret set: that name ("none": no Secret);
  * else, when the image (after issassist.productImage) is on the managed registry
    and the chart renders the managed Secret in sp-restore-tests: isstech-managed-pull
    (#643 step 3, the pull Secret follows the host);
  * else imageCredentials.existingSecret: the same name, which the operator also
    creates in sp-restore-tests;
  * else isstech-repository-auth, which the chart renders there from
    imageCredentials (templates/issassist/tsm-agent/restore-tests.yaml).
The agent may create and delete Secrets in sp-restore-tests (restore-test-proxy-<id>),
so a name of that shape is refused: it could be deleted by the agent's cleanup.
Read through `default dict`: `--reuse-values` from a release without these keys.
*/}}
{{- define "issassist.restoreTestPullSecret" -}}
{{- $rt := ((.Values.tsmAgent | default dict).restoreTests | default dict) -}}
{{- $name := toString ($rt.imagePullSecret | default "") -}}
{{- if ne $name "none" -}}
{{- if not $name -}}
{{- $host := first (splitList "/" (include "issassist.restoreTestImage" .)) -}}
{{- if and (eq $host (include "issassist.managedRegistry" .)) (include "issassist.managedPullInRestoreTests" .) -}}
{{- $name = include "issassist.managedPullSecret" . -}}
{{- else -}}
{{- $name = include "issassist.imagePullSecretName" . -}}
{{- end -}}
{{- end -}}
{{- if or (gt (len $name) 253) (not (regexMatch "^[a-z0-9]([-a-z0-9]*[a-z0-9])?([.][a-z0-9]([-a-z0-9]*[a-z0-9])?)*$" $name)) -}}
{{- fail "tsmAgent.restoreTests.imagePullSecret must be a Secret name or \"none\"" -}}
{{- end -}}
{{- if hasPrefix "restore-test-proxy-" $name -}}
{{- fail "tsmAgent.restoreTests.imagePullSecret must not start with restore-test-proxy-" -}}
{{- end -}}
{{- $name -}}
{{- end -}}
{{- end }}

{{/*
The restore-test client image (isstech-issues#643), refused unless pinned by digest and
moved to imageCredentials.imageRegistry like the other product images
(issassist.productImage). The agent is given this reference as it is.
*/}}
{{- define "issassist.restoreTestImage" -}}
{{- $rt := ((.Values.tsmAgent | default dict).restoreTests | default dict) -}}
{{- $image := toString ($rt.image | default "ghcr.io/isstech/tsm-client-docker@sha256:f01d21e4bc97c67cd6d7e2b5416589b5f63032c89c27737245f8b712c683038d") -}}
{{- include "issassist.productImage" (list . "tsmAgent.restoreTests.image" $image) -}}
{{- end }}

{{/*
The capabilities the restore-test pod gets back after dropping ALL (isstech-issues#685),
joined with ":" for IA_K8S_RESTORE_TEST_CAPABILITIES; "" for none. Only the runtime's
default capabilities (the Pod Security "baseline" list) are accepted, as in the agent:
the key can tighten the pod, never widen it. Callers render the env var only when
`hasKey`: a release from before the key (`--reuse-values`) leaves the agent's default.
*/}}
{{- define "issassist.restoreTestCapabilities" -}}
{{- $rt := ((.Values.tsmAgent | default dict).restoreTests | default dict) -}}
{{- $caps := $rt.capabilities -}}
{{- if not (kindIs "slice" $caps) -}}
{{- fail "tsmAgent.restoreTests.capabilities must be a list, such as [CHOWN, DAC_OVERRIDE]" -}}
{{- end -}}
{{- $allowed := list "AUDIT_WRITE" "CHOWN" "DAC_OVERRIDE" "FOWNER" "FSETID" "KILL" "MKNOD" "NET_BIND_SERVICE" "SETFCAP" "SETGID" "SETPCAP" "SETUID" "SYS_CHROOT" -}}
{{- range $caps -}}
{{- if not (has (toString .) $allowed) -}}
{{- fail (printf "tsmAgent.restoreTests.capabilities may only name: %s" (join " " $allowed)) -}}
{{- end -}}
{{- end -}}
{{- join ":" (uniq $caps) -}}
{{- end }}

{{- define "imagePullSecret" }}
{{- with .Values.imageCredentials }}
{{- printf "{\"auths\":{\"%s\":{\"username\":\"%s\",\"password\":\"%s\",\"auth\":\"%s\"}}}" .registry .username .password (printf "%s:%s" .username .password | b64enc) | b64enc }}
{{- end }}
{{- end }}

{{- define "webGUIOrigin" }}
{{- if eq (.Values.global.publicPort | toString) "443" }}
{{- print .Values.global.publicScheme "://" .Values.global.publicDomainName }}
{{- else }}
{{- print .Values.global.publicScheme "://" .Values.global.publicDomainName ":" .Values.global.publicPort  }}
{{- end }}
{{- end }}

{{- define "apiUrl" }}
{{- if eq (.Values.global.publicApiPort | toString) "443" }}
{{- print .Values.global.publicScheme "://" .Values.global.publicDomainName .Values.global.basePath "/api/v1/" }}
{{- else }}
{{- print .Values.global.publicScheme "://" .Values.global.publicDomainName ":" .Values.global.publicApiPort .Values.global.basePath "/api/v1/" }}
{{- end }}
{{- end }}

{{/* Follows the rules defined by
     https://github.com/pgadmin-org/pgadmin4/blob/3286b4e32faa6770e1699bd30d0a8dd4f47bd72e/web/pgadmin/utils/paths.py#L23 */}}
{{- define "pgAdminUserStorageDir" }}
{{- if regexMatch .Values.global.adminAccount.email "^[0-9]*$" }}
    {{- print "pga_user_" .Values.global.adminAccount.email }}
{{- else }}
    {{- print .Values.global.adminAccount.email
        | replace "@" "_" | replace "/" "slash" | replace "\\" "slash" }}
{{- end }}
{{- end }}

{{/*
The Secret that holds an AI provider's key set through Helm (#463 slice 1b), or ""
when Helm sets none. `apiKey` wins over `existingSecret`: the chart then renders
`issassist-ai-<id>-key` (templates/issassist/api/ai-provider-keys.yaml). Called with
(dict "id" <provider id> "p" <its values map>).
*/}}
{{- define "issassist.aiKeySecretName" -}}
{{- $p := .p | default dict -}}
{{- /* Wherever ai-provider-keys.yaml renders one: Bob's too. Whether a key is mounted
       into the API pod is decided in the Deployment, and Bob's never is. */ -}}
{{- if and (kindIs "map" $p) $p.apiKey (has .id (list "local" "claude" "gemini" "bob" "copilot")) -}}
issassist-ai-{{ .id }}-key
{{- else if and (kindIs "map" $p) (trim (toString ($p.existingSecret | default ""))) -}}
{{ trim (toString $p.existingSecret) }}
{{- end -}}
{{- end }}

{{/*
The local AI provider's client certificate (mutual TLS, 2026/11/26), as JSON:
{"secretName": ..., "caConfigMap": ..., "caKey": ...}, each trimmed. All empty is off.
Fails the render when some are set and some are not: the API would refuse a
half-configured provider anyway, and a chart that renders it hides the mistake until
the first call. Read through `default dict` for --reuse-values from older releases.
*/}}
{{- define "issassist.llmClientTls" -}}
{{- $providers := (.Values.aiAnalysis | default dict).providers | default dict -}}
{{- $local := $providers.local | default dict -}}
{{- $tls := dict -}}
{{- if kindIs "map" $local -}}{{- $tls = $local.clientTls | default dict -}}{{- end -}}
{{- if not (kindIs "map" $tls) -}}{{- $tls = dict -}}{{- end -}}
{{- $out := dict
      "secretName" (trim (toString ($tls.secretName | default "")))
      "caConfigMap" (trim (toString ($tls.caConfigMap | default "")))
      "caKey" (trim (toString ($tls.caKey | default ""))) -}}
{{- $set := 0 -}}
{{- range $v := values $out }}{{ if $v }}{{ $set = add1 $set }}{{ end }}{{ end -}}
{{- if and (gt $set 0) (lt $set 3) -}}
{{- fail "aiAnalysis.providers.local.clientTls: set secretName, caConfigMap and caKey together, or none of them" -}}
{{- end -}}
{{- /* The API pod's fsGroup while the files are mounted (2026/11/27): the key is mounted
       0440, root and this group, so no other uid in the container can read it. A whole
       number above 0: 0 is root's group and would defeat the point. Default 1000, the
       image's own `issassist` group. Not part of the all-or-none count above. */ -}}
{{- if $out.secretName -}}
{{- $fsGroup := 1000 -}}
{{- if and (hasKey $tls "fsGroup") (not (kindIs "invalid" $tls.fsGroup)) -}}{{- $fsGroup = $tls.fsGroup -}}{{- end -}}
{{- $fsGroup = trim (toString $fsGroup) -}}
{{- if not (regexMatch "^[1-9][0-9]{0,8}$" $fsGroup) -}}
{{- fail "aiAnalysis.providers.local.clientTls.fsGroup: a whole number from 1 to 999999999 (not 0, root's group)" -}}
{{- end -}}
{{- $_ := set $out "fsGroup" $fsGroup -}}
{{- end -}}
{{- $out | toJson -}}
{{- end }}

{{/*
IBM Bob's gateways (decided 2026/11/04), as JSON: {"regions": {name: address},
"region": the default, "fixed": a customer's own address or ""}. The web GUI
chooses among `regions`; the admission policy admits these addresses and no other.

`regions` falls back to IBM's three: --reuse-values rebases on a release from
before the key existed. A `gatewayUrl` that is one of them (the old default) is
that region; any other is fixed, and then nothing can be chosen. Called with the
bob values map.
*/}}
{{- define "issassist.bobGateways" -}}
{{- $bob := . | default dict -}}
{{- /* A host, an optional port and an optional path: no credentials, query, fragment
       or whitespace (security review, 2026/11/04). */ -}}
{{- $plain := "^https://[a-z0-9]([a-z0-9.-]*[a-z0-9])?(:[0-9]{1,5})?(/[A-Za-z0-9._~/-]*)?$" -}}
{{- $regions := $bob.regions | default (dict "us-east" "https://api.us-east.bob.ibm.com" "eu-de" "https://api.eu-de.bob.ibm.com" "jp-tok" "https://api.jp-tok.bob.ibm.com") -}}
{{- if not (kindIs "map" $regions) }}{{ fail "aiAnalysis.providers.bob.regions must be a map of region to https:// address" }}{{ end -}}
{{- range $name, $url := $regions -}}
{{- if not (regexMatch "^[a-z0-9][a-z0-9-]{0,31}$" $name) }}{{ fail "aiAnalysis.providers.bob.regions: a region name is lowercase letters, digits and -" }}{{ end -}}
{{- if or (not (kindIs "string" $url)) (not (regexMatch $plain $url)) }}{{ fail "aiAnalysis.providers.bob.regions: every address must be a plain https:// URL" }}{{ end -}}
{{- end -}}
{{- $fixed := $bob.gatewayUrl | default "" -}}
{{- if and $fixed (not (regexMatch $plain $fixed)) }}{{ fail "aiAnalysis.providers.bob.gatewayUrl must be a plain https:// URL" }}{{ end -}}
{{- $region := $bob.region | default "eu-de" -}}
{{- range $name, $url := $regions }}{{ if eq $url $fixed }}{{ $region = $name }}{{ $fixed = "" }}{{ end }}{{ end -}}
{{- if $fixed -}}
{{- $regions = dict -}}
{{- else if not (hasKey $regions $region) -}}
{{- /* Fails only where Bob is allowed: elsewhere an old free-text region must not
       stop an upgrade. Unlisted, nothing is chosen and Bob says it is not set up. */ -}}
{{- if eq (toString $bob.allowed) "true" }}{{ fail "aiAnalysis.providers.bob.region must be one of aiAnalysis.providers.bob.regions" }}{{ end -}}
{{- $region = "" -}}
{{- end -}}
{{- dict "regions" $regions "region" $region "fixed" $fixed | toJson -}}
{{- end }}

{{/*
Whether IBM Bob's run namespace and admission policies are rendered: "true" or "".
`aiAnalysis.providers.bob.clusterResources` true or false decides; unset, it follows
`clusterScoped.create`. Its own switch (decided 2026/11/04) so that Bob can be set up
where the restore tests' ClusterRole is not wanted. Called with the root context.
*/}}
{{- define "issassist.bobClusterResources" -}}
{{- $bob := ((.Values.aiAnalysis | default dict).providers | default dict).bob | default dict -}}
{{- $scoped := .Values.clusterScoped | default dict -}}
{{- $own := $bob.clusterResources -}}
{{- if and (hasKey $bob "clusterResources") (not (kindIs "invalid" $own)) (ne (toString $own) "") -}}
{{- if eq (toString $own) "true" }}true{{ else if ne (toString $own) "false" }}{{ fail "aiAnalysis.providers.bob.clusterResources must be true, false or empty" }}{{ end -}}
{{- else if eq (toString $scoped.create) "true" -}}
true
{{- end -}}
{{- end }}

{{/*
The Kasten restore-test key the API registers itself (kastenConnector.restoreTests.
autoRegister, mockup 2026-11-30-restore-test-key-setup, R1), as JSON. Empty map when off:
only an explicit true, and only with restoreTests.enabled (the ServiceAccount and its
token Secret exist only then). On: {"secretName": the token Secret templates/kasten/
restore-tests.yaml makes, "identity": who that token is, "cluster": autoRegisterCluster}.
The ServiceAccount name is defaulted exactly as in restore-tests.yaml, so the two cannot
name different Secrets. Read through `default dict` for --reuse-values from older releases.
*/}}
{{- define "issassist.restoreTestAutoRegister" -}}
{{- $rt := ((.Values.kastenConnector | default dict).restoreTests | default dict) -}}
{{- $out := dict -}}
{{- if and (kindIs "map" $rt) (eq (toString $rt.enabled) "true") (eq (toString $rt.autoRegister) "true") -}}
{{- $sa := $rt.serviceAccountName | default "issassist-restore-test" | toString -}}
{{- $cluster := trim (toString ($rt.autoRegisterCluster | default "")) -}}
{{- if gt (len $cluster) 255 -}}
{{- fail "kastenConnector.restoreTests.autoRegisterCluster: the cluster's name in IssAssist, at most 255 characters" -}}
{{- end -}}
{{- $out = dict "secretName" (printf "%s-token" $sa)
      "identity" (printf "system:serviceaccount:%s:%s" .Release.Namespace $sa)
      "cluster" $cluster -}}
{{- end -}}
{{- $out | toJson -}}
{{- end }}

{{/*
The API container's securityContext as YAML (api.securityContext, isstech-issues#682).
Starts from the hardened set below (the same as values.yaml) and overlays only the keys
the operator sets, so `readOnlyRootFilesystem: false` loosens that one key and keeps the
rest. This matters for an upgrade with --reuse-values: the old release's values have no
api.securityContext, values.yaml's defaults are not merged in, and one --set would
otherwise be the whole map (helm#65 review L1). A key set to "" is removed, e.g.
`runAsUser: ""` where the platform assigns the user ID: Helm drops a `null` before the
template sees it, so null cannot remove a key.
runAsUser/runAsGroup are numeric because the image's USER is the name `issassist`:
the kubelet cannot verify runAsNonRoot against a name and refuses to start the pod.
A boolean key given as anything but true or false stops the render: a quoted "false"
must not silently harden or loosen anything.
*/}}
{{- define "issassist.apiSecurityContext" -}}
{{- $in := (.Values.api | default dict).securityContext -}}
{{- if kindIs "invalid" $in }}{{ $in = dict }}{{ end -}}
{{- if not (kindIs "map" $in) -}}
{{- fail "api.securityContext must be a map (a container securityContext), e.g. readOnlyRootFilesystem: false" -}}
{{- end -}}
{{- $sc := dict "runAsNonRoot" true "runAsUser" 1000 "runAsGroup" 1000
      "allowPrivilegeEscalation" false "readOnlyRootFilesystem" true
      "capabilities" (dict "drop" (list "ALL"))
      "seccompProfile" (dict "type" "RuntimeDefault") -}}
{{- range $k := keys $in | sortAlpha -}}
{{- $v := get $in $k -}}
{{- if or (kindIs "invalid" $v) (and (kindIs "string" $v) (eq $v "")) -}}
{{- $_ := unset $sc $k -}}
{{- else -}}
{{- if and (has $k (list "runAsNonRoot" "allowPrivilegeEscalation" "readOnlyRootFilesystem" "privileged")) (not (kindIs "bool" $v)) -}}
{{- fail (printf "api.securityContext.%s must be true or false" $k) -}}
{{- end -}}
{{- $_ := set $sc $k $v -}}
{{- end -}}
{{- end -}}
{{- toYaml $sc -}}
{{- end }}

{{/*
The API pod's fsGroup, or "" for none (as before 2026/11/27). Set while a key is mounted
0440 into the pod, so the API's group can read it and no other uid can: the LLM client
key (aiAnalysis.providers.local.clientTls, its own fsGroup) or the restore-test token
(autoRegister, the image's `issassist` group 1000, or the LLM's when both are on).
*/}}
{{- define "issassist.apiFsGroup" -}}
{{- $llmTls := include "issassist.llmClientTls" . | fromJson -}}
{{- $rtAuto := include "issassist.restoreTestAutoRegister" . | fromJson -}}
{{- $pkg := include "issassist.supportPackages" . | fromJson -}}
{{- if $llmTls.secretName -}}
{{- $llmTls.fsGroup -}}
{{- else if or $rtAuto.secretName $pkg.enabled -}}
1000
{{- end -}}
{{- end }}

{{/*
Whether the tsm-agent's gRPC port (50051) runs mutual TLS: "true" or "false"
(tsmAgent.grpc.tls.enabled, #642). Missing -- an upgrade with --reuse-values carries
the old values forward, which have no grpc key -- is on, like the default, so the
upgrade that ships this switches both sides to TLS. Anything but true or false stops
the render, and so does `tls: false` written as a shorthand: read through
`default dict`, a bare `false` would silently have meant "on".
*/}}
{{- define "issassist.agentGrpcTls" -}}
{{- $grpc := (.Values.tsmAgent | default dict).grpc -}}
{{- if kindIs "invalid" $grpc }}{{ $grpc = dict }}{{ end -}}
{{- if not (kindIs "map" $grpc) -}}
{{- fail "tsmAgent.grpc must be a map: set tsmAgent.grpc.tls.enabled to true or false" -}}
{{- end -}}
{{- $tls := $grpc.tls -}}
{{- if kindIs "invalid" $tls }}{{ $tls = dict }}{{ end -}}
{{- if not (kindIs "map" $tls) -}}
{{- fail "tsmAgent.grpc.tls must be a map: set tsmAgent.grpc.tls.enabled to true or false" -}}
{{- end -}}
{{- $enabled := toString $tls.enabled -}}
{{- if eq $enabled "<nil>" }}{{ $enabled = "true" }}{{ end -}}
{{- if not (has $enabled (list "true" "false")) -}}
{{- fail "tsmAgent.grpc.tls.enabled must be true or false" -}}
{{- end -}}
{{- $enabled -}}
{{- end }}

{{/*
The API's names in its certificate (#646), as a JSON list: the API Service's short
name and its names inside the cluster. `api-cert` carries these plus "localhost", and
the agent's allow-list is drawn from the same list, so the two cannot drift apart.
"localhost" is left out here on purpose: every certificate the chart issues carries
it, so it cannot identify the API.
*/}}
{{- define "issassist.apiCertNames" -}}
{{- $ns := .Release.Namespace -}}
{{- list "api" (printf "api.%s.svc" $ns) (printf "api.%s.svc.cluster.local" $ns) | toJson -}}
{{- end }}

{{/*
The certificate names the tsm-agent answers on its gRPC port, as a JSON list
(tsmAgent.grpc.allowedClients, #646). Empty or missing (an upgrade with
--reuse-values from a chart without the key) is the API's own names. A list given
in values may only narrow that: every name must be one of the API's certificate
names, or the render stops. The agent refuses to start with an empty list, and this
never renders one.
*/}}
{{- define "issassist.agentAllowedClients" -}}
{{- $apiNames := include "issassist.apiCertNames" . | fromJsonArray -}}
{{- $grpc := (.Values.tsmAgent | default dict).grpc -}}
{{- $given := list -}}
{{- if kindIs "map" $grpc }}{{ $given = $grpc.allowedClients }}{{ end -}}
{{- if kindIs "invalid" $given }}{{ $given = list }}{{ end -}}
{{- if not (kindIs "slice" $given) -}}
{{- fail "tsmAgent.grpc.allowedClients must be a list of names (empty: the API's own names)" -}}
{{- end -}}
{{- if not $given -}}
{{- $apiNames | toJson -}}
{{- else -}}
{{- range $given -}}
{{- if not (has (toString .) $apiNames) -}}
{{- fail (printf "tsmAgent.grpc.allowedClients: every name must be one of the API certificate's names: %s" (join ", " $apiNames)) -}}
{{- end -}}
{{- end -}}
{{- $given | uniq | toJson -}}
{{- end -}}
{{- end }}

{{/*
The agent image this chart ships: the same reference as tsmAgent.image in values.yaml
(scripts/check_image_registry_render.sh fails when the two differ). Helm does not give
templates the chart's values.yaml, so the reference is repeated here for
issassist.agentImageReleaseWarning. Change both together.
*/}}
{{- define "issassist.shippedAgentImage" -}}
ghcr.io/isstech/issassist-tsm-agent:sha-339a71406c1bb83adcf14a5291e5c113152f8b0e@sha256:09a3c80b4ed673b58702b572b3572c8c33e74e1b3bd3de0c8a69bfd385c599e6
{{- end }}

{{/*
A warning for NOTES.txt (#646): the agent image is not tagged with this chart's
release (appVersion; a "-<build>" suffix is ignored). tsmAgent.grpc.allowedClients
takes effect only with the agent image of the same release. Images are pinned by
digest (#643 step 3), so the tag is read in front of the digest (`name:tag@sha256:…`).
The image this chart ships (issassist.shippedAgentImage) is of its release by definition,
whatever its tag says (the agent's images carry only a sha-<commit> tag). A digest
without a tag cannot be checked, and warns. Empty when the agent or TLS is off.
*/}}
{{- define "issassist.agentImageReleaseWarning" -}}
{{- if and .Values.tsmAgent.enabled (eq (include "issassist.agentGrpcTls" .) "true") }}
{{- $image := toString .Values.tsmAgent.image }}
{{- $shipped := include "issassist.shippedAgentImage" . }}
{{- $tag := "" }}
{{- $last := last (splitList "/" (first (splitList "@" $image))) }}
{{- if contains ":" $last }}{{ $tag = last (splitList ":" $last) }}{{ end }}
{{- $release := first (splitList "-" $tag) }}
{{- if and (ne $image $shipped) (ne $release (toString .Chart.AppVersion)) }}

WARNING: the IBM Storage Protect agent image ({{ $image }}) is not tagged with this chart's
release ({{ .Chart.AppVersion }}). tsmAgent.grpc.allowedClients (#646) takes effect
only with the agent image of the same release. Set tsmAgent.image to the tag this
chart ships, or check that the agent logs "Answering only clients whose certificate
names one of" at start.
{{- end }}
{{- end }}
{{- end }}

{{/*
The end of a container's start script when it serves or calls the agent's gRPC with
mutual TLS (#642): start /entrypoint.sh, and restart the container once cert-manager
has renewed its certificate.

The process reads its certificate once, from a copy made at start, so a renewal
(72 h before expiry) would otherwise go unnoticed until the old certificate expired
and the other side refused it. Every 5 minutes a watcher compares the mounted Secret
(a directory mount, which Kubernetes updates) with that copy. Once it differs, the
watcher waits a random time of up to an hour, so the replicas, which all share one
Secret, do not restart together, and exits. The server is then stopped and the
container ends; the kubelet starts it again and the start script copies the new
certificate. Expect one restart per pod per renewal (yearly, global.certDuration).

bash stays PID 1 here, and the kernel drops any signal PID 1 has no handler for. So
TERM and INT are trapped and passed on to the server, and the script keeps waiting
until the server has exited: without that, every pod stop was a SIGKILL after the
grace period. `wait -n` returns when either the server or the watcher ends, so a
watcher that dies takes the container with it rather than leaving an expiring
certificate in a pod that looks healthy.

Follows a line ending in `&& \`: the `true || exit 1` closes that chain.
dict: mounted -- the certificate in the Secret mount; copy -- the copy read at start.
*/}}
{{- define "issassist.certRenewalRestart" -}}
true || exit 1
stopping=0
/entrypoint.sh &
server=$!
trap 'stopping=1; kill -TERM "$server" 2>/dev/null' TERM INT
(
  while sleep 300; do
    renewed=$(cat {{ .mounted | quote }} 2>/dev/null) || continue
    if [ -n "$renewed" ] && [ "$renewed" != "$(cat {{ .copy | quote }})" ]; then
      delay=$((RANDOM % 3600))
      echo "cert-manager renewed the certificate: restarting in ${delay} s to load it (#642)"
      sleep "$delay"
      exit 0
    fi
  done
) &
watcher=$!
wait -n "$server" "$watcher"
rc=$?
if [ "$stopping" = 0 ] && kill -0 "$server" 2>/dev/null; then
  kill -TERM "$server" 2>/dev/null
fi
while kill -0 "$server" 2>/dev/null; do
  wait "$server"
  rc=$?
done
kill "$watcher" 2>/dev/null
exit "$rc"
{{- end }}

{{/*
Support packages (support.packages, isstech-issues#658) as JSON: {"enabled": bool,
"claim": the PVC's name, "create": whether the chart creates it, "hosts": the storage
hosts as one comma-separated string, "keepDays"/"maxCount"/"maxGb": strings ("" = the
API's default), "resources": the API container's resources or {}, "accessMode": the
chart-created PVC's access mode, "" with existingClaim}.
accessMode (default ReadWriteMany) is only read when the chart creates the PVC: with
existingClaim the operator's claim decides. ReadWriteOnce is refused unless the API runs
exactly one pod (api.replicas unset, which is Kubernetes' 1, or 1, and no
api.autoscaling.enabled): an RWO volume cannot be mounted by API pods on different
nodes. With it the API Deployment is Recreate (see deployment.yaml).
Missing (an upgrade with --reuse-values from a chart without the key) is off. Anything
but true or false for `enabled` stops the render, like a storage host that is not a
plain host name: a typo must never widen where a support package may be uploaded.
*/}}
{{- define "issassist.supportPackages" -}}
{{- $p := ((.Values.support | default dict).packages | default dict) -}}
{{- $on := $p.enabled -}}
{{- if and (not (kindIs "invalid" $on)) (not (kindIs "bool" $on)) -}}
{{- fail "support.packages.enabled must be true or false." -}}
{{- end -}}
{{- $out := dict "enabled" false -}}
{{- if $on -}}
{{- /* Defaults, for a key that is MISSING (hasKey), not one set to empty. An upgrade with
       --reuse-values renders with the old chart's values.yaml, which has no
       support.packages keys at all: without these, size was missing (refused) and
       storageHosts rendered empty. An explicit storageHosts: "" stays "send nothing",
       and an explicit "" resource stays "no limit". These must equal values.yaml:
       check_support_packages_render.sh compares the two renders byte for byte.
       keepDays/maxCount/maxGb/existingClaim/storageClass default to unset. */ -}}
{{- $defaults := dict "size" "32Gi" "storageHosts" "s3.sto1.safedc.net" "accessMode" "ReadWriteMany" "resources" (dict "limits" (dict "memory" "4Gi" "ephemeral-storage" "2Gi") "requests" (dict "memory" "1Gi" "ephemeral-storage" "512Mi")) -}}
{{- $p = deepCopy $p -}}
{{- range $k, $v := $defaults -}}
{{- if not (hasKey $p $k) -}}
{{- $_ := set $p $k (deepCopy $v) -}}
{{- else if and (eq $k "resources") (kindIs "map" (index $p $k)) -}}
{{- $r := index $p $k -}}
{{- range $kind, $set := $v -}}
{{- if not (hasKey $r $kind) -}}
{{- $_ := set $r $kind (deepCopy $set) -}}
{{- else if kindIs "map" (index $r $kind) -}}
{{- range $name, $q := $set -}}
{{- if not (hasKey (index $r $kind) $name) -}}
{{- $_ := set (index $r $kind) $name $q -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $claim := ($p.existingClaim | default "" | toString | trim) -}}
{{- if and $claim (not (regexMatch "^[a-z0-9]([-a-z0-9]{0,251}[a-z0-9])?$" $claim)) -}}
{{- fail "support.packages.existingClaim must be the name of a PersistentVolumeClaim (lower-case letters, digits and '-')." -}}
{{- end -}}
{{- /* Every PVC this chart renders, plus webgui-static-files, which charts before
       1.6.0 created (still refused: an upgrade from such a chart deletes it). Naming one of them would mount another
       component's data on the API (a database), or, for api-support-packages, make the
       chart stop rendering its own PVC and Helm delete it with the packages on it.
       Add a name here when a PVC is added; check_support_packages_render.sh fails
       when a rendered PVC is missing from this list. */ -}}
{{- $chartClaims := list "api-postgres" "api-valkey" "api-support-packages" "tsm-agent-postgres" "tsm-agent-valkey" "superset-postgres" "superset-valkey" "webgui-static-files" "pgadmin" -}}
{{- if has $claim $chartClaims -}}
{{- fail (printf "support.packages.existingClaim must be a PVC you created for support packages, not one this chart manages (%s)." $claim) -}}
{{- end -}}
{{- if and (not $claim) (not ($p.size | default "" | toString | trim)) -}}
{{- fail "support.packages.size is needed when support.packages.existingClaim is empty." -}}
{{- end -}}
{{- $hosts := list -}}
{{- range $raw := splitList "," ($p.storageHosts | default "" | toString) -}}
{{- $h := $raw | trim | lower | trimSuffix "." -}}
{{- if $h -}}
{{- if not (regexMatch "^([a-z0-9]([-a-z0-9]{0,61}[a-z0-9])?\\.)+[a-z]([-a-z0-9]{0,61}[a-z0-9])?$" $h) -}}
{{- fail "support.packages.storageHosts takes host names only, comma-separated: no '*', scheme, port, path or IP address." -}}
{{- end -}}
{{- $hosts = append $hosts $h -}}
{{- end -}}
{{- end -}}
{{- range $k := list "keepDays" "maxCount" "maxGb" -}}
{{- $v := (index $p $k) | default "" | toString | trim -}}
{{- if and $v (not (regexMatch "^[1-9][0-9]{0,5}$" $v)) -}}
{{- fail (printf "support.packages.%s must be a whole number above 0, or empty for the default." $k) -}}
{{- end -}}
{{- $_ := set $out $k $v -}}
{{- end -}}
{{- /* The volume must hold maxGb of kept packages plus one being written: a mismatch
       is how a customer's volume fills up. Checked whenever the chart sizes the volume
       (no existingClaim). An unset maxGb is the API's default, so `size: 10Gi` alone is
       refused too. size is whole Gi then, so the comparison cannot be fooled by a unit.
       $apiMaxGb mirrors issassist-api's default for IA_SUPPORT_PACKAGE_MAX_GB
       (src/issassist/support/package_store.py); change both together. */ -}}
{{- $apiMaxGb := 20 -}}
{{- if not $claim -}}
{{- $maxGb := ternary (atoi $out.maxGb) $apiMaxGb (ne $out.maxGb "") -}}
{{- $size := ($p.size | default "" | toString | trim) -}}
{{- if not (regexMatch "^[1-9][0-9]{0,5}Gi$" $size) -}}
{{- fail (printf "support.packages.size must be whole Gi (e.g. 32Gi); got %q. Or name your own PVC in support.packages.existingClaim." $size) -}}
{{- end -}}
{{- if lt (atoi (trimSuffix "Gi" $size)) (add $maxGb 10) -}}
{{- fail (printf "support.packages.size (%s) must be at least maxGb + 10 Gi (%dGi, maxGb %d%s): the volume holds maxGb of packages plus one being written." $size (add $maxGb 10) $maxGb (ternary "" ", the API's default" (ne $out.maxGb ""))) -}}
{{- end -}}
{{- end -}}
{{- $mode := "" -}}
{{- if not $claim -}}
{{- $mode = ($p.accessMode | default "ReadWriteMany" | toString | trim) -}}
{{- if not (has $mode (list "ReadWriteMany" "ReadWriteOnce")) -}}
{{- fail (printf "support.packages.accessMode must be ReadWriteMany or ReadWriteOnce; got %q." $mode) -}}
{{- end -}}
{{- if eq $mode "ReadWriteOnce" -}}
{{- $api := .Values.api | default dict -}}
{{- $replicas := ternary "1" ($api.replicas | toString | trim) (kindIs "invalid" $api.replicas) -}}
{{- $autoscale := (($api.autoscaling | default dict).enabled | default false) -}}
{{- if or (ne $replicas "1") $autoscale -}}
{{- fail (printf "support.packages.accessMode ReadWriteOnce needs exactly one API pod (api.replicas is %s%s): an RWO volume cannot be mounted by API pods on different nodes. Use ReadWriteMany storage, or run one API pod (api.replicas 1, no autoscaling)." $replicas (ternary ", api.autoscaling is on" "" (not (not $autoscale)))) -}}
{{- end -}}
{{- end -}}
{{- end -}}
{{- $res := dict -}}
{{- range $kind, $set := ($p.resources | default dict) -}}
{{- $clean := dict -}}
{{- range $name, $q := ($set | default dict) -}}
{{- if ($q | default "" | toString | trim) -}}
{{- $_ := set $clean $name ($q | toString | trim) -}}
{{- end -}}
{{- end -}}
{{- if $clean -}}
{{- $_ := set $res $kind $clean -}}
{{- end -}}
{{- end -}}
{{- $_ := set $out "enabled" true -}}
{{- $_ := set $out "claim" ($claim | default "api-support-packages") -}}
{{- $_ := set $out "create" (not $claim) -}}
{{- $_ := set $out "hosts" (join "," $hosts) -}}
{{- $_ := set $out "resources" $res -}}
{{- $_ := set $out "accessMode" $mode -}}
{{- $_ := set $out "size" ($p.size | default "" | toString | trim) -}}
{{- end -}}
{{- $out | toJson -}}
{{- end }}
