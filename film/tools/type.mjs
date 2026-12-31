// Sets every caption and the closing words in white on black, at 4K. node type.mjs <tex folder with fonts> <timing.json> <out folder>
import fs from 'node:fs'; import { open } from './chrome.mjs';
const [, , tex, timing, out] = process.argv, T = JSON.parse(fs.readFileSync(timing, 'utf8')), c = await open(tex);
const css = `@font-face{font-family:A;src:url(archivo.woff2);font-weight:100 900;font-stretch:62% 125%}@font-face{font-family:T;src:url(source-serif.woff2);font-weight:400 700}*{margin:0;box-sizing:border-box}body{width:1920px;height:1080px;background:#000;color:#fff;overflow:hidden;position:relative}
.cap{position:absolute;font:900 96px/.98 A;font-stretch:62%;letter-spacing:-.3px;white-space:pre-line}.cap.l{left:112px}.cap.r{right:112px;text-align:right}.cap.c{left:0;right:0;text-align:center}.cap.t{top:104px}.cap.b{bottom:88px}.cap.m{top:360px}.cap.s{font-size:84px;top:330px}
.end{position:absolute;left:1010px;top:166px}.end b{display:block;font:800 132px/1 A;font-stretch:112%;letter-spacing:-5px;margin-left:-6px}.end p{font:500 42px/1.3 T;margin-top:16px}
.end .d{display:inline-flex;align-items:center;gap:16px;height:74px;padding:0 28px;margin-top:26px;background:#fff;color:#000;font:700 31px/1 A;font-stretch:100%}.end .d svg{width:30px;height:30px}.end .u{font:600 27px/1.3 A;font-stretch:100%;margin-top:22px}.end .c{font:500 29px/1.3 T;margin-top:12px}.end .off{visibility:hidden}`;
try {
  await c.size(1920, 1080, 2); fs.writeFileSync(`${tex}/type.html`, `<!doctype html><meta charset=utf-8><style>${css}</style><body>`); await c.go(`${c.url}type.html`);
  const put = async (html, name) => { await c.run(`document.body.innerHTML=${JSON.stringify(html)};document.fonts.ready.then(()=>1)`); await c.nap(80); await c.shot(`${out}/${name}.png`, { x: 0, y: 0, width: 1920, height: 1080 }); };
  await put('<div class="cap">x</div><p style="font-family:T">x</p>', 'warm');
  for (const [i, q] of T.captions.entries()) await put(`<div class="cap ${q.at || 'l b'}">${q.text}</div>`, `cap_${i}`);
  // The closing words, one picture for each line, so that they can arrive one after another
  const end = ['<b>Eosyn</b>', '<p>Daily AI news, without the noise.</p>', '<div><div class=d><svg viewBox="0 0 24 24" fill="none" stroke="#000" stroke-width="2.6"><path d="M12 3v12M6.5 10 12 15.500 17.500 10M4 20.500h16"/></svg>Download for Windows and Mac</div></div>', '<div class=u>Free at yaheshmaheshwaran.github.io/Eosyn</div>', '<div class=c>Created by Yahesh M and Ritanya B</div>'];
  for (const i of end.keys()) await put(`<div class=end>${end.map((h, n) => (n === i ? h : `<div class=off>${h}</div>`)).join('')}</div>`, `end_${i}`);
  c.quit(0);
} catch (e) { console.error(e); c.quit(1); }
