// Runs every camera move, with clicks in the middle, and measures smoothness: node moves.mjs <site folder> <width> <height> [cpu slowdown]
import { open } from './chrome.mjs';
const [, , dir, W, H, slow = 1] = process.argv, c = await open(dir), { run, nap } = c;
try {
  await c.size(W, H, +W <= 600 ? 3 : 2); await c.go(c.url); for (let i = 0; i < 200 && !await run("!!document.getElementById('mac').filmed"); i++) await nap(100);
  await run(`document.querySelector('.desk').scrollIntoView({block:'center'});document.getElementById('play').click();1`); if (+slow > 1) await c.send('Emulation.setCPUThrottlingRate', { rate: +slow }); await nap(500);
  const log = await run(`(async()=>{const m=document.getElementById('mac'),out=[],nap=t=>new Promise(r=>setTimeout(r,t));
    const move=async(name,view,cut)=>{const was=m.classList.contains('near')?'near':m.classList.contains('far')?'far':'',k=[];let last=performance.now(),run=true;const jump=[];let px;const f=now=>{k.push(now-last);last=now;const r=document.querySelector('.screen').getBoundingClientRect();if(px)jump.push(Math.hypot(r.left-px[0],r.width-px[1]));px=[r.left,r.width];if(run)requestAnimationFrame(f)};requestAnimationFrame(f);
      m.filmed.go(view,was);if(cut){await nap(cut[0]);m.filmed.go(cut[1],view)}while(m.classList.contains('moving')||k.length<3)await nap(30);await nap(120);run=false;k.splice(0,2);const s=[...k].sort((a,b)=>a-b);
      out.push([name,Math.round(1000*k.length/k.reduce((a,b)=>a+b)),'fps, slow frame',s[Math.floor(s.length*.95)].toFixed(0),'worst',s.at(-1).toFixed(0),'biggest step',Math.max(...jump).toFixed(0),'px, ends',m.className,m.style.cssText,document.getAnimations().filter(a=>a.effect.target.closest('.move')).length+' left running'].join(' '))};
    await move('to the Mac','');await move('to the widgets','near');await move('to the desk','far');await move('desk to widgets','near');await move('back, interrupted','far',[500,'near']);await move('to the desk','far');await move('in, interrupted','near',[700,'far']);return out})()`);
  console.log(`${W}px, processor slowed ${slow} times\n` + log.join('\n')); console.log(c.errs.join('\n') || 'no page errors'); c.quit(0);
} catch (e) { console.error(e, c.errs); c.quit(1); }
