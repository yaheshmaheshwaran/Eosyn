// node art.mjs <tex folder> <pics folder> <what: pics|pages|macro>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , dir, pics, what] = process.argv, c = await open(dir);
try {
  if (what === 'pics') for (const n of ['robot', 'updates', 'models', 'podcasts', 'startups', 'leaders']) {
    await c.size(640, 360, 3); await c.go(`${c.url}robot.svg`); fs.writeFileSync(`${dir}/pic.html`, `<style>*{margin:0}img{width:640px;height:360px;object-fit:cover;display:block}</style><img src="${n}.svg">`);
    await c.go(`${c.url}pic.html?${n}`); await c.nap(200);
    await c.shot(`${pics}/${n}.png`, { x: 0, y: 0, width: 640, height: 360 });
  }
  if (what === 'pages') for (let k = 0; k < 12; k++) { await c.size(900, 1240, 1.4); await c.go(`${c.url}page_${String(k).padStart(2, '0')}.html`); await c.nap(120); await c.shot(`${dir}/page_${String(k).padStart(2, '0')}.png`, { x: 0, y: 0, width: 900, height: 1240 }); }
  // The first shot flies just above the paper, so this part is printed much finer: css x 20-700, y 120-660
  if (what === 'macro') { await c.size(900, 1240, 10); await c.go(`${c.url}paper_a.html`); await c.nap(300); for (let i = 0; i < 2; i++) await c.shot(`${dir}/macro_${i}.png`, { x: 20 + i * 340, y: 120, width: 340, height: 540 }); }
  c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
