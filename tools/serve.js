// Раздаёт собранную игру в локальную сеть, чтобы открыть её с телефона:  node tools/serve.js [порт] [адрес]
// Отдаёт только dist/web и только на чтение. Без адреса слушает сетевой адрес компьютера.
const http = require('http'), fs = require('fs'), path = require('path'), os = require('os');
const ROOT = path.resolve(__dirname, '..', 'dist', 'web');
const PORT = Number(process.argv[2]) || 8090;
const lan = Object.values(os.networkInterfaces()).flat().find(a => a.family === 'IPv4' && !a.internal && !a.address.startsWith('169.254'));
const HOST = process.argv[3] || (lan ? lan.address : '127.0.0.1');
const MIME = { '.html': 'text/html; charset=utf-8', '.js': 'application/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.png': 'image/png', '.webp': 'image/webp', '.ogg': 'audio/ogg', '.css': 'text/css' };
http.createServer((req, res) => {
  let url;
  try { url = decodeURIComponent(req.url.split('?')[0]); } catch { res.writeHead(400); res.end(); return; }
  const file = path.resolve(path.join(ROOT, url === '/' ? 'index.html' : url));
  if ((req.method !== 'GET' && req.method !== 'HEAD') || !file.startsWith(ROOT + path.sep) || !fs.existsSync(file) || !fs.statSync(file).isFile()) { res.writeHead(404); res.end(); return; }
  if (url === '/') console.log(new Date().toLocaleTimeString('ru'), 'открыли с', req.socket.remoteAddress);
  // без кеша: после новой сборки телефон сразу видит свежую версию
  res.writeHead(200, { 'Content-Type': MIME[path.extname(file)] || 'application/octet-stream', 'Content-Length': fs.statSync(file).size, 'Cache-Control': 'no-store' });
  if (req.method === 'HEAD') res.end(); else fs.createReadStream(file).pipe(res);
}).listen(PORT, HOST, () => console.log(`http://${HOST}:${PORT}/`));
