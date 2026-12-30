// A hidden Chrome and a small web server, shared by the scripts in this folder.
import http from 'node:http'; import fs from 'node:fs'; import path from 'node:path'; import { spawn } from 'node:child_process'; import os from 'node:os';
export async function open(dir) {
  const T = { '.js': 'text/javascript', '.bin': 'application/octet-stream', '.html': 'text/html', '.svg': 'image/svg+xml', '.png': 'image/png', '.webp': 'image/webp', '.woff2': 'font/woff2', '.json': 'application/json' };
  const srv = http.createServer((q, r) => { let p = path.join(dir, path.normalize(decodeURIComponent(q.url.split('?')[0]))); if (p.endsWith('/')) p += 'index.html'; fs.readFile(p, (e, b) => { r.writeHead(e ? 404 : 200, { 'content-type': T[path.extname(p)] || 'text/plain' }); r.end(b || ''); }); }).listen(0, '127.0.0.1');
  await new Promise(r => srv.on('listening', r));
  const prof = fs.mkdtempSync(path.join(os.tmpdir(), 'shot-'));
  const ch = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--remote-debugging-port=0', `--user-data-dir=${prof}`, '--no-first-run', '--hide-scrollbars', '--force-color-profile=srgb', 'about:blank'], { stdio: ['ignore', 'ignore', 'pipe'] });
  const quit = c => { ws.onclose = null; ch.kill(); srv.close(); srv.closeAllConnections(); ch.on('exit', () => { fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); process.exit(c); }); };
  const base = await new Promise((ok, no) => { let s = ''; ch.stderr.on('data', d => { s += d; const m = s.match(/ws:\/\/([^/]+)\//); if (m) ok(m[1]); }); setTimeout(no, 20000, 'no chrome'); });
  const tab = (await (await fetch(`http://${base}/json/list`)).json()).find(t => t.type === 'page');
  const ws = new WebSocket(tab.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let id = 0; const wait = new Map(), errs = [];
  ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) { wait.get(d.id)(d); wait.delete(d.id); } else if (d.method === 'Runtime.exceptionThrown') errs.push(d.params.exceptionDetails.exception?.description || d.params.exceptionDetails.text); };
  ws.onclose = () => { console.error('STOPPED: Chrome closed'); srv.closeAllConnections(); srv.close(); fs.rmSync(prof, { recursive: true, force: true, maxRetries: 5 }); process.exit(1); };
  const send = (method, params = {}) => new Promise((ok, no) => { const n = ++id; wait.set(n, d => d.error ? no(new Error(method + ' ' + d.error.message)) : ok(d.result)); ws.send(JSON.stringify({ id: n, method, params })); });
  const run = async x => { const r = await send('Runtime.evaluate', { expression: x, awaitPromise: true, returnByValue: true }); if (r.exceptionDetails) throw new Error(r.exceptionDetails.exception?.description || r.exceptionDetails.text); return r.result.value; };
  const nap = ms => new Promise(r => setTimeout(r, ms));
  await send('Page.enable'); await send('Runtime.enable');
  return { send, run, nap, errs, quit, url: `http://127.0.0.1:${srv.address().port}/`, ws,
    size: (w, h, d = 1) => send('Emulation.setDeviceMetricsOverride', { width: +w, height: +h, deviceScaleFactor: +d, mobile: false }),
    async go(u) { await send('Page.navigate', { url: u }); await nap(150); for (let i = 0; i < 100 && await run('document.readyState') !== 'complete'; i++) await nap(100); await run('document.fonts.ready.then(()=>1)'); },
    async shot(file, clip) { const s = await send('Page.captureScreenshot', { format: 'png', clip: { ...clip, scale: 1 }, captureBeyondViewport: true }); fs.writeFileSync(file, Buffer.from(s.data, 'base64')); } };
}
