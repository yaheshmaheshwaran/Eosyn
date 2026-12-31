// The thumbnail's words, in colour on black and as a white mask. node thumb.mjs <tex folder with fonts> <icon.png> <out folder>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , tex, icon, out] = process.argv, c = await open(tex), pic = `data:image/png;base64,${fs.readFileSync(icon).toString('base64')}`;
const css = `@font-face{font-family:A;src:url(archivo.woff2);font-weight:100 900;font-stretch:62% 125%}*{margin:0;box-sizing:border-box}body{width:1920px;height:1080px;background:#000;color:#fff;overflow:hidden}
.w{position:absolute;left:76px;top:74px}.n{display:flex;align-items:center;gap:20px;font:800 66px/1 A;font-stretch:112%;letter-spacing:-2.4px}.n img{width:84px;height:84px}
h1{font:900 214px/.87 A;font-stretch:62%;letter-spacing:-2px;word-spacing:14px;margin:44px 0 0 -6px;white-space:pre}.d{display:inline-block;margin-top:44px;padding:21px 28px 22px;background:#fff;color:#111112;font:750 41px/1 A;font-stretch:100%;letter-spacing:-.4px}
.mask img{filter:brightness(0) invert(1)}.mask .d{color:#fff}`;
try {
  await c.size(1920, 1080, 2); fs.writeFileSync(`${tex}/thumb.html`, `<!doctype html><meta charset=utf-8><style>${css}</style><body><div class=w><div class=n><img src="${pic}">Eosyn</div><h1>AI news,\nwithout\nthe noise.</h1><div class=d>Free for Windows and Mac</div></div>`); await c.go(`${c.url}thumb.html`); await c.nap(300);
  for (const n of ['words', 'words_mask']) { await c.run(`document.body.className='${n === 'words' ? '' : 'mask'}'`); await c.nap(100); await c.shot(`${out}/${n}.png`, { x: 0, y: 0, width: 1920, height: 1080 }); }
  console.log(await c.run(`JSON.stringify([...document.querySelectorAll('.n,h1,.d')].map(e=>{const r=document.createRange();r.selectNodeContents(e);const b=r.getBoundingClientRect();return [b.left,b.top,b.right,b.bottom].map(Math.round)}))`)); c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
