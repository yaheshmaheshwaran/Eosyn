// Turns the pages from art.py into pictures, and photographs the Mac's screen for its glow.
// node art.mjs <art folder> <site folder>
import { open } from './chrome.mjs';
const [, , dir, site] = process.argv;
const c = await open(dir);
try {
  for (const [n, w, h, d] of [['paper_a', 900, 1240, 2.5], ['paper_d', 900, 1240, 2], ['note_1', 165, 165, 5], ['note_2', 165, 165, 5], ['note_3', 165, 165, 5], ['legends', 1000, 707, 4]]) { await c.size(w, h, d); await c.go(`${c.url}${n}.html`); await c.nap(150); await c.shot(`${dir}/${n}.png`, { x: 0, y: 0, width: w, height: h }); }
  const s = await open(site); await s.size(1440, 900, 1); await s.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
  await s.go(s.url); await s.nap(700);
  await s.run(`(()=>{const e=document.querySelector('.screen');e.style.cssText='position:fixed;z-index:999;left:0;top:0;width:97em;font-size:12px';document.body.append(e);document.body.style.cssText='margin:0';})()`); await s.nap(300);
  await s.shot(`${dir}/screen.png`, { x: 0, y: 0, width: 1164, height: 727 }); s.quit(0); c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
