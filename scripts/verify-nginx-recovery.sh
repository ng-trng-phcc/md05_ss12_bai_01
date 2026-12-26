#!/usr/bin/env bash
# All negative tests use an independent full candidate. Active files stay valid.
set -Eeuo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
export DOCKER_HOST=${DOCKER_HOST:-unix:///run/user/$(id -u)/docker.sock}
E="$ROOT/docs/evidence"
R="$ROOT/.runtime"
mkdir -p "$E" "$R"
exec 9>"$R/verification.lock"
flock -n 9 || { echo 'Another assignment verification is running.' >&2; exit 1; }
for tool in docker curl python3 timeout jq; do command -v "$tool" >/dev/null; done
dc() { timeout 30s docker compose -f "$ROOT/docker-compose.yml" -p rikkei-ss12-bai01 "$@"; }
nx() { dc exec -T nginx "$@"; }
http_check() {
  local name=$1
  logcmd "curl --noproxy '*' --connect-timeout 2 --max-time 5 -i -H 'Host: example.com' http://127.0.0.1:$PORT/"
  curl --noproxy '*' --connect-timeout 2 --max-time 5 -sS -D "$R/$name.headers" -o "$R/$name.json" -H 'Host: example.com' "http://127.0.0.1:$PORT/" || fail "$name HTTP transport"
  cat "$R/$name.headers" "$R/$name.json" | tr -d '\r' > "$E/$name-http-response.txt"
  grep -q '^HTTP/1.1 200' "$R/$name.headers" || fail "$name HTTP not 200"
  grep -qi '^X-Upstream-App: rikkei-ss12-bai01-backend' "$R/$name.headers" || fail "$name missing backend marker"
  jq -e '.service=="rikkei-ss12-bai01-backend" and .status=="ok" and .port==8080 and .host=="example.com" and .path=="/" and (.realIp|length>0)' "$R/$name.json" >/dev/null || fail "$name backend/header assertions"
}
logcmd() { printf '%s\n' "$*" >> "$E/executed-runtime-commands.txt"; }
fail() { echo "FAIL: $*" | tee -a "$E/verification-summary.txt"; exit 1; }
pass() { echo "PASS: $*" | tee -a "$E/verification-summary.txt"; }
capture() {
  local file=$1; shift
  local command=$1; shift
  if [[ $command == nx ]]; then
    logcmd "docker compose -p rikkei-ss12-bai01 exec -T nginx $(printf '%q ' "$@" | sed 's/ $//')"
  elif [[ $command == bash ]]; then
    logcmd 'timeout 15s docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t && timeout 15s docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -s reload'
  else
    logcmd "$command $(printf '%q ' "$@" | sed 's/ $//')"
  fi
  local rc=0
  if [[ $command == nx ]]; then
    nx "$@" > "$file" 2>&1 || rc=$?
  else
    "$command" "$@" > "$file" 2>&1 || rc=$?
  fi
  printf '\nexit_code=%s\n' "$rc" >> "$file"
  return "$rc"
}
cleanup() {
  local rc=$?
  # Never overwrite user input. This lab does not alter the active file at all.
  if ! cmp -s nginx/app.conf "$R/valid-app.conf"; then
    echo 'FAIL: active source changed unexpectedly; manual review required.' >&2
    rc=1
  fi
  if (( rc != 0 )); then printf 'OVERALL: FAIL (exit %s)\n' "$rc" >> "$E/verification-summary.txt"; fi
  trap - EXIT
  exit "$rc"
}

# Reject drift BEFORE running any experiment.
python3 - <<'PY'
from pathlib import Path
old = Path('docs/legacy/app.conf').read_text()
new = Path('nginx/app.conf').read_text()
bad = '        proxy_pass http://localhost:8080\n'
assert old.count(bad) == 1
assert new == old.replace(bad, bad.rstrip('\n') + ';\n')
assert new == Path('nginx/sites-available/app.conf').read_text()
PY
cp nginx/app.conf "$R/valid-app.conf"
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
date -Iseconds > "$E/verification-summary.txt"
: > "$E/executed-runtime-commands.txt"
: > "$R/reload-invocations.txt"
START=$(date -u +%Y-%m-%dT%H:%M:%SZ)
timeout 10s docker info --format '{{json .SecurityOptions}}' | grep -q rootless || fail 'rootless engine required'
dc ps --format json > "$E/compose-status.json"
NID=$(dc ps -q nginx); BID=$(dc ps -q backend)
[[ -n "$NID" && -n "$BID" ]] || fail 'start laboratory with compose up first'
for pair in "$NID:nginx" "$BID:backend"; do
  id=${pair%:*}; role=${pair##*:}
  [[ $(docker inspect -f '{{index .Config.Labels "com.docker.compose.project"}}' "$id") == rikkei-ss12-bai01 ]] || fail 'wrong project'
  [[ $(docker inspect -f '{{.State.Running}}' "$id") == true ]] || fail "$role not running"
done
PORT=$(docker inspect "$BID" | jq -er '.[0].NetworkSettings.Ports["80/tcp"] | select(length==1) | .[0] | select(.HostIp=="127.0.0.1") | .HostPort')
[[ "$PORT" =~ ^[0-9]+$ ]] || fail 'invalid host port'
export PORT NID BID
snapshot() {
  local out=$1
  docker inspect "$NID" "$BID" | python3 -c '
import json,subprocess,sys,os,datetime
n,b=json.load(sys.stdin)
raw=subprocess.check_output(["timeout","10s","docker","exec",n["Id"],"sh","-c", "m=$(cat /var/run/nginx.pid); cat /proc/$m/stat; cat /proc/$m/task/$m/children; echo; cat /proc/stat | grep ^btime; getconf CLK_TCK"]).decode().splitlines()
stat=raw[0]; tail=stat[stat.rfind(")")+2:].split(); ticks=int(tail[19]); hz=int(raw[3]); boot=int(raw[2].split()[1])
workers=[]
for pid in raw[1].split():
    result=subprocess.run(["timeout","10s","docker","exec",n["Id"],"cat",f"/proc/{pid}/cmdline"],capture_output=True)
    if result.returncode: continue  # An old graceful worker may just have exited.
    cmd=result.stdout.decode().replace("\0"," ").strip()
    if "worker process" in cmd: workers.append(int(pid))
json.dump(dict(observed_at=datetime.datetime.now(datetime.timezone.utc).isoformat(),container_id=n["Id"],container_started_at=n["State"]["StartedAt"],host_master_pid=n["State"]["Pid"],master_pid=int(stat.split()[0]),master_start_ticks=ticks,master_start_utc=datetime.datetime.fromtimestamp(boot+ticks/hz,datetime.timezone.utc).isoformat(),workers=workers,backend_id=b["Id"],backend_started_at=b["State"]["StartedAt"],backend_host_pid=b["State"]["Pid"],running=n["State"]["Running"],backend_running=b["State"]["Running"]),sys.stdout,indent=2)
' > "$out"
}
BACKEND_STOP_TEST=$(docker inspect "$BID" | jq -r '.[0]|[.Id,.State.StartedAt,(.State.Pid|tostring)]|@tsv')
capture "$E/nginx-before-independent-stop-start-test.txt" nx nginx -t || fail 'pre-start config'
logcmd 'docker compose -p rikkei-ss12-bai01 stop nginx'
dc stop nginx 2>&1 | sed 's/[[:space:]]\+$//' > "$E/nginx-independent-stop.txt" || fail 'scoped Nginx stop'
[[ $(docker inspect -f '{{.State.Running}}' "$BID") == true ]] || fail 'backend stopped with Nginx'
dc exec -T backend node --input-type=module -e 'const r=await fetch("http://[::1]:8080/",{signal:AbortSignal.timeout(3000)});if(r.status!==200)process.exit(1);console.log(JSON.stringify({status:r.status,service:(await r.json()).service}))' > "$E/backend-during-nginx-stop.txt" || fail 'backend did not answer while Nginx stopped'
logcmd 'docker compose -p rikkei-ss12-bai01 start nginx'
dc start nginx 2>&1 | sed 's/[[:space:]]\+$//' > "$E/nginx-independent-start.txt" || fail 'scoped Nginx start'
for (( attempt=0; attempt<30; attempt++ )); do
  [[ $(docker inspect -f '{{.State.Running}}' "$NID") == true ]] && break
  sleep 0.2
done
[[ $(docker inspect -f '{{.State.Running}}' "$NID") == true ]] || fail 'Nginx did not restart'
BACKEND_STOP_TEST_AFTER=$(docker inspect "$BID" | jq -r '.[0]|[.Id,.State.StartedAt,(.State.Pid|tostring)]|@tsv')
[[ "$BACKEND_STOP_TEST" == "$BACKEND_STOP_TEST_AFTER" ]] || fail 'backend namespace anchor changed during Nginx-only start'
printf '{"backend_before":{"id":"%s","started_at":"%s","host_pid":%s},"backend_after":{"id":"%s","started_at":"%s","host_pid":%s},"unchanged":true}\n' \
  "$(cut -f1 <<< "$BACKEND_STOP_TEST")" "$(cut -f2 <<< "$BACKEND_STOP_TEST")" "$(cut -f3 <<< "$BACKEND_STOP_TEST")" \
  "$(cut -f1 <<< "$BACKEND_STOP_TEST_AFTER")" "$(cut -f2 <<< "$BACKEND_STOP_TEST_AFTER")" "$(cut -f3 <<< "$BACKEND_STOP_TEST_AFTER")" > "$E/nginx-stop-start-backend-continuity.json"
printf 'PASS: Nginx-only stop/start: backend namespace anchor and backend direct HTTP remain unchanged\n' >> "$E/verification-summary.txt"
capture "$E/baseline-configuration-test.txt" nx nginx -t || fail 'baseline syntax'
capture "$E/nginx-version.txt" nx nginx -v || fail 'version'
snapshot "$E/process-before.json"
http_check baseline
logcmd 'docker compose -p rikkei-ss12-bai01 exec -T backend node -e <internal dual-loopback HTTP assertions>'
dc exec -T backend node --input-type=module -e '
for (const h of ["127.0.0.1", "[::1]"]) {
 const r=await fetch(`http://${h}:8080/`,{signal:AbortSignal.timeout(3000)});
 const j=await r.json(); if(r.status!==200 || j.port!==8080 || j.service!=="rikkei-ss12-bai01-backend")process.exit(1);
 console.log(JSON.stringify({endpoint:`http://${h}:8080/`,status:r.status,body:j}));
}
const http=await import("node:http");
await new Promise((resolve,reject)=>{
 const req=http.get({hostname:"127.0.0.1",port:80,path:"/",headers:{Host:"example.com"},timeout:3000},r=>{
  let body="";r.on("data",c=>body+=c);r.on("end",()=>{
   try {const j=JSON.parse(body);if(r.statusCode!==200 || j.host!=="example.com" || j.service!=="rikkei-ss12-bai01-backend")throw Error("internal proxy assertion");
    console.log(JSON.stringify({endpoint:"http://127.0.0.1:80/",status:r.statusCode,body:j}));resolve();
   } catch(e){reject(e);}
  });
 });req.on("timeout",()=>req.destroy(Error("timeout")));req.on("error",reject);
});
' > "$E/internal-http-verification.txt" || fail 'internal ports'
OTHER=$(curl --noproxy '*' --connect-timeout 2 --max-time 5 -sS -o /dev/null -w '%{http_code}' -H 'Host: not-example.invalid' "http://127.0.0.1:$PORT/")
printf 'Host: not-example.invalid -> HTTP %s\n' "$OTHER" > "$E/host-selection.txt"
[[ "$OTHER" == 421 ]] || fail 'Host server selection'
pass 'baseline: internal 8080 IPv4/IPv6, internal 80, published loopback 200, backend marker, Host selection'
pass 'preserved original; correction is exactly one semicolon; native reference identical'

INVALID_RC=0
capture "$E/invalid-configuration-test.txt" nx nginx -t -c /lab/candidate-nginx.conf || INVALID_RC=$?
(( INVALID_RC > 0 && INVALID_RC < 124 )) || fail "expected parser rejection, got $INVALID_RC"
grep -Eq '(invalid number of arguments.*proxy_pass|unexpected.*proxy_set_header)' "$E/invalid-configuration-test.txt" || fail 'not the expected parser fault'
pass "original candidate rejected by Nginx parser (exit $INVALID_RC)"

reload_action() {
  printf '%s\n' "$1" >> "$R/reload-invocations.txt"
  nx nginx -s reload
}
logcmd 'docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t -c /lab/candidate-nginx.conf && reload_action negative (records invocation then nginx -s reload)'
GATE_RC=0
{ nx nginx -t -c /lab/candidate-nginx.conf && reload_action negative; } > "$E/negative-reload-gate.txt" 2>&1 || GATE_RC=$?
printf '\nvalidation_exit_code=%s\nreload_invocations=%s\n' "$GATE_RC" "$(wc -l < "$R/reload-invocations.txt")" >> "$E/negative-reload-gate.txt"
(( GATE_RC == INVALID_RC )) || fail 'negative gate exit mismatch'
[[ ! -s "$R/reload-invocations.txt" ]] || fail 'reload ran after failed validation'
http_check failed-validation
snapshot "$E/process-after-invalid.json"
python3 - <<'PY'
import json
from pathlib import Path
a,b=[json.loads(Path('docs/evidence/'+n+'.json').read_text()) for n in ['process-before','process-after-invalid']]
for k in ['container_id','container_started_at','master_pid','host_master_pid','master_start_ticks','workers','backend_id','backend_started_at','backend_host_pid']:
    assert a[k]==b[k], (k,a[k],b[k])
assert b['running'] and b['backend_running']
PY
{
  cat "$E/negative-reload-gate.txt"
  cat "$E/process-after-invalid.json"
  printf '\nHTTP while invalid candidate was rejected:\n'
  cat "$E/failed-validation-http-response.txt"
} > "$E/failed-validation-service-status.txt"
pass 'negative && gate: reload NOT executed; same master/workers/container/backend; HTTP 200 continues'

set +e
diff -u docs/legacy/app.conf nginx/app.conf > "$R/semicolon-fix.raw"
DIFF_RC=$?
set -e
(( DIFF_RC == 1 )) || fail 'expected one-file semicolon difference'
sed 's/[[:space:]]\+$//' "$R/semicolon-fix.raw" > "$E/semicolon-fix.diff"
capture "$E/corrected-configuration-test.txt" nx nginx -t || fail 'corrected syntax'
snapshot "$E/process-before-reload.json"
logcmd 'docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t && docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -s reload'
capture "$E/graceful-reload.txt" bash -c 'timeout 15s docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t && timeout 15s docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -s reload' || fail 'gated graceful reload'
# Readiness retries are bounded; never assume signal delivery means applied config.
CHANGED=0
for (( attempt=0; attempt<20; attempt++ )); do
  snapshot "$E/process-after-reload.json"
  if python3 - <<'PY'
import json
a=json.load(open('docs/evidence/process-before-reload.json'))
b=json.load(open('docs/evidence/process-after-reload.json'))
raise SystemExit(0 if len(b['workers'])==2 and not (set(a['workers']) & set(b['workers'])) else 1)
PY
  then CHANGED=1; break; fi
  sleep 0.2
done
(( CHANGED == 1 )) || fail 'new worker generation not observed'
http_check final
capture "$E/final-configuration-dump.txt" nx nginx -T || fail 'final configuration dump'
grep -Fq 'proxy_pass http://localhost:8080;' "$E/final-configuration-dump.txt" || fail 'dump lacks corrected line'
cmp -s nginx/app.conf "$R/valid-app.conf" || fail 'active file changed'
dc logs --no-color --since "$START" nginx 2>&1 | sed 's/[[:space:]]\+$//' > "$E/nginx-reload-logs.txt"
grep -q 'reconfiguring' "$E/nginx-reload-logs.txt" || fail 'master reload log absent'
grep -q 'start worker process' "$E/nginx-reload-logs.txt" || fail 'worker startup logs absent'
if grep -Eq '\[(emerg|alert)\]' "$E/nginx-reload-logs.txt"; then fail 'live master logged critical error'; fi
export INVALID_RC GATE_RC
python3 - <<'PY'
import json,os
from pathlib import Path
e=Path('docs/evidence')
before=json.loads((e/'process-before-reload.json').read_text()); after=json.loads((e/'process-after-reload.json').read_text())
keys=['container_id','container_started_at','host_master_pid','master_pid','master_start_ticks','master_start_utc','backend_id','backend_started_at','backend_host_pid']
checks={k:before[k]==after[k] for k in keys}
checks['new_workers']=len(after['workers'])==2 and not bool(set(before['workers']) & set(after['workers']))
checks['services_running']=after['running'] and after['backend_running']
assert all(checks.values()),checks
json.dump(dict(before=before,after=after,checks=checks,invalid_test_exit=int(os.environ['INVALID_RC']),negative_gate_exit=int(os.environ['GATE_RC']),negative_reload_invocations=0,corrected_test_exit=0,reload_exit=0,host_port=int(os.environ['PORT'])),open(e/'reload-process-verification.json','w'),indent=2)
PY
pass 'corrected configuration validates (exit 0); actual gated nginx -s reload succeeds (exit 0)'
pass 'new worker generation; master PID/start time/container identity unchanged; backend unchanged'
pass 'final HTTP 200; backend origin and Host forwarding; nginx -T confirms corrected disk configuration; no live-master parser error'
printf 'OVERALL: PASS\n' | tee -a "$E/verification-summary.txt"
