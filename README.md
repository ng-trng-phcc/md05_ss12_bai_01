# Session 12 — Exercise 01: tìm và sửa lỗi cú pháp Nginx

**Workspace** `md05_ss12_bai_01` · **Rikkei DevOps / Module 05** · **môi trường:** openSUSE, Docker Engine rootless, Compose project `rikkei-ss12-bai01`.

## Kết luận ngắn

- **Dòng sai:** `proxy_pass http://localhost:8080` trong `docs/legacy/app.conf` (dòng 6); thiếu dấu `;` kết thúc directive.
- Nginx đọc token trên dòng kế tiếp như phần còn lại của directive chưa kết thúc. Bản Nginx 1.30.9 thực tế báo `invalid number of arguments in "proxy_pass" directive` tại `/lab/legacy/app.conf:7`, nơi `proxy_set_header` bắt đầu. Đó là **vị trí phát hiện**, không phải chỗ cần sửa. Thông báo `[emerg] unexpected "proxy_set_header" ...:7` được đề bài cung cấp được lưu riêng bên dưới, không được giả làm log của lần chạy.
- **Dòng đúng chính xác:** `proxy_pass http://localhost:8080;` — chỉ thêm một dấu chấm phẩy. `proxy_set_header Host $host;` vốn đã hợp lệ.
- Kiểm tra cấu hình: `sudo nginx -t`.
- Reload dịch vụ đang chạy sau khi kiểm tra thành công: `sudo nginx -t && sudo systemctl reload nginx`.
- Khởi động lại dịch vụ đã dừng: `sudo nginx -t && sudo systemctl start nginx`. Chỉ dùng `sudo nginx -t && sudo systemctl restart nginx` khi thật sự cần chu kỳ dừng/chạy mới hoàn toàn.
- Không mặc định restart: graceful reload áp dụng cấu hình đã kiểm tra, giữ master, tạo worker mới rồi cho worker cũ thoát êm; restart chủ động dừng dịch vụ và tăng rủi ro gián đoạn.

## Chạy phòng lab

Cần Docker Compose v2, Docker Engine đang chạy ở chế độ rootless, `curl`, `jq`, `python3`, `flock` và `timeout`. Mặc định daemon socket là `unix:///run/user/$(id -u)/docker.sock`; đặt `DOCKER_HOST` nếu máy đã cấp socket rootless khác.

```bash
docker compose -p rikkei-ss12-bai01 up -d --build --wait
curl --noproxy '*' -i -H 'Host: example.com' http://127.0.0.1:18091/
./scripts/verify-nginx-recovery.sh
```

Port host `18091` chỉ publish trên `127.0.0.1`; không gọi public website `example.com`. Nếu port đã bận, chạy `PROXY_HOST_PORT=18092 docker compose -p rikkei-ss12-bai01 up -d --build --wait` và truyền `PROXY_HOST_PORT=18092` cho script. Backend Node.js lắng nghe `127.0.0.1:8080` và `[::1]:8080`; Nginx giữ nguyên `localhost:8080`. Hai service chia sẻ **network namespace của backend** (`network_mode: service:backend`); chỉ backend được gắn một unique bridge network của lab và publish port HTTP loopback. Nginx có thể được stop/start riêng mà namespace/backend không cần restart. Không dùng host networking, privileged mode hay cấu hình firewall.

Docker Nginx đọc `nginx/app.conf` từ `/etc/nginx/conf.d/app.conf`. File ứng dụng mẫu Ubuntu gốc là `nginx/sites-available/app.conf`; trên máy Ubuntu đích triển khai nó thành `/etc/nginx/sites-available/app.conf` và kích hoạt symlink `/etc/nginx/sites-enabled/app.conf` (nếu distro đã cấu hình `include /etc/nginx/sites-enabled/*;`). Không mount đường dẫn Ubuntu này vào image Docker.

Ứng dụng backend là fixture HTTP học tập, **không** chứa nghiệp vụ/database. Response có dấu `X-Upstream-App: rikkei-ss12-bai01-backend` cùng JSON echo an toàn của `Host` đã forward. `default_server` trả 421 cho host sai; các kiểm tra xác nhận `Host: example.com` chọn đúng server block.

## Kết quả thực thi có thể kiểm tra lại

`./scripts/verify-nginx-recovery.sh` thực sự chạy baseline, candidate hỏng tách rời, negative short-circuit `&&`, xác nhận dịch vụ cũ vẫn trả HTTP, stop/start riêng Nginx để kiểm tra backend namespace-anchor không restart, kiểm tra cấu hình đã sửa, gửi `nginx -s reload` thật, so master/worker/container/backend ID và kiểm tra HTTP cuối. Negative test **không** thay active file và không reload cấu hình lỗi.

Các giá trị đã ghi từ lần xác minh cuối: Nginx `1.30.9`; host port `18091`; candidate lỗi exit `1`, gate exit `1`, reload call sau gate bằng `0`; corrected `nginx -t` exit `0`; reload thật exit `0`. Master Nginx PID trong container `1`, host PID `280662`, start ticks `3010498` và container ID `c80e35352b82ed03f16e50f36c7c84ebc7d4b5af3e0f617ad57eb3bba38bf945` không đổi. Worker PIDs trước/sau và backend container ID/PID được lưu dưới dạng quan sát thực tế trong `docs/evidence/reload-process-verification.json`; backend host PID giữ nguyên `209266`. Script còn dừng/khởi động riêng Nginx và xác nhận ID/start time/backend trực tiếp không đổi (`nginx-stop-start-backend-continuity.json`). Phản hồi cuối là HTTP 200, service backend đúng và JSON nhận `host: example.com`. PID/time của từng lần chạy không phải hằng số.

Kiểm tra negative dùng full configuration `/lab/candidate-nginx.conf` nạp **chỉ** file gốc qua `nginx -t -c ...`; mặc định chạy Compose exec trong namespace Nginx nên có `localhost` như lab. Lần kiểm tra này thực sự phát hiện directive `proxy_pass` sai argument count ở line 7. Điểm quan trọng: parser có thể gắn vị trí tới directive kế tiếp.

Lệnh Docker tương đương kiểm tra trước reload:

```bash
docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t \
&& docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -s reload
```

`nginx -T` làm cùng bài test và **in cấu hình đã expand** ra stdout; cẩn thận khi cấu hình có secrets. `-t` parse và thử mở tài nguyên được tham chiếu. File candidates nằm ngoài active include chain; cấu hình lỗi không hề được reload vào master đang phục vụ. Điều đó chứng minh safe deployment gate, không được diễn giải là một thử nghiệm reload lỗi trên production.

## Start, restart và reload khác nhau thế nào?

- Nếu Nginx **đang chạy**, HUP / `nginx -s reload` kiểm tra lại cấu hình, mở tài nguyên cần thiết, khởi worker mới và cho worker cũ drain; nếu Nginx từ chối cấu hình khi xử lý HUP, master rollback và tiếp tục worker/config cũ. Vì thế failed reload thông thường không có nghĩa Nginx đang chạy đã crash.
- Nếu Nginx **đã dừng**, test lỗi làm tiến trình khởi động exit nonzero; systemd sẽ báo start job lỗi. `reload` không tạo daemon từ trạng thái dừng: validate rồi `start` (hoặc `restart` chỉ khi cần).
- Restart là dừng rồi start; nếu cấu hình mới sai ở lúc start, outage có thể kéo dài cho tới khi sửa file và start thành công. Đây khác với failed graceful reload.

Lệnh sau là **tham khảo native Ubuntu, không chạy trên workstation openSUSE** trong bài lab:

```bash
sudo nginx -t
sudo nginx -t && sudo systemctl reload nginx
sudo nginx -t && sudo systemctl start nginx
sudo nginx -t && sudo systemctl restart nginx
sudo systemctl status nginx --no-pager
sudo journalctl -u nginx -n 100 --no-pager
```

Không thực hiện systemctl/system Nginx, cold-start outage hay reload service production. Không có ảnh cold-start nào được tạo.

## Source và cấu trúc evidence

Backend được rút gọn độc lập từ **pattern xử lý HTTP và allowlist header** của SS11 Exercise 02, commit đã xác minh `0e890761a3bdb9a4b7d873a1f5657f78330c1971`; không copy sản phẩm/routes hay source nghiệp vụ. Nginx image và config pattern đến từ SS11 Exercise 04 commit `ffc428395c4b27f19bbcd9a1b9ad4f7be418b56f`; dùng `nginx:1.30.9-alpine` và `node:22-alpine` theo digest đang có sẵn trên rootless host. Working trees gốc được đọc-only và không bị chỉnh sửa. Chi tiết provenance nằm ở `docs/source-provenance.md`.

- `docs/legacy/app.conf`: nguyên văn lỗi có chủ ý.
- `nginx/app.conf`: cấu hình sửa; `nginx/sites-available/app.conf`: Ubuntu reference.
- `docs/research-notes.md`, `docs/nginx-syntax-troubleshooting.md`, `docs/service-recovery-report.md`, `docs/verification-results.md`: tài liệu kỹ thuật tiếng Việt.
- `docs/evidence/`: output lệnh và JSON xác minh thật; thông báo đề bài được gắn nhãn riêng.
- `homework/session_12/exercise_01/`: mười ảnh PNG compositor/terminal cùng manifest SHA-256 khi đã capture.
- `homework/session_12/exercise_01/linux_commands.txt`: lệnh Docker đã chạy tách khỏi tham khảo Ubuntu chưa thực thi.

## Ảnh bằng chứng thực tế

PNG capture trực tiếp từ cửa sổ Kitty dành riêng qua remote-control socket local; OCR từng ảnh xác nhận nội dung, manifest SHA-256 được đặt cùng thư mục (đường dẫn tương đối từ root repository). Không đưa ứng dụng/workspace khác vào ảnh.

| # | Nội dung | Ảnh |
|---:|---|---|
| 01 | Cấu hình gốc và parser diagnostic thực | [01_original_nginx_configuration_error.png](homework/session_12/exercise_01/01_original_nginx_configuration_error.png) |
| 02 | Syntax test lỗi và exit 1 | [02_nginx_syntax_test_failed.png](homework/session_12/exercise_01/02_nginx_syntax_test_failed.png) |
| 03 | Vị trí thiếu dấu chấm phẩy | [03_missing_proxy_pass_semicolon.png](homework/session_12/exercise_01/03_missing_proxy_pass_semicolon.png) |
| 04 | Source cấu hình đã sửa | [04_corrected_nginx_configuration.png](homework/session_12/exercise_01/04_corrected_nginx_configuration.png) |
| 05 | Syntax test success | [05_nginx_syntax_test_success.png](homework/session_12/exercise_01/05_nginx_syntax_test_success.png) |
| 06 | Gate chặn reload lỗi, service cũ vẫn HTTP 200 | [06_reload_blocked_on_invalid_configuration.png](homework/session_12/exercise_01/06_reload_blocked_on_invalid_configuration.png) |
| 07 | Nginx graceful reload thực | [07_nginx_graceful_reload_success.png](homework/session_12/exercise_01/07_nginx_graceful_reload_success.png) |
| 08 | Master PID/start ticks unchanged; worker generation mới | [08_nginx_master_process_unchanged.png](homework/session_12/exercise_01/08_nginx_master_process_unchanged.png) |
| 09 | HTTP response qua reverse proxy từ backend | [09_reverse_proxy_response_recovered.png](homework/session_12/exercise_01/09_reverse_proxy_response_recovered.png) |
| 10 | Toàn bộ automated verification | [10_nginx_recovery_verification_passed.png](homework/session_12/exercise_01/10_nginx_recovery_verification_passed.png) |

Thông báo được đề cho sẵn, **không phải** output quan sát được:

```text
nginx: [emerg] unexpected "proxy_set_header" in /etc/nginx/sites-enabled/app.conf:7
```

## Dọn dẹp có phạm vi

Chỉ dừng/xóa project được giao, giữ file repo/evidence:

```bash
docker compose -p rikkei-ss12-bai01 down
```

Không chạy `docker system prune`, không xóa network/container của bài khác.
