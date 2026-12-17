#!/usr/bin/env bash
# Live check for isstech-issues#682 (manual, needs docker; CI runs the render half,
# check_postgres_key_mode_render.sh). Run from the chart root:
#   bash scripts/check_postgres_key_mode_live.sh [api-postgres|tsm-agent-postgres]
# Renders the Postgres Deployment and its postgresql.conf, then starts the pinned image
# with the rendered command, args and env, and a throwaway CA and server certificate laid
# out as a Kubernetes Secret volume (0644 files behind ..data symlinks). Passes when
# Postgres comes up, serves this connection over SSL, and the key copy is postgres-owned
# 0600. Postgres refuses to start with a key that is group/world-readable or not owned
# by its own user (or root), so a start is the image's own verdict on the key.
set -u
fail=0
name=${1:-api-postgres}
T=templates/dependencies/$name/deployment.yaml
ok() { echo "ok   $1"; }
bad() { echo "FAIL $1"; fail=1; }
expect() { local what=$1; shift; if "$@"; then ok "$what"; else bad "$what"; fi; }

w=$(mktemp -d)
cid=""
cleanup() { [ -n "$cid" ] && docker rm -f -v "$cid" >/dev/null 2>&1; rm -rf "$w"; }
trap cleanup EXIT

helm template t . --namespace issassist --show-only "$T" >"$w/deploy.yaml" || exit 1
helm template t . --namespace issassist --show-only templates/configmaps.yaml >"$w/cms.yaml" || exit 1
python3 -I - "$w" <<'EOF' || exit 1
import json, sys, yaml
w = sys.argv[1]
d = yaml.safe_load(open(f"{w}/deploy.yaml"))
c = d["spec"]["template"]["spec"]["containers"][0]
json.dump({"image": c["image"], "command": c["command"], "args": c["args"],
           "env": {e["name"]: e["value"] for e in c.get("env", []) if "value" in e}},
          open(f"{w}/container.json", "w"))
for cm in yaml.safe_load_all(open(f"{w}/cms.yaml")):
    if cm and cm.get("metadata", {}).get("name") == "postgres-config":
        open(f"{w}/postgresql.conf", "w").write(cm["data"]["postgresql.conf"])
EOF
[ -s "$w/postgresql.conf" ] || { echo "FAIL no postgres-config ConfigMap rendered"; exit 1; }
image=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["image"])' "$w/container.json")
script=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["args"][-1])' "$w/container.json")
shell=$(python3 -I -c 'import json,sys; print(json.load(open(sys.argv[1]))["command"][0])' "$w/container.json")
envargs=()
while IFS= read -r -d '' kv; do envargs+=(-e "$kv"); done < <(python3 -I -c '
import json, sys
for k, v in json.load(open(sys.argv[1]))["env"].items(): sys.stdout.write(f"{k}={v}\0")' "$w/container.json")

# A throwaway CA and server certificate. Never a real key.
openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj "/CN=check-ca" \
  -keyout "$w/ca.key" -out "$w/ca.crt" 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=$name" -keyout "$w/tls.key" -out "$w/tls.csr" 2>/dev/null
printf 'subjectAltName=DNS:%s,DNS:localhost\n' "$name" >"$w/ext"
openssl x509 -req -in "$w/tls.csr" -CA "$w/ca.crt" -CAkey "$w/ca.key" -CAcreateserial \
  -days 1 -extfile "$w/ext" -out "$w/tls.crt" 2>/dev/null
ts=$w/secret/..2026_12_17_00_00_00.1
mkdir -p "$ts" "$w/auth"
cp "$w/tls.key" "$w/tls.crt" "$w/ca.crt" "$ts/"
chmod 755 "$w/secret" "$ts"; chmod 644 "$ts"/*
ln -s ..2026_12_17_00_00_00.1 "$w/secret/..data"
for f in tls.key tls.crt ca.crt; do ln -s "..data/$f" "$w/secret/$f"; done
printf check >"$w/auth/username"; printf 'check-only-%s' "$RANDOM$RANDOM" >"$w/auth/password"
chmod 755 "$w/auth"; chmod 644 "$w/auth"/* "$w/postgresql.conf" "$w/ca.crt"; chmod 755 "$w"

cid=$(docker run -d --entrypoint "$shell" "${envargs[@]}" \
  -v "$w/postgresql.conf:/etc/postgresql/postgresql.conf:ro" \
  -v "$w/secret:/etc/postgresql/_certs:ro" \
  -v "$w/auth:/etc/postgresql/auth:ro" \
  -v "$w/ca.crt:/etc/postgresql/ca.crt:ro" \
  "$image" -c "$script") || { echo "FAIL docker run $image"; exit 1; }
echo "image: $image ($(docker inspect -f '{{.Image}}' "$cid"))"

ready=0
for _ in $(seq 60); do
  # The entrypoint's temporary init server logs "ready" once before the real start.
  if docker logs "$cid" 2>&1 | sed -n '/init process complete/,$p' | grep -q "database system is ready to accept connections"; then ready=1; break; fi
  [ "$(docker inspect -f '{{.State.Running}}' "$cid")" = true ] || break
  sleep 1
done
logs=$(docker logs "$cid" 2>&1)
echo "--- log lines (key, SSL, ready, FATAL)"
grep -iE "ready to accept|private key|ssl|FATAL|listening" <<<"$logs" | sed 's/^/    /'
expect "$name: Postgres starts with the rendered start script" test "$ready" = 1
expect "$name: no FATAL in the log" bash -c '! grep -q FATAL <<<"$1"' _ "$logs"
if [ "$ready" = 1 ]; then
  keystat=$(docker exec "$cid" stat -L -c '%U:%G %a %F' /etc/postgresql/certs/tls.key)
  expect "$name: the key copy is postgres-owned 0600 ($keystat)" test "$keystat" = "postgres:postgres 600 regular file"
  sslrow=$(docker exec -e PGPASSWORD="$(cat "$w/auth/password")" "$cid" psql -At \
    "host=localhost user=check dbname=${name%-postgres} sslmode=verify-full sslrootcert=/etc/postgresql/_certs/ca.crt" \
    -c "select ssl, version from pg_stat_ssl where pid = pg_backend_pid(); show ssl" 2>&1)
  echo "--- pg_stat_ssl / show ssl: $(tr '\n' ' ' <<<"$sslrow")"
  expect "$name: this connection is SSL, verified against the CA" grep -qE '^t\|TLSv1\.[23]$' <<<"$sslrow"
  expect "$name: show ssl = on" grep -qx on <<<"$sslrow"
fi
exit $fail
