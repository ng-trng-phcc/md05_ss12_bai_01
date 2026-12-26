# Báo cáo khắc phục syntax Nginx

## Chẩn đoán

File được cấp:

```nginx
server {
    listen 80;
    server_name example.com;

    location / {
        proxy_pass http://localhost:8080
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
    }
}
```

Line 6 thiếu dấu `;`. Directive `proxy_pass` đơn giản cần kết thúc bằng dấu này. Vì không có dấu kết thúc, parser xử lý `proxy_set_header` tiếp theo như một token của `proxy_pass`; số argument không hợp lệ. Nginx 1.30.9 chỉ line 7 là vị trí nhận ra sai số argument. Không sửa Host header làm root cause.

Đề bài cung cấp diagnostic sau; đây là **chuỗi trong assignment**, không phải output thực thi:

```text
nginx: [emerg] unexpected "proxy_set_header" in /etc/nginx/sites-enabled/app.conf:7
```

Diagnostic thật trong candidate độc lập đã capture tại `docs/evidence/invalid-configuration-test.txt`:

```text
nginx: [emerg] invalid number of arguments in "proxy_pass" directive in /lab/legacy/app.conf:7
nginx: configuration file /lab/candidate-nginx.conf test failed
exit_code=1
```

Điểm line `7` là downstream parser location; root cause vẫn là delimiter bị thiếu tại line `6`.

## Sửa tối thiểu

```diff
-        proxy_pass http://localhost:8080
+        proxy_pass http://localhost:8080;
         proxy_set_header Host $host;
```

Không sửa thêm cấu trúc proxy. Bản Docker ở `nginx/app.conf`; bản Ubuntu reference ở `nginx/sites-available/app.conf`. Nginx Docker image include `/etc/nginx/conf.d/*.conf`; package Ubuntu điển hình include `sites-enabled/*` từ `/etc/nginx/nginx.conf`, dùng symlink `sites-available/app.conf` → `sites-enabled/app.conf`.

## Quy trình an toàn

Production Ubuntu:

```bash
sudo nginx -t && sudo systemctl reload nginx
```

Lab Docker:

```bash
docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -t \
&& docker compose -p rikkei-ss12-bai01 exec -T nginx nginx -s reload
```

Negative gate chạy candidate lỗi trước `&&`; reload action đã instrument để đếm lời gọi. Kết quả thực `validation_exit_code=1`, `reload_invocations=0`. Active file mounted valid readonly liên tục, master/container/worker cũ chạy, service sau negative gate trả HTTP 200 từ backend.

Sau fix, `nginx -t` trả 0 (`syntax is ok`, `test is successful`). Lệnh reload thật trả 0; log Nginx ghi `signal 1 (SIGHUP) received`, `reconfiguring`, worker generation mới và worker cũ graceful shutdown. PID worker quan sát được nằm trong `reload-process-verification.json` và đổi theo mỗi lần chạy. Master vẫn giữ PID/container ID/start ticks cũ. Response cuối `HTTP/1.1 200 OK`, `X-Upstream-App: rikkei-ss12-bai01-backend`, JSON `host=example.com`.

## Tách bạch cold start và graceful reload

Candidate hỏng chỉ được **test** trong khi service tốt chạy. Không gửi candidate lỗi cho master, không thay file active, không thử cold-start, không giả định failed reload đã làm service crash. Về mặt semantics, service đã stop sẽ không được `reload` khởi chạy; syntax lỗi làm cold start thất bại. Restart dừng service trước khi start lại, nên config mới lỗi tại start có thể để lại outage. Đây là production scenario được giải thích dựa tài liệu upstream, không phải sự cố đã gây trên host.
