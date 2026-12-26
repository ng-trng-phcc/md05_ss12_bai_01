# Evidence index and integrity

All Nginx diagnostics, HTTP bodies, exit codes and process IDs here were generated from actual commands against the project-scoped rootless Docker lab. `invalid-configuration-test.txt` preserves Nginx diagnostic text plus the recorder's exit-status footer. HTTP/log evidence normalizes carriage-return line endings and trims transport/render trailing spaces without changing response/log messages. `assignment-provided-diagnostic.txt` is explicitly only the text supplied by the assignment and is **not** observed execution. The host-service commands were not run.

| File | Observation |
|---|---|
| `baseline-configuration-test.txt` | Active valid config test, stdout/stderr and exit code |
| `baseline-http-response.txt` | Actual loopback HTTP baseline, including response headers/backend JSON |
| `invalid-configuration-test.txt` | Actual Nginx 1.30.9 parser rejection; candidate test returned 1 |
| `negative-reload-gate.txt` | Actual failing candidate test, gate exit and zero reload-action invocations |
| `failed-validation-http-response.txt` | Actual response from the still-running master after failed validation |
| `failed-validation-service-status.txt` | Gate evidence, process identity and post-failure HTTP response |
| `corrected-configuration-test.txt` | Actual active config `nginx -t` success and exit code |
| `graceful-reload.txt` | Actual successful gated validation and `nginx -s reload` exit |
| `reload-process-verification.json` | Container/master start identity, old/new workers, backend identity, checks, exits |
| `final-http-response.txt` | Actual post-reload upstream HTTP 200 response and backend marker |
| `nginx-reload-logs.txt` | Actual Nginx log stream for SIGHUP/reconfigure/new workers/drain |
| `final-configuration-dump.txt` | `nginx -T` output confirming loaded corrected directive |
| `nginx-stop-start-backend-continuity.json` | Backend ID/start-time/PID unchanged across scoped Nginx stop/start |
| `verification-summary.txt` | Timestamped, script-derived final mandatory checks |

Screenshots are actual Kitty terminal-window captures. One file per capture is SHA-256 manifested by `homework/session_12/exercise_01/screenshots.sha256`; each OCR transcript is retained in `screenshot-ocr/` for readability/content checks. Screenshots are supplementary; the raw outputs/JSON above provide machine-readable observations.
