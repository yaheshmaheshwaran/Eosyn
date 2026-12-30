// Photographs the pieces of the Mac's desktop: wallpaper, menu bar at different hours, and the four widgets from the website's own copy.
// node desktop.mjs <site folder> <film folder> <out folder>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , site, film, out] = process.argv, c = await open(site), D = 4;
const clear = on => c.send('Emulation.setDefaultBackgroundColorOverride', on ? { color: { r: 0, g: 0, b: 0, a: 0 } } : {});
try {
  await c.size(1440, 900, D); await c.go(c.url); await c.nap(600);
  const raw = JSON.parse(fs.readFileSync(`${film}/ui/stories.json`, 'utf8')), now = Date.now();
  const add = [['Lab Journal', 'updates', .4, 'A gentle robot hand learns to hold an egg', 'It feels the shell before it squeezes. The same touch now helps it pick fruit without a bruise.'], ['Model Notes', 'models', .5, 'A translator that works without a network', 'Forty languages, stored on the device.']];
  const items = [...add, ...raw.map(s => [s[0], s[1], s[2] + 3, s[3], s[4]])].map((s, i) => ({ id: 's' + i, source: s[0], categories: [s[1]], published: new Date(now - s[2] * 36e5).toISOString(), title: s[3], summary: s[4], url: '#' }));
  await c.run(`Object.values(boxes).forEach(b=>b.querySelector('.cats').replaceChildren());widgets(${JSON.stringify(items)});1`);
  await c.run(`(()=>{const s=document.createElement('style');s.textContent='body>*:not(#film){display:none!important}html,body{background:transparent!important;margin:0}#film{position:fixed;inset:0;font-family:-apple-system,BlinkMacSystemFont,system-ui,sans-serif}#film .widget{--u:1.173px;--f:1.1;position:absolute;left:40px;top:40px;transition:none!important;opacity:1!important;visibility:visible!important;box-shadow:inset 0 0 0 1px rgba(255,255,255,.14)}';document.head.append(s);const f=document.createElement('div');f.id='film';document.body.append(f);window.keep={...boxes};return Object.keys(boxes)})()`);
  await clear(true); const U = 1.173, S = { m: [344, 164], s: [164, 164], l: [344, 344], x: [704, 344] };
  const one = async (k, name) => { const [w, h] = S[k].map(v => v * U); await c.run(`(()=>{const f=document.getElementById('film'),b=keep['${k}'];b.style.width='${w}px';b.style.height='${h}px';b.classList.remove('off');f.replaceChildren(b);return Promise.all([...b.querySelectorAll('img')].map(i=>i.decode().catch(()=>0)))})()`); await c.nap(200); await c.shot(`${out}/${name}.png`, { x: 40, y: 40, width: w, height: h }); };
  for (const k in S) await one(k, 'w_' + k);
  await c.run(`keep.x.querySelector('.next').click();1`); await one('x', 'w_x2');
  // The menu bar, without Apple's logo. The clock runs from seven to ten.
  const icons = '<svg viewBox="0 0 28 13" height="11"><rect x=".6" y=".6" width="23" height="11.8" rx="3.4" fill="none" stroke="#fff" opacity=".6"/><rect x="2.3" y="2.3" width="16" height="8.4" rx="1.9" fill="#fff"/></svg><svg viewBox="0 0 18 13" height="12" fill="none" stroke="#fff" stroke-width="1.9" stroke-linecap="round"><path d="M1.5 4.7a10.6 10.6 0 0 1 15 0M4.3 7.6a6.6 6.6 0 0 1 9.4 0"/><circle cx="9" cy="10.9" r=".8" fill="#fff"/></svg>';
  for (let i = 0; i <= 12; i++) { const m = 7 * 60 + i * 15, t = `${Math.floor(m / 60)}:${String(m % 60).padStart(2, '0')}`; await c.run(`document.getElementById('film').innerHTML=${JSON.stringify(`<div style="position:absolute;inset:0 0 auto;height:28px;padding:0 18px;display:flex;justify-content:space-between;align-items:center;color:#fff;font-size:13.5px;font-weight:500;background:rgba(10,25,50,.22)"><div style="display:flex;gap:20px"><b>Eosyn</b><span>File</span><span>Edit</span><span>View</span><span>Window</span><span>Help</span></div><div style="display:flex;gap:16px;align-items:center">${icons}<span style="font-variant-numeric:tabular-nums">${t}</span></div></div>`)};1`); await c.nap(40); await c.shot(`${out}/bar_${String(i).padStart(2, '0')}.png`, { x: 0, y: 0, width: 1440, height: 28 }); }
  await clear(false); await c.run(`document.getElementById('film').innerHTML='<img src="assets/wallpaper.svg" style="width:1440px;height:900px;object-fit:cover;display:block">';1`); await c.nap(400); await c.shot(`${out}/wall.png`, { x: 0, y: 0, width: 1440, height: 900 });
  console.log(c.errs.join('\n') || 'no page errors'); c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
