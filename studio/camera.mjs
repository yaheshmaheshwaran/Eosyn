// Stops the camera part-way and photographs it: node camera.mjs <site folder> <out prefix> <width> <height> <view:eyeX:eyeY ...>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , dir, out, W, H, ...stops] = process.argv, c = await open(dir);
try {
  await c.size(W, H, 2); await c.go(c.url); for (let i = 0; i < 150 && !await c.run("!!document.getElementById('mac').filmed"); i++) await c.nap(100);
  await c.run(`document.getElementById('play').click();1`); await c.nap(300);
  for (const s of stops) {
    const [v, x, y] = s.split(':'); await c.run(v === 'still' ? `document.getElementById('mac').filmed.rest('${x}');document.getElementById('mac').classList.toggle('far','${x}'==='far');document.getElementById('mac').classList.toggle('near','${x}'==='near');1` : `document.getElementById('mac').filmed.peek('${v}'.replace('mid',''),[${x},${y}]);1`); await c.nap(700);
    const h = await c.run('document.querySelector(".stage").offsetHeight'), p = await c.send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: 0, width: +W, height: h, scale: 1 }, captureBeyondViewport: true }); fs.writeFileSync(`${out}_${s.replaceAll(':', '_')}.png`, Buffer.from(p.data, 'base64'));
  }
  console.log(c.errs.join('\n') || 'no page errors'); c.quit(0);
} catch (e) { console.error(e, c.errs); c.quit(1); }
