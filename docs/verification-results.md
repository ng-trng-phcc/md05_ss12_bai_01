# Kết quả kiểm chứng

Nguồn: lần chạy thật của `scripts/verify-nginx-recovery.sh` trong rootless daemon, 27-12-2026 (+07:00). Tóm tắt không phải kết quả hard-code trong script; script assert các response/process/diff và tự ghi kết quả.

| Hạng mục | Lỗi gốc | Đã sửa | Bằng chứng quan sát |
|---|---:|---:|---|
| Semicolon `proxy_pass` | Thiếu | Có đúng một `;` được thêm | `semicolon-fix.diff`; source `docs/legacy/app.conf`, `nginx/app.conf` |
| Nginx config test | Fail | Pass | `invalid-configuration-test.txt` exit 1; `corrected-configuration-test.txt` exit 0 |
| Lỗi syntax thực | invalid argument count proxy_pass, line 7 | — | Raw stderr/stdout candidate thực tại `invalid-configuration-test.txt` |
| Kiểm tra trước reload | `&&` short-circuit, reload invocation 0 | Cổng mở sau test 0 | `negative-reload-gate.txt`; `graceful-reload.txt` |
| Nginx còn phục vụ | Master/worker cũ tiếp tục; HTTP 200 | HTTP 200 tiếp tục | `failed-validation-service-status.txt`, `failed-validation-http-response.txt` |
| Service/backend identity | Không restart service/backend | Same container/master; worker generation mới | `reload-process-verification.json`, `nginx-stop-start-backend-continuity.json` |
| Reverse proxy | — | HTTP 200, upstream marker, Host `example.com` | `baseline-http-response.txt`, `final-http-response.txt`, `internal-http-verification.txt` |
| Config sau reload | — | `nginx -T` chứa corrected line; Nginx logs reconfigure | `final-configuration-dump.txt`, `nginx-reload-logs.txt` |

| Đầu ra tự động | Trạng thái thật |
|---|---|
| Candidate `nginx -t` | exit 1; `invalid number of arguments in "proxy_pass" directive` tại `/lab/legacy/app.conf:7` |
| Negative validation gate | exit 1; bộ đếm reload action `0` |
| Corrected active `nginx -t` | exit 0; `syntax is ok`, `test is successful` |
| Gated reload | exit 0; log SIGHUP/reconfiguring và worker generation mới |
| HTTP sau failed validation / sau reload | `200`, marker `X-Upstream-App: rikkei-ss12-bai01-backend` |
| Compose project/Nginx/backend ID | `rikkei-ss12-bai01` / `c80e35352b82`… / `0cbfd592104d`… (giá trị đầy đủ trong JSON) |
| Nginx master trong netns / host PID | `1` / `280662`, giữ nguyên giữa hai snapshot reload |
| Worker generation | Worker PID được đo thật trước/sau mỗi lần trong JSON; generation mới không trùng worker cũ |
| Backend identity khi riêng Nginx stop/start | container ID, StartedAt và PID `209266` giống nhau; direct IPv6 HTTP `200` |

Kết quả runtime: `OVERALL: PASS`; `nginx -v`: `nginx version: nginx/1.30.9`; host port 18091; invalid test rc 1; negative gate rc 1; corrected validation rc 0; signal reload rc 0; reload action không được gọi ở negative test. Container ID/master PID 1 trên netns/PID host 280662/start tick 3010498 giữ nguyên trước/sau reload. Worker IDs thực tế trước/sau và timestamp đầy đủ nằm trong `reload-process-verification.json`. Backend container và PID host giữ nguyên. Thêm một lần stop/start Nginx-only: backend ID, start time, host PID 209266 không đổi và backend trả HTTP trực tiếp khi Nginx dừng. HTTP status cuối 200 và upstream JSON `rikkei-ss12-bai01-backend`, port 8080, Host example.com.

Host port forwarding dianalisis via inspect container (loopback). Test backend direct IPv4/IPv6 port 8080 dan Nginx internal port 80. Compose project label yang di-inspect adalah `rikkei-ss12-bai01`; bridge network unik tidak shared dengan SS11. Mount candidate berada di luar `/etc/nginx/nginx.conf` include aktif dan file valid read-only tidak pernah diganti.

**Referensi, bukan eksekusi di host:** systemd/Ubuntu `nginx -t`, `systemctl reload/start/restart/status`, `journalctl`; physical openSUSE host tidak disentuh. **Tidak dilakukan:** optional cold-start failure/recovery terpisah, Nginx package test pada Ubuntu, public domain request, host service restart. Tidak ada cold-start screenshot.

Screenshot merupakan PNG dari compositor Hyprland/Kitty bila manifest tersedia; setiap capture harus OCR/check SHA-256 di `homework/session_12/exercise_01/`. Screenshot proof bukan substitute untuk log runtime yang bisa dibaca mesin.
