"""Draws the flat artwork used in the 3D scene: both newspapers, the three notes and the key letters.
python3 art.py <output folder>   (then art.mjs turns the pages into pictures)"""
import sys, math, json, shutil, os
out = sys.argv[1]; here = os.path.dirname(os.path.abspath(__file__)); site = os.path.join(here, '../site/assets/')
os.makedirs(out, exist_ok=True)
for f in ('archivo.woff2', 'source-serif.woff2', 'updates.svg', 'startups.svg', 'models.svg', 'podcasts.svg', 'leaders.svg'): shutil.copy(site + f, out)
A = '#8aa5b8'; K = '#111112'; P = '#f1f1ef'
def dots(x0,y0,x1,y1,f,step=9,c=K):
    o=[];r=0;y=y0
    while y<=y1:
        x=x0+(step/2 if r%2 else 0)
        while x<=x1:
            v=f(x,y)
            if v>.06:o.append(f'<circle cx="{x:g}" cy="{y:g}" r="{min(v,1)*step*.56:.1f}"/>')
            x+=step
        y+=step*.86;r+=1
        y=round(y,1)
    return f'<g fill="{c}">'+''.join(o)+'</g>'
W,H=600,360
robot=f'<rect width="600" height="360" fill="{P}"/>'+dots(0,0,600,300,lambda x,y:max(0,.5-(y/300)*.5),9)+f'<circle cx="430" cy="160" r="112" fill="{A}"/><path d="M0 292h600v68H0z" fill="{K}"/><path d="M85 292c0-30 20-46 55-46s55 16 55 46z" fill="{K}"/><path d="M140 250 196 128 330 92" fill="none" stroke="{K}" stroke-width="32" stroke-linecap="round" stroke-linejoin="round"/><circle cx="196" cy="128" r="9" fill="{P}"/><circle cx="330" cy="92" r="8" fill="{P}"/><path d="M330 108v42M330 150h-27v34l12 13M330 150h27v34l-12 13" fill="none" stroke="{K}" stroke-width="12" stroke-linejoin="round"/><rect x="308" y="200" width="44" height="44" fill="{P}" stroke="{K}" stroke-width="5"/><rect x="284" y="247" width="46" height="46" fill="{K}"/><rect x="334" y="247" width="46" height="46" fill="{P}" stroke="{K}" stroke-width="5"/>'
open(out + '/robot.svg', 'w').write(f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 600 360">{robot}</svg>')
txt=["Eosyn is a free app for Mac and Windows. It collects AI news from thirty trusted sources and shows it in one place, with short summaries.","Every three hours it looks for new stories from company blogs, newsrooms and podcasts. The same story from several places is shown only once.","Readers choose from five topics: AI updates, industry leaders, new models, startups and podcasts. A topic that is switched off stays out of the way.","Each story starts with a few lines. One click on Show more opens the details, and another opens the original article.","On a Mac, the widget puts the news on the desktop. The arrows turn to the next story, and the buttons choose the topics.","The app needs no account. The latest stories stay readable without a connection.","Readers who have their own AI key can add it in Settings. Their AI then reads the article and writes a fuller summary.","The key is encrypted on the computer and is sent only to the service the reader chose."]
def col(n,k): return ''.join(f'<p>{txt[(k+i)%8]}</p>' for i in range(n))
def pic(a,h,cap=''): return f'<div class=im style="height:{h}px"><img src="{a}.svg"></div>'+(f'<em>{cap}</em>' if cap else '')
def sheet(x,y,r,body,tint='#efeeea',w=900,h=1240,z=1): return f'<div class=s style="left:{x}px;top:{y}px;width:{w}px;height:{h}px;background-color:{tint};transform:rotate({r}deg);z-index:{z}">{body}</div>'
mast='<div class=ma><span>Morning edition</span><b>The Daily Eosyn</b><span>Free</span></div>'
A=mast+'<h1>Daily AI news, without the noise</h1><div class=c3><div>'+pic('robot',270,'Example picture from the app')+col(5,0)+'</div><div>'+col(8,2)+'</div><div><h3>Thirty sources, one page</h3>'+col(7,5)+'</div></div>'
B='<h1 class=sm>Read the short version first</h1>'+pic('startups',380)+'<div class=c3><div>'+col(7,3)+'</div><div>'+col(7,6)+'</div><div>'+col(7,1)+'</div></div>'
C='<div class=c2><div><h2>Choose your topics</h2>'+pic('models',300)+col(7,4)+'</div><div>'+col(5,2)+pic('podcasts',250)+'<h3>Podcasts, too</h3>'+col(5,7)+'</div></div>'
D=mast+'<h1 class=sm>News on your desktop</h1><div class=c2><div>'+pic('updates',300)+col(6,1)+'</div><div>'+col(9,4)+'</div></div>'
F='<h1 class=sm>Fresh every three hours</h1><div class=c3><div>'+col(9,6)+'</div><div>'+pic('leaders',230)+col(6,0)+'</div><div>'+col(9,3)+'</div></div>'
css='''<!doctype html><meta charset=utf-8><style>@font-face{font-family:A;src:url(archivo.woff2);font-weight:100 900;font-stretch:62% 125%}@font-face{font-family:T;src:url(source-serif.woff2);font-weight:400 700}
*{box-sizing:border-box;margin:0}body{overflow:hidden;position:relative;color:#1b1b1c;font-family:T}
.s{position:absolute;padding:34px 38px;overflow:hidden}
.ma{display:flex;align-items:center;justify-content:space-between;border-bottom:5px solid;padding-bottom:12px;margin-bottom:16px;font:600 17px A}.ma b{font:900 74px/1 A;font-stretch:70%;letter-spacing:-1px}
h1{font:900 118px/.92 A;font-stretch:62%;margin-bottom:22px}.sm{font-size:92px}h2{font:850 58px/1 A;font-stretch:70%;margin-bottom:14px}h3{font:800 32px/1.08 A;font-stretch:80%;margin:6px 0 10px}
.c3{display:grid;grid-template-columns:1fr 1fr 1fr;gap:26px}.c2{display:grid;grid-template-columns:1fr 1fr;gap:30px}.c3>div+div,.c2>div+div{border-left:1px solid #9a9a98;padding-left:26px;margin-left:-13px}
p{font-size:18px;line-height:1.36;text-align:justify;hyphens:auto;margin-bottom:9px}em{display:block;font:500 13px A;margin:5px 0 12px}.im{border:2px solid #1b1b1c;margin-bottom:12px;overflow:hidden}.im img{width:100%;height:100%;object-fit:cover;display:block}
</style>'''
for name, body, tint in (('paper_a', A, '#f2f2f0'), ('paper_d', D, '#efefed')):
    open(f'{out}/{name}.html', 'w').write(css + '<body lang=en>' + sheet(0, 0, 0, body, tint))
for name, colour, text in (('note_1', '#c3d2dc', 'Morning:<br>open Eosyn'), ('note_2', '#f6f6f4', 'Add the<br>widget'), ('note_3', '#c3d2dc', 'Coffee,<br>then news')):
    open(f'{out}/{name}.html', 'w').write(f'<!doctype html><meta charset=utf-8><style>*{{box-sizing:border-box;margin:0}}div{{width:165px;height:165px;padding:40px 14px 10px;font:600 25px/1.22 Noteworthy,"Bradley Hand",cursive;color:#2b2723;text-align:center;background:{colour}}}</style><div>{text}</div>')
# The keyboard: the letters in white on black, and where each key is
U=60.4;G=6.4;X0=(1000-14.5*U)/2;Y0=68;RH=55
st='fill="none" stroke="currentColor" stroke-width="1.7" stroke-linecap="round" stroke-linejoin="round"'
sun=lambda r,l:f'<circle cx="12" cy="12" r="{r}" {st}/>'+''.join(f'<path d="M{12+math.cos(a)*(r+2.6):.1f} {12+math.sin(a)*(r+2.6):.1f}L{12+math.cos(a)*(r+2.6+l):.1f} {12+math.sin(a)*(r+2.6+l):.1f}" {st}/>' for a in [i*math.pi/4 for i in range(8)])
spk='<path d="M4 9.500h3.500L12 5.500v13l-4.500-4H4z" fill="currentColor"/>'
fi=[sun(2.6,.4),sun(3.6,2.2),f'<rect x="3" y="6" width="11" height="5" rx="1" {st}/><rect x="3" y="14" width="5" height="4" rx="1" {st}/><rect x="11" y="14" width="10" height="4" rx="1" {st}/><rect x="17" y="6" width="4" height="5" rx="1" {st}/>',
f'<circle cx="10.500" cy="10.500" r="5.500" {st}/><path d="m15 15 4.500 4.500" {st}/>',f'<rect x="9" y="3.500" width="6" height="10.500" rx="3" {st}/><path d="M5.500 11.500a6.500 6.500 0 0 0 13 0M12 18v3" {st}/>',f'<path d="M18.500 14.500A7.500 7.500 0 0 1 9.500 5.500a7.500 7.500 0 1 0 9 9z" {st}/>',
'<path d="M12 7v10l-8-5zM20 7v10l-8-5z" fill="currentColor"/>','<path d="M4 7l8 5-8 5zM14.500 7H17v10h-2.500zM18.500 7H21v10h-2.500z" fill="currentColor"/>','<path d="M4 7v10l8-5zM12 7v10l8-5z" fill="currentColor"/>',
spk,spk+f'<path d="M15 9.500a4 4 0 0 1 0 5" {st}/>',spk+f'<path d="M15 9.500a4 4 0 0 1 0 5M17.500 7a7.500 7.500 0 0 1 0 10" {st}/>']
keys=[]
def key(x,y,w,h,html='',cls='c'): keys.append((x+G/2,y+G/2,w-G,h-G,html,cls))
def row(n,ks):
    x=X0
    for k in ks:
        h,w,c=k if isinstance(k,tuple) else (k,1,'c'); key(x,Y0+n*RH,w*U,RH,h,c); x+=w*U
two=lambda a,b:(f'<s>{b}</s><s>{a}</s>'.replace('<s>&</s>','<s>&amp;</s>').replace('<s><</s>','<s>&lt;</s>'),1,'t')
row(0,[('esc',1.5,'l')]+[(f'<svg viewBox="0 0 24 24">{fi[i]}</svg><small>F{i+1}</small>',1,'f') for i in range(12)]+[('',1,'id')])
row(1,[two(a,b) for a,b in zip('`1234567890-=','~!@#$%^&*()_+')]+[('delete',1.5,'r')])
row(2,[('tab',1.5,'l')]+list('QWERTYUIOP')+[two('[','{'),two(']','}'),two('\\','|')])
row(3,[('caps lock',1.75,'l')]+list('ASDFGHJKL')+[two(';',':'),two("'",'"'),('return',1.75,'r')])
row(4,[('shift',2.25,'l')]+list('ZXCVBNM')+[two(',','<'),two('.','>'),two('/','?'),('shift',2.25,'r')])
m=lambda g,n,w:(f'<b>{g}</b><small>{n}</small>',w,'m')
row(5,[('fn',1,'l'),m('⌃','control',1),m('⌥','option',1),m('⌘','command',1.25),('',5,'c'),m('⌘','command',1.25),m('⌥','option',1)])
x=X0+11.5*U;y=Y0+5*RH;a=lambda d:f'<svg viewBox="0 0 10 10" width="9" height="9"><path d="{d}" fill="currentColor"/></svg>'
key(x,y+RH/2,U,RH/2,a('M8 1v8L1.500 5z'));key(x+U,y,U,RH/2+2,a('M1 8h8L5 1.500z'));key(x+U,y+RH/2-2,U,RH/2+2,a('M1 2h8L5 8.500z'));key(x+2*U,y+RH/2,U,RH/2,a('M2 1v8l6.500-4z'))
wx,wy,ww,wh=X0-5,Y0-5,14.5*U+10,6*RH+10

json.dump({'keys': [k[:4] + (k[5],) for k in keys], 'well': [wx, wy, ww, wh]}, open(out + '/keys.json', 'w'))
o = ''.join(f'<div class="k {c}" style="left:{X:.1f}px;top:{Y:.1f}px;width:{W:.1f}px;height:{H:.1f}px">{h}</div>' for X, Y, W, H, h, c in keys)
open(out + '/legends.html', 'w').write("""<!doctype html><meta charset=utf-8><style>*{box-sizing:border-box;margin:0}body{width:1000px;height:707px;position:relative;overflow:hidden;background:#000;font-family:"Helvetica Neue",Arial,sans-serif;-webkit-font-smoothing:antialiased}
.k{position:absolute;color:#fff;display:flex;align-items:center;justify-content:center;font-size:18px;font-weight:400}
.l,.r{font-size:12.5px;align-items:flex-end;padding:0 8px 7px}.l{justify-content:flex-start}.r{justify-content:flex-end}.t{flex-direction:column;gap:1px;font-size:14.5px;line-height:17px}s{text-decoration:none}
.f{flex-direction:column;gap:3px}.f svg{width:20px;height:20px}small{font-size:9.5px;line-height:10px}.m{flex-direction:column;justify-content:space-between;padding:6px 8px 7px}.m b{font-weight:400;font-size:15px;line-height:16px;align-self:flex-end}.m small{font-size:11px;align-self:center}</style>""" + o)
