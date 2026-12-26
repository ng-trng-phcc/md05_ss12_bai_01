# Ghi chú nghiên cứu — Nginx syntax và runtime control

Nguồn chính hãng đã tham khảo trực tiếp ngày 27-12-2026:

1. [NGINX Beginner’s Guide](https://nginx.org/en/docs/beginners_guide.html)
2. [NGINX command-line switches](https://nginx.org/en/docs/switches.html)
3. [Controlling nginx](https://nginx.org/en/docs/control.html)
4. [ngx_http_proxy_module](https://nginx.org/en/docs/http/ngx_http_proxy_module.html)
5. [F5 NGINX runtime process control](https://docs.nginx.com/nginx/admin-guide/basic-functionality/runtime-control/)
6. [systemctl manual](https://www.freedesktop.org/software/systemd/man/latest/systemctl.html)

## Directive và parse

NGINX cấu hình bằng directives simple và block. Simple directive gồm tên/parameters; kết thúc bằng dấu chấm phẩy. Block directive mở `{ ... }`; context đặt ra phạm vi directive con. `proxy_pass URL;` thuộc `location`/một số context liên quan. `proxy_set_header field value;` cũng phải có terminator; hai dòng header đã đúng ở cấu hình đề bài.

Nếu xoá `;` ở `proxy_pass`, xuống dòng không tự hoàn tất directive. Parser thấy tên/argument của directive sau như một token bổ sung trong directive trước; khi kiểm tra số tham số, phiên bản có thể nêu `invalid number of arguments in "proxy_pass" directive` ở line 7. Bản 1.30.9 thực tế này chỉ đúng source root cause dù location parser report nằm ở `proxy_set_header` sau đó.

## `nginx -t`, `-T`, `-c`

- `nginx -t`: kiểm tra syntax và cố mở file được tham chiếu. Exit 0 là test candidate tốt; nonzero phải block deployment.
- `nginx -T`: làm `-t`, đồng thời dump cấu hình expand ra stdout. Không công khai dump chứa credential.
- `nginx -c file`: chọn alternate main config; file cần đúng context top-level, include và đường dẫn thật. Bài tạo `/lab/candidate-nginx.conf` với `events`/`http`, include `/lab/legacy/app.conf` ở bên trong HTTP. Lệnh test chạy trong container để `localhost:8080` có đúng ý nghĩa network namespace.
- `-q` giảm thông báo không lỗi; lab không dùng để giữ diagnostic rõ. Candidate output và exit được lưu nguyên gốc riêng với dòng `exit_code=` thêm bởi capture script.

## HUP/reload và master-workers

Nginx có master process đọc/evaluate config và điều phối một hoặc nhiều worker phục vụ request. `nginx -s reload` gửi signal reload (HUP) tới master PID theo PID file. Khi thay đổi hợp lệ và mở được log/listen/socket/resource, master tạo generation worker mới, yêu cầu workers cũ shutdown graceful; request đang hoạt động được xử lý hết. Master tiếp tục tồn tại. Nếu master không chấp nhận config/không thể áp dụng resource, rollback về config/process cũ; failed HUP bình thường không giống fast shutdown/crash.

Restart hệ thống/systemd khác ở chỗ `systemctl restart` thực thi stop rồi start. Khi service đang stopped, reload không hồi sinh process. Config lỗi tại lần start cold sẽ làm daemon không start và systemd job thất bại. Thứ tự an toàn cho thay đổi là test thành công rồi mới reload; nếu inactive thì test rồi start. `systemctl reload` phụ thuộc unit có hỗ trợ reload; `restart` có ý nghĩa stop-and-start, không phải reload êm.

## Compose topology và provenance

Backend là namespace anchor. Cả backend và Nginx cùng loopback interface vì `network_mode: service:backend`, giữ nguyên `http://localhost:8080`; Node bind đồng thời IPv4/IPv6 loopback. Nginx stop/start giữ backend container và anchor không restart. Backend là container duy nhất attach vào unique project bridge và publish `127.0.0.1:18091:80`; Nginx sử dụng namespace chung để nhận port 80. Không host network/privileged. Project `rikkei-ss12-bai01` không join networks/services SS11.

Images pinned: `nginx:1.30.9-alpine@sha256:83cc137be6094da4a311e2882a048eb15d463ff06250f4c05dd611d27468bdce`; `node:22-alpine@sha256:83d923b3c7447fd998cbada9d918d67f64efc7375a104f4ce681f0e8cd496400`.
