# Báo cáo khôi phục dịch vụ — Session 12 Exercise 01

## Phạm vi

Một Compose project rootless cô lập, Nginx 1.30.9, backend Node.js 22, cổng loopback 18091. Thay đổi và tiến trình thực thi thuộc `rikkei-ss12-bai01`; không đụng Nginx host, firewall, production, DB, monitoring, VM, container SS11 hoặc workspace trước.

## Baseline

Digest hai image được đọc từ local image inspect trên host. Lần xác minh cuối có master Nginx PID container `1`, PID host `280662`, worker `7,8`; thời điểm start và container ID ghi trong JSON. Backend ID `0cbfd592104d28ad8a405de5c61504a64248a55095e309eaf896c6674b3a452f`, PID host `209266`. Nginx phục vụ cổng 80 trong network namespace dùng chung; Node bind `localhost:8080` qua cả `127.0.0.1` và `::1`. Host chỉ publish HTTP lên `127.0.0.1:18091`.

Curl thực với `Host: example.com` trả HTTP 200 và marker backend; JSON cho biết port 8080 và Host đã forward. Request đi tới URL loopback, không tới public example.com. Host khác nhận 421 từ default server.

## Phase A — Lỗi cố ý, độc lập

File sai gốc được giữ tại `docs/legacy/app.conf`. Lệnh thật `nginx -t -c /lab/candidate-nginx.conf` nạp full main context riêng, include file legacy readonly. Nginx 1.30.9 báo `invalid number of arguments in "proxy_pass" directive` ở line 7, exit 1. Output gốc được capture trong `invalid-configuration-test.txt`, không phải chẩn đoán tự bịa.

Script chạy gate `invalid-test && reload_action negative`: test exit 1 nên vế reload không chạy, bộ đếm lời gọi reload bằng 0. Config active vẫn hợp lệ và không sửa; HTTP sau failed validation vẫn 200, master/worker/container/backend giữ identity; ghi tại `failed-validation-service-status.txt`.

## Phase B — Fix

Diff giữa source gốc và config đã sửa cho thấy đúng một ký tự `;` thêm sau `proxy_pass http://localhost:8080`. Không chỉnh `proxy_set_header Host $host;`. Bản native Ubuntu giống byte-for-byte. Test thật trong Nginx active trả exit 0; stdout/stderr nguyên bản trong `corrected-configuration-test.txt`.

## Phase C — Reload gracieux

Lệnh reload thật `nginx -s reload` chạy qua Compose sau `nginx -t`; không restart container. Master ID/PID/start ticks và backend container/process giữ nguyên; worker generation mới thay worker cũ. Log Nginx ghi nhận SIGHUP, reconfigure, khởi worker mới và shutdown graceful worker cũ. HTTP cuối 200, response marker/JSON backend được kiểm; `nginx -T` xác nhận source đã sửa nằm trong config active. JSON đầy đủ trước/sau ở `docs/evidence/reload-process-verification.json`.

## Lệnh native Ubuntu — tham khảo, chưa thực thi

```bash
sudo nginx -t
sudo nginx -t && sudo systemctl reload nginx
sudo nginx -t && sudo systemctl start nginx
sudo nginx -t && sudo systemctl restart nginx
sudo systemctl status nginx --no-pager
sudo journalctl -u nginx -n 100 --no-pager
```

Đây là **tham khảo chưa chạy**: thực nghiệm xác minh bằng Docker rootless trên openSUSE, không phải Ubuntu/systemd host. Ưu tiên reload khi Nginx đang chạy: worker mới nạp config trong khi worker hiện tại vẫn phục vụ request. Nginx đã dừng cần `start` (reload không khởi chạy daemon). Chỉ restart nếu thật sự cần chu kỳ dừng/chạy đầy đủ; nếu config sai lúc start sau stop, outage có thể kéo dài. Config sai ngăn cold start khác với HUP bị từ chối khi master cũ còn sống.

## Límites y cautela

Không thực hiện cold-start test tùy chọn, không gây downtime service vật lý. Config sai chỉ đưa vào `nginx -t -c`, tuyệt đối không `nginx -s reload`. Docker logs/PID là giá trị lần chạy được ghi nhận và thay đổi nếu chạy lại. Không publish image layers; source backend Dockerfile và Compose được publish. Giữ lab đến khi capture và publish xong; sau đó có thể chạy `docker compose -p rikkei-ss12-bai01 down` để dừng riêng resource project này.
