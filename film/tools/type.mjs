// Sets every caption and the closing words in white on black, at 4K. node type.mjs <tex folder with fonts> <timing.json> <out folder>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , tex, timing, out] = process.argv, T = JSON.parse(fs.readFileSync(timing, 'utf8')), c = await open(tex);
const css = `@font-face{font-family:A;src:url(archivo.woff2);font-weight:100 900;font-stretch:62% 125%}@font-face{font-family:T;src:url(source-serif.woff2);font-weight:400 700}*{margin:0;box-sizing:border-box}body{width:1920px;height:1080px;background:#000;color:#fff;overflow:hidden;position:relative}
.cap{position:absolute;font:900 96px/.98 A;font-stretch:62%;letter-spacing:-.3px;white-space:pre-line}.cap.l{left:112px}.cap.r{right:112px;text-align:right}.cap.c{left:0;right:0;text-align:center}.cap.t{top:104px}.cap.b{bottom:104px}.cap.m{top:360px}.cap.s{font-size:84px;top:330px}
.end{position:absolute;left:1010px;top:236px}.end b{display:block;font:800 132px/1 A;font-stretch:112%;letter-spacing:-5px;margin-left:-6px}.end p{font:500 41px/1.3 T;margin-top:22px}.end .f{font:700 25px/1.3 A;font-stretch:100%;margin-top:30px}.end .u{font:500 25px/1.3 A;margin-top:8px}`;
try {
  await c.size(1920, 1080, 2); fs.writeFileSync(`${tex}/type.html`, `<!doctype html><meta charset=utf-8><style>${css}</style><body>`); await c.go(`${c.url}type.html`);
  const put = async (html, name) => { await c.run(`document.body.innerHTML=${JSON.stringify(html)};document.fonts.ready.then(()=>1)`); await c.nap(80); await c.shot(`${out}/${name}.png`, { x: 0, y: 0, width: 1920, height: 1080 }); };
  await put('<div class="cap">x</div><p style="font-family:T">x</p>', 'warm');
  for (const [i, q] of T.captions.entries()) await put(`<div class="cap ${q.at || 'l b'}">${q.text}</div>`, `cap_${i}`);
  await put('<div class=end><b>Eosyn</b></div>', 'end_0'); await put('<div class=end><b style="visibility:hidden">Eosyn</b><p>Daily AI news, without the noise.</p></div>', 'end_1');
  await put('<div class=end><b style="visibility:hidden">Eosyn</b><p style="visibility:hidden">Daily AI news, without the noise.</p><div class=f>Free for Mac and Windows</div><div class=u>yaheshmaheshwaran.github.io/Eosyn</div></div>', 'end_2');
  c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
