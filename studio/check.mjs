// Uses the homepage like a visitor would, with a real mouse, in hidden Chrome.
// node check.mjs <site folder> <what: play|click|sizes|fallback> <width> <height> [out prefix for pictures]
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , dir, what, W, H, out] = process.argv, c = await open(dir), { run, send, nap } = c, small = +W <= 600;
const ok = (name, yes, more = '') => { console.log(`${yes ? 'ok  ' : 'FAIL'} ${W}px ${name} ${more}`); if (!yes) c.failed = 1; };
const until = async (x, ms) => { const t = Date.now(); while (Date.now() - t < ms) { if (await run(x)) return Date.now() - t; await nap(60); } return -1; };
const where = x => run(`(()=>{const e=${x};const r=e.getBoundingClientRect();return [r.left+r.width/2,r.top+r.height/2]})()`);
const press = async x => { const [a, b] = await where(x); for (const type of ['mouseMoved', 'mousePressed', 'mouseReleased']) await send('Input.dispatchMouseEvent', { type, x: a, y: b, button: type === 'mouseMoved' ? 'none' : 'left', clickCount: 1 }); await nap(120); return [a, b]; };
const view = async n => { if (!out) return; const s = await send('Page.captureScreenshot', { format: 'png' }); fs.writeFileSync(`${out}_${n}.png`, Buffer.from(s.data, 'base64')); };
const toDesk = () => run(`document.querySelector('.desk').scrollIntoView({block:"center"});1`);
const cls = 'document.getElementById("mac").className';
try {
  await c.size(W, H, small ? 3 : +W > 2000 ? 1 : 2);
  if (what === 'end') { // the last part of the story, from adding the widget to the close view
    await c.go(c.url); await toDesk(); await until(`${cls}.includes("opened")`, 15000); await run(`document.querySelectorAll('#steps button')[2].click()`); await toDesk();
    ok('story reaches the end', await until('document.getElementById("play").textContent==="Play again"', 27000) >= 0); ok('close view is on', await run(`${cls}.includes("near sharp")||${cls}.includes("sharp")`)); await view('near');
  }
  if (what === 'play') { // the whole story, with the frame rate during the camera moves
    await send('Page.navigate', { url: c.url }); await until('document.querySelector(".desk")', 5000); await toDesk();
    ok('pictures ready', await until(`${cls}.includes("ready")`, 15000) >= 0);
    await until(`${cls}.includes("open")`, 5000); for (const n of [1, 2, 3]) { await nap(350); await view('open' + n); }
    ok('lid opened', await until(`${cls}.includes("opened")`, 6000) >= 0); await nap(700); await view('far');
    await run(`window.fps=(async()=>{const log=[];let last=performance.now(),k=[];return new Promise(done=>{const t0=last;(function f(now){k.push(now-last);last=now;if(now-t0<4200)requestAnimationFrame(f);else{k=k.slice(2).sort((a,b)=>a-b);done([Math.round(1000/(k.reduce((a,b)=>a+b)/k.length)),Math.round(k[Math.floor(k.length*.95)]*10)/10,Math.round(k.at(-1))])}})(last)})})();1`);
    ok('camera moves to the Mac', await until(`!${cls}.includes("far")`, 8000) >= 0); console.log(`     ${W}px frames a second, slow-frame ms, worst ms:`, JSON.stringify(await run('window.fps')));
    await view('mid'); ok('goes on to the next steps', await until(`[...document.querySelectorAll('#steps button')].findIndex(b=>b.hasAttribute('aria-current'))>=1`, 14000) >= 0);
  }
  if (what === 'click') {
    await c.go(c.url); await toDesk(); await until(`${cls}.includes("opened")`, 15000); await toDesk(); await nap(200);
    const text = id => run(`document.getElementById("${id}").textContent`);
    await run('document.getElementById("play").scrollIntoView({block:"center"})'); await nap(500); await press('document.getElementById("play")'); ok('Pause', await text('play') === 'Play video' && await run(`${cls}.includes("held")`)); await press('document.getElementById("play")'); ok('Play', await text('play') === 'Pause video'); await press('document.getElementById("play")');
    await run('document.getElementById("cam").scrollIntoView({block:"center"})'); await nap(500); await press('document.getElementById("cam")'); ok('Look closer', await until(`${cls}.includes("near sharp")||${cls}.includes("sharp")`, 4000) >= 0); await press('document.getElementById("cam")'); await nap(1700); ok('See the whole desk', await run(`${cls}.includes("far")`));
    for (const n of [0, 1, 2, 3]) { const b = `document.querySelectorAll('#steps button')[${n}]`; await run(`${b}.scrollIntoView({block:"center"})`); await nap(400); await press(b); ok(`step ${n + 1}`, await until(`[...document.querySelectorAll('#steps button')].findIndex(b=>b.hasAttribute('aria-current'))>=${n}`, 1500) >= 0); }
    await until(`${cls}.includes("sharp")`, 4000); await toDesk(); await nap(900); await view('near');
    const seen = await run(`(()=>{const o=[];document.querySelectorAll('.widget').forEach((w,i)=>['.next','.prev','[data-topic=models]'].forEach(s=>{const e=w.querySelector(s),r=e.getBoundingClientRect(),x=r.left+r.width/2,y=r.top+r.height/2;if(x>4&&x<innerWidth-4&&y>4&&y<Math.min(innerHeight,document.querySelector('.desk').getBoundingClientRect().bottom)-4)o.push([i,s,!!document.elementFromPoint(x,y)?.closest('.widget')])}));return o})()`);
    for (const [i, s, hit] of seen) { const w = `document.querySelectorAll('.widget')[${i}]`, look = () => run(`${w}.querySelector('.wtitle').textContent+${w}.querySelector('${s}').getAttribute('aria-pressed')`), a = await look(); await press(`${w}.querySelector('${s}')`); const b = await look(); ok(`widget ${i + 1} ${s}`, hit && a !== b); if (s.startsWith('[')) await press(`${w}.querySelector('${s}')`); }
    ok('widgets in view', seen.length >= (small ? 2 : 6), `${seen.length / 3}`);
  }
  if (what === 'sizes') {
    await send('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-reduced-motion', value: 'reduce' }] }); await c.go(c.url); await until(`${cls}.includes("opened")`, 9000); await nap(900);
    ok('no sideways scroll', await run('document.documentElement.scrollWidth<=innerWidth'));
    ok('all pictures loaded', await run('[...document.images].filter(i=>i.complete&&!i.naturalWidth).length===0'), (await run('performance.getEntriesByType("resource").filter(e=>/desk/.test(e.name)).map(e=>e.name.split("/").pop()+" "+Math.round(e.encodedBodySize/1024)+"KB").join(", ")')));
    for (const v of ['far', '', 'near sharp']) { await run(`(()=>{const m=document.getElementById('mac');m.style.transition='none';m.classList.remove('far','near','sharp');${v ? v.split(' ').map(x => `m.classList.add('${x}');`).join('') : ''}window.scrollTo(0,0)})()`); await nap(500);
      const r = await run(`(()=>{const d=document.querySelector('.desk').getBoundingClientRect(),q=s=>{const e=document.querySelector(s);if(!e||getComputedStyle(e).display==='none')return null;const r=e.getBoundingClientRect();return [r.left<=0,r.right>=innerWidth,r.bottom>=d.bottom-1]};return {far:q('.far-view'),mid:q('.mid-view'),near:q('.near-view')}})()`);
      const cover = Object.values(r).some(x => x && x.every(Boolean)); ok(`picture fills the ${v || 'middle'} view`, cover, JSON.stringify(r)); await view('size_' + (v.split(' ')[0] || 'mid')); }
  }
  if (what === 'fallback') {
    await send('Page.addScriptToEvaluateOnNewDocument', { source: `const g=HTMLCanvasElement.prototype.getContext;HTMLCanvasElement.prototype.getContext=function(t,...a){return /webgl/.test(t)?null:g.call(this,t,...a)}` });
    await send('Network.enable'); await send('Network.setBlockedURLs', { urls: ['*news.json*', '*desk-shadow*'] }); await c.go(c.url); await toDesk();
    ok('opens without the lid pictures', await until(`${cls}.includes("opened")`, 12000) >= 0); await nap(3500); ok('drawn steam without WebGL', await run(`document.querySelectorAll('div.steam img').length===3`)); ok('message when the news fails', (await run('document.getElementById("paper").textContent')).includes("couldn't be loaded")); await view('fallback');
  }
  ok('no page errors', !c.errs.length, c.errs.join(' ').slice(0, 300)); c.quit(c.failed || 0);
} catch (e) { console.error('STOPPED', e); c.quit(1); }
