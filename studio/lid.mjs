// Photographs the Mac part-way open: node lid.mjs <site folder> <out prefix> <width> <height> <angles, e.g. -30,-10,10>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , dir, out, W, H, angles] = process.argv, c = await open(dir);
try {
  await c.size(W, H, 2); await c.go(c.url); await c.run(`document.querySelector('.desk').scrollIntoView({block:'center'});document.head.append(Object.assign(document.createElement('style'),{id:'hold'}));1`);
  for (const a of angles.split(',')) {
    await c.run(`document.getElementById('hold').textContent='.js .mac .lid{transform:rotateX(${a}deg)!important;transition:none!important}.mac{transition:none!important}'`); await c.nap(a === angles.split(',')[0] ? 1500 : 250);
    const r = await c.run(`(()=>{document.getElementById('mac').classList.add('far');const r=document.querySelector('.scene').getBoundingClientRect();return [r.left+scrollX,r.top+scrollY,r.width,r.height]})()`);
    const s = await c.send('Page.captureScreenshot', { format: 'png', clip: { x: r[0] - r[2] * .1, y: r[1] - r[3] * .1, width: r[2] * 1.2, height: r[3] * 1.5, scale: 2 }, captureBeyondViewport: true }); fs.writeFileSync(`${out}_${a}.png`, Buffer.from(s.data, 'base64'));
  }
  c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
