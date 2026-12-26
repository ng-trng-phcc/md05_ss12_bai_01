# Provenance sumber laboratory

SS11 repository dibaca **read-only** pada branch `main`; working tree bersih di ketiga sumber yang disebut:

- `md05_ss11_bai_01`, commit `8f46631aee36ec7c104bb2fa52094df14e241aae`; memakai image/config reverse proxy untuk baseline yang terverifikasi.
- `md05_ss11_bai_02`, commit `0e890761a3bdb9a4b7d873a1f5657f78330c1971`; Node HTTP server, allowlisted forwarded Host dan loopback 8080 serta network namespace bersama.
- `md05_ss11_bai_04`, commit `ffc428395c4b27f19bbcd9a1b9ad4f7be418b56f`; image pinned Nginx 1.30.9 Alpine, image/pattern backend di Compose dan prior art graceful reload.

Implementasi SS12 hanya menggunakan pola teknis yang relevan: `server.mjs` menjadi fixture independen dengan respons HTTP/JSON deterministik dan aman, bind kedua loopback IPv4/IPv6 pada port 8080, tanpa data bisnis, persistence, module pihak ketiga atau dependency npm. Source asli SS11 tidak dicopy atau diubah. Digest OCI dibaca langsung dari Docker Engine melalui image inspect lokal: Nginx `sha256:83cc137...68bdce`; Node `sha256:83d923b...96400` (nilai penuh ada di Dockerfile/Compose).
