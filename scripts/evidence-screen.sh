#!/usr/bin/env bash
# Real terminal views. Stored results are explicitly labelled, never simulated.
set -Eeuo pipefail
cd "$(dirname "$0")/.."
export DOCKER_HOST=${DOCKER_HOST:-unix:///run/user/$(id -u)/docker.sock}
E=docs/evidence
printf 'RIKKEI DEVOPS | MODULE 05 | SESSION 12 | EXERCISE 01\n'
printf 'Nginx syntax troubleshooting | isolated rootless Docker | port 18091\n\n'
case ${1:?section required} in
01)
  printf '$ nl -ba docs/legacy/app.conf\n'; nl -ba docs/legacy/app.conf
  printf '\nActual recorded Nginx diagnostic (NOT the supplied assignment message):\n'
  cat "$E/invalid-configuration-test.txt";;
02)
  printf '$ docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t -c /lab/candidate-nginx.conf\n'
  rc=0
  docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t -c /lab/candidate-nginx.conf 2>&1 || rc=$?
  printf '\nActual exit_code=%s (expected nonzero parser rejection)\n' "$rc"
  [[ $rc == 1 ]];;
03)
  printf 'Actual source diff: missing delimiter at legacy line 6; parser detects it at line 7.\n\n'
  printf '$ diff -u docs/legacy/app.conf nginx/app.conf\n'
  diff -u docs/legacy/app.conf nginx/app.conf || [[ $? == 1 ]]
  printf '\nproxy_set_header Host $host; is already valid. The fix is ONE semicolon.\n';;
04)
  printf '$ nl -ba nginx/app.conf (corrected live laboratory source)\n'
  nl -ba nginx/app.conf
  printf '\nUbuntu reference: nginx/sites-available/app.conf\n';;
05)
  printf '$ docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t\n'
  rc=0; docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t 2>&1 || rc=$?
  printf '\nActual exit_code=%s\n' "$rc"; [[ $rc == 0 ]];;
06)
  printf 'Recorded controlled experiment: invalid candidate test && reload_action negative\n'
  cat "$E/negative-reload-gate.txt"
  printf '\nActual HTTP response after the failed validation:\n'
  cat "$E/failed-validation-http-response.txt"
  printf '\nThe active on-disk configuration was NEVER replaced or restarted.\n';;
07)
  printf 'Recorded actual command: nginx -t && nginx -s reload (inside scoped Compose)\n'
  cat "$E/graceful-reload.txt"
  printf '\nActual master/worker log excerpts:\n'
  grep -E '(SIGHUP|reconfiguring|start worker process|gracefully shutting)' "$E/nginx-reload-logs.txt";;
08)
  printf '$ python3: compare recorded process identities across graceful reload\n'
  python3 - <<'PY'
import json
j=json.load(open('docs/evidence/reload-process-verification.json'))
for k in ['container_id','host_master_pid','master_pid','master_start_ticks','master_start_utc','workers','backend_host_pid']:
    print(f"{k}:\n  before: {j['before'][k]}\n  after:  {j['after'][k]}")
print('\nAssertions from genuine runtime checks:')
for k,v in j['checks'].items(): print(f'  {k}: {v}')
PY
  ;;
09)
  printf "$ curl --noproxy '*' --max-time 5 -i -H 'Host: example.com' http://127.0.0.1:18091/\n"
  curl --noproxy '*' --connect-timeout 2 --max-time 5 -sS -i -H 'Host: example.com' http://127.0.0.1:18091/
  printf '\nRequest went to 127.0.0.1, NOT the public example.com website.\n';;
10)
  printf '$ cat docs/evidence/verification-summary.txt (actual script run)\n\n'
  cat "$E/verification-summary.txt"
  printf '\n$ sha256sum nginx/app.conf nginx/sites-available/app.conf\n'
  sha256sum nginx/app.conf nginx/sites-available/app.conf;;
*) exit 2;;
esac
