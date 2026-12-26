// Educational fixture, reduced from the committed SS11/02 HTTP/header pattern.
// No business data, dependencies, credentials, header reflection beyond allowlist.
import http from 'node:http';

function handler(req, res) {
  const body = JSON.stringify({
    service: 'rikkei-ss12-bai01-backend',
    status: 'ok',
    port: req.socket.localPort,
    method: req.method,
    path: req.url,
    host: req.headers.host ?? null,
    realIp: req.headers['x-real-ip'] ?? null,
    peer: req.socket.remoteAddress,
  }, null, 2) + '\n';
  res.writeHead(200, {
    'Content-Type': 'application/json; charset=utf-8',
    'Content-Length': Buffer.byteLength(body),
    'X-Upstream-App': 'rikkei-ss12-bai01-backend',
  });
  res.end(body);
}

// Both loopback families are supported; preserve proxy_pass localhost verbatim.
for (const host of ['127.0.0.1', '::1']) {
  const server = http.createServer(handler);
  server.on('error', (err) => { console.error(err.message); process.exit(1); });
  server.listen({ host, port: 8080, ipv6Only: host === '::1' }, () => {
    console.log(`SS12 fixture listening on [${host}]:8080`);
  });
}
