// Makes the picture shown when someone shares a link to the site. node share.mjs <site folder> <output png>
import { open } from './chrome.mjs';
const [, , dir, out] = process.argv, c = await open(dir);
try {
  await c.size(1200, 630, 1); await c.send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] }); await c.go(c.url);
  for (let i = 0; i < 80 && !await c.run('document.getElementById("mac").className.includes("opened")'); i++) await c.nap(100);
  await c.run(`(()=>{const m=document.getElementById('mac');m.classList.remove('far','near','sharp');document.querySelector('.mast nav').style.visibility='hidden';document.querySelector('.film').style.display='none'})()`);
  await c.nap(900); await c.shot(out, { x: 0, y: 0, width: 1200, height: 630 }); c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
