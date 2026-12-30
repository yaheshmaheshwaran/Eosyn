// Takes pictures of the homepage in hidden Chrome, and measures where things are.
// node shot.mjs <site folder> <out prefix> <width> <height> <scale> <views: far,mid,near> [css file] [js file]
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , dir, out, W, H, D, views, css, js] = process.argv;
const { send, run, nap, errs, quit, url, size, go } = await open(dir);
try {
  await size(W, H, D);
  await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] });
  await go(url); await nap(700);
  if (css && css !== '-') await run(`document.head.append(Object.assign(document.createElement('style'),{textContent:${JSON.stringify(fs.readFileSync(css, 'utf8'))}}))`);
  if (js && js !== '-') console.log(JSON.stringify(await run(fs.readFileSync(js, 'utf8'))));
  for (const v of views.split(',').filter(Boolean)) {
    await run(`(()=>{const m=document.getElementById('mac');m.style.transition='none';m.classList.remove('far','near','sharp');${v === 'mid' ? '' : v === 'far' ? "m.classList.add('far')" : "m.classList.add('near','sharp')"};m.offsetWidth})()`);
    await run(`Promise.all([...document.images].map(i=>i.loading==='lazy'||i.complete||i.decode().catch(()=>0)))`); await nap(350);
    const y = await run(`(()=>{const d=document.querySelector('.desk').getBoundingClientRect();return [d.top+scrollY,d.height]})()`);
    const s = await send('Page.captureScreenshot', { format: 'png', clip: { x: 0, y: Math.floor(y[0]), width: +W, height: Math.ceil(y[1]), scale: 1 }, captureBeyondViewport: true });
    fs.writeFileSync(`${out}_${v}.png`, Buffer.from(s.data, 'base64'));
  }
  if (errs.length) console.log('page errors:', errs.join('\n')); quit(0);
} catch (e) { console.error(String(e)); quit(1); }
