#!/usr/bin/env bash
# Control a dedicated, visible Kitty terminal via its authenticated local socket
# and capture that terminal with Kitty itself. No terminal/UI image is composed.
set -Eeuo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
cd "$ROOT"
SOCKET=/tmp/opencode/ss12-proof.sock
OUT=$ROOT/homework/session_12/exercise_01
mkdir -p "$OUT" "$ROOT/docs/evidence/screenshot-ocr"
[[ -S $SOCKET ]] || { echo 'Dedicated Kitty evidence socket missing.' >&2; exit 1; }
capture() {
  local section=$1 file=$2 expected=$3
  # Replace the interactive prompt atomically with an actual repository command.
  kitten @ --to "unix:$SOCKET" send-key --match all ctrl+c
  kitten @ --to "unix:$SOCKET" send-text --match all "clear; ./scripts/evidence-screen.sh $section"
  kitten @ --to "unix:$SOCKET" send-key --match all Enter
  sleep 0.6
  kitten @ --to "unix:$SOCKET" screenshot --match all "$OUT/$file"
  tesseract "$OUT/$file" stdout 2>/dev/null | python3 -c 'import sys; print(sys.stdin.read().rstrip())' > "$ROOT/docs/evidence/screenshot-ocr/${file%.png}.txt"
  grep -Eqi "$expected" "$ROOT/docs/evidence/screenshot-ocr/${file%.png}.txt" || {
    echo "OCR check failed for genuine Kitty frame $file" >&2
    return 1
  }
}
capture 01 01_original_nginx_configuration_error.png 'invalid number of arguments'
capture 02 02_nginx_syntax_test_failed.png 'exit_code=1'
capture 03 03_missing_proxy_pass_semicolon.png 'ONE semicolon'
capture 04 04_corrected_nginx_configuration.png 'proxy_set_header Host'
capture 05 05_nginx_syntax_test_success.png 'test is successful'
capture 06 06_reload_blocked_on_invalid_configuration.png 'reload_invocations=0'
capture 07 07_nginx_graceful_reload_success.png 'reconfiguring'
capture 08 08_nginx_master_process_unchanged.png 'master_start_ticks'
capture 09 09_reverse_proxy_response_recovered.png '200 OK'
capture 10 10_nginx_recovery_verification_passed.png 'OVERALL: PASS'
cd "$ROOT"
sha256sum "$OUT"/*.png > "$OUT/screenshots.sha256"
sha256sum -c "$OUT/screenshots.sha256"
