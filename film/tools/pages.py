"""The front pages that fill the room: twelve layouts with the film's example stories. python pages.py <tex folder>"""
import json, os, sys
out = sys.argv[1]; S = json.load(open(os.path.join(os.path.dirname(__file__), '../ui/stories.json')))
css = '''<!doctype html><meta charset=utf-8><style>@font-face{font-family:A;src:url(archivo.woff2);font-weight:100 900;font-stretch:62% 125%}@font-face{font-family:T;src:url(source-serif.woff2);font-weight:400 700}
*{box-sizing:border-box;margin:0}body{width:900px;height:1240px;overflow:hidden;position:relative;color:#1b1b1c;font-family:T;background:#f1f1ef;padding:34px 38px}
.ma{display:flex;align-items:center;justify-content:space-between;border-bottom:5px solid;padding-bottom:12px;margin-bottom:18px;font:600 17px A}.ma b{font:900 66px/1 A;font-stretch:70%;letter-spacing:-1px}
h1{font:900 var(--h,120px)/.92 A;font-stretch:62%;margin-bottom:22px;letter-spacing:-.5px}h3{font:800 34px/1.05 A;font-stretch:72%;margin:0 0 10px}
.c{display:grid;grid-template-columns:repeat(var(--n,3),1fr);gap:26px}.c>div+div{border-left:1px solid #9a9a98;padding-left:26px;margin-left:-13px}
p{font-size:18px;line-height:1.36;text-align:justify;hyphens:auto;margin-bottom:9px}.im{border:2px solid #1b1b1c;margin-bottom:20px;overflow:hidden}.im img{width:100%;height:100%;object-fit:cover;display:block}
</style><body lang=en>'''
art = {'updates': 'updates', 'models': 'models', 'startups': 'startups', 'leaders': 'leaders', 'podcasts': 'podcasts'}
for k in range(12):
    s = S[k]; others = [S[(k * 5 + j * 7 + 3) % 30] for j in range(1, 9)]; pic = 'robot' if k == 0 else art[s[1]]
    text = lambda a, n: ''.join(f'<p>{q[4]} {q[5]}</p>' for q in (others[a:] + others[:a])[:n]).replace('\n\n', '</p><p>')
    mast = f'<div class=ma><span>AI news</span><b>{s[0]}</b><span>No. {k * 37 % 90 + 10}</span></div>'; im = f'<div class=im style="height:%dpx"><img src="{pic}.svg"></div>'
    big = f'<h1 style="--h:{(118, 96, 132)[k % 3]}px">{s[3]}</h1>'; h = lambda i: f'<h3>{others[i][3]}</h3>'
    col = [lambda: f'<div class=c><div>{h(0)}{text(0, 8)}</div><div>{text(2, 8)}{text(5, 5)}</div><div>{h(1)}{text(4, 8)}</div></div>', lambda: f'<div class=c style="--n:2"><div>{text(1, 8)}{text(3, 6)}</div><div>{h(2)}{text(3, 8)}{text(0, 5)}</div></div>'][k % 2]()
    body = (mast + big + im % 430 + col, mast + im % 520 + big + col, mast + big + col, big + im % 380 + col)[k % 4]
    open(f'{out}/page_{k:02d}.html', 'w').write(css + body)
