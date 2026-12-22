#!/usr/bin/env python3
"""Draws ISA Player's app icons: the Gem family and the Eclipse family.

    python3 isa-lab/app-icons/make.py

writes ISAPlayer/AppIcons/<id>.svg (what Settings > App Icon offers), the Gem's layer in ISAPlayer/ISAPlayer.icon
(the icon the app is built with) and docs/images/icon.svg. The names in ISAAppIcon.swift use the same ids.

Only plain shapes and gradients: macOS ignores SVG filters, so glows and shadows are many see-through steps (halo).
"""
import json, math, re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# ---- shapes and gradients
def rp(pts,r):
    n=len(pts); rs=r if isinstance(r,(list,tuple)) else [r]*n; d=''
    for i in range(n):
        p0,p,p1=pts[i-1],pts[i],pts[(i+1)%n]
        a=(p0[0]-p[0],p0[1]-p[1]); b=(p1[0]-p[0],p1[1]-p[1])
        la,lb=math.hypot(*a),math.hypot(*b); a=(a[0]/la,a[1]/la); b=(b[0]/lb,b[1]/lb)
        ang=math.acos(max(-1,min(1,a[0]*b[0]+a[1]*b[1]))); t=min(rs[i]/math.tan(ang/2),la*.49,lb*.49); R=t*math.tan(ang/2)
        s=(p[0]+a[0]*t,p[1]+a[1]*t); e=(p[0]+b[0]*t,p[1]+b[1]*t); sw=1 if a[0]*b[1]-a[1]*b[0]<0 else 0
        d+=('L' if d else 'M')+f'{s[0]:.1f},{s[1]:.1f}A{R:.1f},{R:.1f} 0 0 {sw} {e[0]:.1f},{e[1]:.1f}'
    return d+'Z'
def play(cx,cy,R,r):  # cx,cy = centroid -> optical centre
    return rp([(cx+R*math.cos(math.radians(a)),cy+R*math.sin(math.radians(a))) for a in (0,120,240)],r)
def squircle(r=218):
    # continuous-corner rounded square; the corner begins earlier than a plain arc
    a=r*1.15; c=a*.346; n=1024
    return f'M{a},0H{n-a}C{n-c},0 {n},{c} {n},{a}V{n-a}C{n},{n-c} {n-c},{n} {n-a},{n}H{a}C{c},{n} 0,{n-c} 0,{n-a}V{a}C0,{c} {c},0 {a},0Z'
def lg(id,stops,x1=0,y1=0,x2=0,y2=1,u=False):
    s=''.join(f'<stop offset="{o}" stop-color="{c}"'+(f' stop-opacity="{a[0]}"' if a else '')+'/>' for o,c,*a in stops)
    return f'<linearGradient id="{id}" x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}"'+(' gradientUnits="userSpaceOnUse"' if u else '')+f'>{s}</linearGradient>'
def rg(id,stops,cx=.5,cy=.5,r=.5,u=False):
    s=''.join(f'<stop offset="{o}" stop-color="{c}"'+(f' stop-opacity="{a[0]}"' if a else '')+'/>' for o,c,*a in stops)
    return f'<radialGradient id="{id}" cx="{cx}" cy="{cy}" r="{r}"'+(' gradientUnits="userSpaceOnUse"' if u else '')+f'>{s}</radialGradient>'
def halo(G,sigma,paint,op,n=60,dy=0,reach=3.0):
    """A soft glow or shadow without a blur filter: the shape grown step by step, each step a little see-through."""
    # Steps of equal strength: very faint ones would be rounded to nothing and only
    # darken the picture, and a gradient painted too many times over itself shows its dithering.
    cx,cy,R,cr=G; f=lambda r: math.erfc(r/(math.sqrt(2)*sigma)); end=f(reach*sigma); prev=0; out=''
    n=max(8,min(n,round(op/(.018 if 'url' in paint else .012))))
    for i in range(1,n+1):
        want=(i-.5)/n; lo,hi=0,reach*sigma
        for _ in range(40):
            mid=(lo+hi)/2
            if (f(mid)-end)/(1-end)>want: lo=mid
            else: hi=mid
        a=min(.995,op*i/n); k=1-(1-a)/(1-prev); prev=a
        out+=f'<path d="{play(cx,cy,R+2*lo,cr+lo)}" opacity="{k:.4f}"/>'
    return f'<g transform="translate(0,{dy})" fill="{paint}">{out}</g>'

# ---- the parts the app can change (Settings > App Icon > Customise; read by ISAIconArt.swift)
class Art:
    def __init__(self,defs,glow,shape,light,outline,spot,accent): self.__dict__.update(locals())
    def body(self,bg=True): return (BG if bg else '')+f'<g id="art">{self.glow}<g id="shape">{self.shape}</g>{self.light}</g>'
def part(id,strength,b): return f'<g id="{id}" opacity="{strength}">{b}</g>'
def along(G,t):
    """The point t (0 to 1) round a rounded triangle, from its right corner over the top edge, and the direction there.
    ISAIconArt.edge does the same."""
    cx,cy,R,cr=G; h=R-2*cr; side=h*math.sqrt(3); arc=cr*math.radians(120); s=(t%1)*3*(side+arc)+arc/2
    i=int(s//(side+arc))%3; s-=(s//(side+arc))*(side+arc); a=(0,240,120)[i]
    c=lambda a:(cx+h*math.cos(math.radians(a)),cy+h*math.sin(math.radians(a)))
    if s<arc: n=a+60-math.degrees(s/cr); p=c(a); return p[0]+cr*math.cos(math.radians(n)),p[1]+cr*math.sin(math.radians(n)),n-90
    n=a-60; p,q=c(a),c(a-120); f=(s-arc)/side
    return p[0]+(q[0]-p[0])*f+cr*math.cos(math.radians(n)),p[1]+(q[1]-p[1])*f+cr*math.sin(math.radians(n)),n-90
def light(G,t,b):
    """Only the streak turns with the edge: macOS draws a round gradient that is turned with a hard edge."""
    x,y,a=along(G,t); return f'<g id="spot" transform="translate({x:.1f},{y:.1f})">{b.replace("TURN",f"{(a+90)%180-90:.1f}")}</g>'
def star(r): k=round(r*.035,1); return f'M0,{-r}C{k},{-k} {k},{-k} {r},0C{k},{k} {k},{k} 0,{r}C{-k},{k} {-k},{k} {-r},0C{-k},{-k} {-k},{-k} 0,{-r}Z'
GLINT=rg('fl',[(0,'#fff',.9),(.25,'#fff',.4),(1,'#fff',0)])
SPARKLE=f'<circle r="88" fill="url(#fl)"/><path d="{star(150)}" fill="#fff"/><path d="{star(80)}" transform="rotate(45)" fill="#fff" opacity=".8"/><circle r="16" fill="#fff"/>'

# ---- gems
def mix(a,b,t): return tuple(a[i]+(b[i]-a[i])*t for i in range(3))
def hx(c): c=c.lstrip('#'); return tuple(int(c[i:i+2],16) for i in (0,2,4))
def ramp(stops,v):
    v=max(0,min(1,v)); n=len(stops)-1; i=min(int(v*n),n-1); return '#%02x%02x%02x'%tuple(round(x) for x in mix(hx(stops[i]),hx(stops[i+1]),v*n-i))
PINK=['#4a0660','#8d0f8c','#d81b8c','#ff4fa6','#ff93cb','#ffd3ea','#ffffff']
BLUE=['#071a66','#0b3bb8','#1470ff','#3aa8ff','#86d6ff','#d3f3ff','#ffffff']
RUBY=['#3d0218','#86041f','#d10a2c','#ff3b48','#ff8078','#ffcabd','#ffffff']
EMER=['#013a33','#05695a','#079b74','#22cf8e','#7df0b8','#d3fde6','#ffffff']
DIAM=['#2d3561','#6673b0','#9fb0e4','#c9d6f8','#e6eeff','#f7faff','#ffffff']
AMET=['#1c0a5c','#3f1bb0','#6b35ee','#9565ff','#c0a2ff','#e7dcff','#ffffff']
C0=(474,512)
def ring(R,ch):
    c=[(C0[0]+R*math.cos(math.radians(a)),C0[1]+R*math.sin(math.radians(a))) for a in (0,120,240)]
    L=math.dist(c[0],c[1]); out=[]
    for i in range(3):
        prv,nxt=c[i-1],c[(i+1)%3]; f=ch/L
        out.append((tuple(c[i][k]+(prv[k]-c[i][k])*f for k in (0,1)),tuple(c[i][k]+(nxt[k]-c[i][k])*f for k in (0,1))))
    return c,out
lerp=lambda a,b,t:(a[0]+(b[0]-a[0])*t,a[1]+(b[1]-a[1])*t)
# sides: 0 lower-right edge (0->120), 1 left edge (120->240), 2 upper-right edge (240->0)
def shapes(cut):
    F=[]
    if cut=='step':
        # four tiers down to the table, each side one long clean facet, corners bevelled
        RR=[ring(438,92),ring(352,62),ring(268,34)]
        S=[[.40,.10,.80],[.62,.27,.97]]; K=[[.70,.12,.72],[.93,.36,.98]]
        for t in (0,1):
            a,b=RR[t][1],RR[t+1][1]
            for i in range(3):
                j=(i+1)%3
                F.append(([a[i][1],a[j][0],b[j][0],b[i][1]],S[t][i],i))
                F.append(([a[i][0],a[i][1],b[i][1],b[i][0]],K[t][i],3+i))
        T=RR[2][1]; tb=[p for c in T for p in c]; O=C0
        m=[lerp(T[i][1],T[(i+1)%3][0],.5) for i in range(3)]
        cn=[lerp(*T[i],.5) for i in range(3)]
        V=[.50,.30,.40,.66,.80,.58]   # floor of the stone seen through the table
        for i in range(3):
            F.append(([O,cn[i],T[i][1],m[i]],[.44,.34,.93][i],6)); F.append(([O,m[i],T[(i+1)%3][0],cn[(i+1)%3]],[.62,.80,.64][i],6))
    else:
        o,Oc=ring(438,70); n,Nc=ring(214,0.01); m=[lerp(o[i],o[(i+1)%3],.5) for i in range(3)]
        V=[(.50,.34,.42),(.05,.20,.13),(.80,.97,.72)]
        for i in range(3):
            j=(i+1)%3
            F.append(([o[i],m[i],n[i]],V[i][0],i)); F.append(([m[i],n[j],n[i]],V[i][1],i)); F.append(([m[i],o[j],n[j]],V[i][2],i))
        O=C0; mm=[lerp(n[i],n[(i+1)%3],.5) for i in range(3)]
        for i in range(3):
            F.append(([O,n[i],mm[i]],[.66,.52,1.0][i],6)); F.append(([O,mm[i],n[(i+1)%3]],[.44,.90,.78][i],6))
    return F
def outline(cut): 
    c,_=ring(438,0.01)
    return rp(c,58)
def stone(stops,cut,tint=None):
    d='';b='';lx,ly=math.cos(math.radians(-62)),math.sin(math.radians(-62))
    for i,(q,v,g) in enumerate(shapes(cut)):
        pr=[x*lx+y*ly for x,y in q]; a=q[pr.index(max(pr))]; c=q[pr.index(min(pr))]
        c0,c1=ramp(stops,v+.09),ramp(stops,v-.10)
        if tint and g in tint: c1='#%02x%02x%02x'%tuple(round(x) for x in mix(hx(c1),hx(tint[g][0]),tint[g][1]))
        d+=lg(f'f{i}',[(0,c0),(1,c1)],*[round(z,1) for z in (*a,*c)],True)
        D='M'+'L'.join('%.1f,%.1f'%z for z in q)+'Z'; b+=f'<path d="{D}" fill="url(#f{i})" stroke="url(#f{i})" stroke-width="1.5"/>'
    e=''.join('M'+'L'.join('%.1f,%.1f'%z for z in q)+'Z' for q,_,_ in shapes(cut))
    if cut=='step': T=ring(268,34)[1]; tb='M'+'L'.join('%.1f,%.1f'%p for c in T for p in c)+'Z'
    else: T=ring(214,.01)[0]; tb='M'+'L'.join('%.1f,%.1f'%p for p in T)+'Z'
    O=outline(cut)
    d+=f'<clipPath id="oc"><path d="{O}"/></clipPath><clipPath id="tc"><path d="{tb}"/></clipPath>'+lg('ed',[(0,'#fff',.95),(.5,'#fff',.45),(1,'#fff',.2)],0,0,.6,1)+lg('sw',[(0,'#fff',.6),(1,'#fff',.08)],0,0,.3,1)
    x0=C0[0]-150
    sw=f'<g clip-path="url(#tc)"><path d="M{x0+70},230H{x0+190}L{x0-30},800H{x0-150}ZM{x0+226},230H{x0+262}L{x0+42},800H{x0+6}Z" fill="url(#sw)"/></g>'
    return d,O,f'<g clip-path="url(#oc)">{b}{sw}<path d="{e}" fill="none" stroke="url(#ed)" stroke-width="3.6" stroke-linejoin="round"/><path d="{tb}" fill="none" stroke="#fff" stroke-opacity=".75" stroke-width="5" stroke-linejoin="round"/></g>'
def edge(O):
    """Light along the top edges, shade along the bottom ones."""
    return f'<g clip-path="url(#oc)"><path d="{O}" fill="none" stroke="url(#eg)" stroke-width="15" opacity=".5"/><path d="{O}" fill="none" stroke="url(#eg)" stroke-width="7"/></g>'
EG=lg('eg',[(0,'#fff',.95),(.45,'#fff',.35),(.6,'#000',.05),(1,'#000',.3)])
BG='<rect width="1024" height="1024" fill="url(#bg)"/>'
SPOT=.105
def ic(stops,bg,glow,shadow,cut='step',tint=None):
    d,O,b=stone(stops,cut,tint)
    if cut=='step':   # its corners are cut straight, not round
        P='M'+'L'.join('%.1f,%.1f'%q for v in ring(438,92)[1] for q in v)+'Z'; d=d.replace(O,P); b=b.replace(O,P); O=P
    d+=(rg('bg',bg,.46,.48,.72) if len(bg)>2 else lg('bg',bg))+EG
    G=(*C0,438,58)
    return Art(d+GLINT,part('glow',1,halo(G,64,glow,.275,dy=14)),halo(G,26,shadow,.225,n=40,dy=32)+b+edge(O),part('light',0,light(G,SPOT,SPARKLE)),G,SPOT,glow)
tp={2:('#ff9a5a',.35),1:('#5a2bff',.35),0:('#c01aa8',.25),6:('#ff8ad0',.15)}
GEMS={}
L=[(0,'#fdf5ff'),(1,'#d8c6f8')]
GEMS['Step cut']=ic(PINK,L,'#ff6fc0','#5a1080',tint=tp)
GEMS['Star cut']=ic(PINK,L,'#ff6fc0','#5a1080',cut='star',tint=tp)
GEMS['Velvet']=ic(PINK,[(0,'#7a1f80'),(.55,'#330b42'),(1,'#16041f')],'#ff3fa8','#000000',tint=tp)
GEMS['Sapphire']=ic(BLUE,[(0,'#1c3a94'),(.55,'#0b1546'),(1,'#050820')],'#2a8bff','#000000',tint={2:('#7af0ff',.4),1:('#4a1fd0',.5),0:('#1a3aff',.2)})
GEMS['Amethyst']=ic(AMET,[(0,'#f7f3ff'),(1,'#cbbcf7')],'#9a6bff','#24107a',tint={2:('#ff9ae0',.4),1:('#1a1a9c',.3),0:('#4a5bff',.35)})
GEMS['Diamond']=ic(DIAM,[(0,'#3a4178'),(.55,'#151a3a'),(1,'#080a1a')],'#8fa4ff','#000000',tint={2:('#ffb3dc',.6),1:('#5a4fd8',.35),0:('#4fd0f0',.55),3:('#ffd27a',.6),4:('#c07aff',.6),5:('#7ae8d0',.5),6:('#d8c8ff',.35)})
GEMS['Ruby']=ic(RUBY,[(0,'#fff5ee'),(1,'#f8cfbd')],'#ff5a5a','#6a0818',tint={2:('#ffb35a',.4),1:('#6a0a5a',.4)})
GEMS['Emerald']=ic(EMER,[(0,'#0e6a58'),(.55,'#053229'),(1,'#021612')],'#2ff0a0','#000000',tint={2:('#e8ff9a',.35),1:('#04306a',.4)})

# The first Gem, the app's own icon
FIRST=[
    ('M908,512L585.5,698.2L675.8,512Z', '#ff5fa8', 1),
    ('M585.5,698.2L675.8,512L379.1,683.3Z', '#e8409a', 1),
    ('M585.5,698.2L263,884.4L379.1,683.3Z', '#d61f86', 1),
    ('M263,884.4L263,512L379.1,683.3Z', '#8a1a9e', 1),
    ('M263,512L379.1,683.3L379.1,340.7Z', '#a024b4', 1),
    ('M263,512L263,139.6L379.1,340.7Z', '#b32bc0', 1),
    ('M263,139.6L585.5,325.8L379.1,340.7Z', '#ff9ad0', 1),
    ('M585.5,325.8L379.1,340.7L675.8,512Z', '#ffc0e2', 1),
    ('M585.5,325.8L908,512L675.8,512Z', '#ff7fc0', 1),
    ('M675.8,512L379.1,683.3L379.1,340.7Z', 'url(#t)', 1),
    ('M379.1,340.7L527.4,426.4L379.1,512Z', '#fff', 0.55),
]
def first():
    G=(478,512,430,54); O=play(*G)
    d=lg('bg',FIRST_BG)+lg('t',[(0,'#ffe3f2'),(1,'#ff6fb8')])+f'<clipPath id="oc"><path d="{O}"/></clipPath>'+EG+GLINT
    b=''.join(f'<path d="{p}" fill="{c}"'+(f' opacity="{o}"' if o<1 else '')+'/>' for p,c,o in FIRST)
    # Drawn without a glow; the app can turn one on.
    return Art(d,part('glow',0,halo(G,64,'#ff6fc0',.275,dy=14)),halo(G,26,'#4a1070',.2,n=40,dy=24)+f'<g clip-path="url(#oc)">{b}</g>'+edge(O),part('light',0,light(G,SPOT,SPARKLE)),G,SPOT,'#ff5fa8')
FIRST_BG=[(0,'#f3f0ff'),(1,'#cfc6f5')]

# ---- eclipses
TG=(486,512,356,72)
T=play(486,512,356,72)
def eclipse(bg,rim,line,face,wide,flare=None,far=(95,.5),near=(36,.85),tight=(9,.95),streak=True,front='',veil='',more='',fr=150,lw=9,rimv=(.9,0,.1,1)):
    d=(rg('bg',bg,.56,.45,.72) if len(bg)>2 else lg('bg',bg))+f'<clipPath id="oc"><path d="{T}"/></clipPath>'+more
    d+=lg('c',rim,*rimv)+lg('k',face)
    b=halo(TG,far[0],wide,far[1])+halo(TG,near[0],'url(#c)',near[1]*.8)+halo(TG,tight[0]*1.3,'url(#c)',tight[1]*.8,n=40)+veil
    shape=f'<path d="{T}" fill="none" stroke="{line}" stroke-width="{lw}"/><path d="{T}" fill="url(#k)"/>'+front
    f0,f1=flare or (rim[0][1],rim[1][1])
    d+=rg('fl',[(0,'#fff'),(.18,'#fff',.95),(.4,f0,.45),(.7,f1,.2),(1,f1,0)])+lg('st',[(0,'#fff',0),(.5,'#fff',.95),(1,'#fff',0)],0,0,1,0)
    l=f'<circle r="{fr}" fill="url(#fl)"/>'+('<g id="streak" transform="rotate(TURN)"><rect x="-250" y="-4" width="500" height="8" rx="4" fill="url(#st)"/></g>' if streak else '')
    return Art(d,part('glow',1,b),shape,part('light',1 if flare else 0,light(TG,SUN,l)),TG,SUN,rim[1][1])
SUN=min((i/2000 for i in range(700)),key=lambda t:math.dist(along(TG,t)[:2],(662,405)))   # where the light breaks through
BK=[(0,'#17131c'),(1,'#050408')]
ECLIPSES={}
ECLIPSES['Eclipse']=eclipse([(0,'#2a1310'),(.55,'#0d080f'),(1,'#050409')],[(0,'#fff6e0'),(.45,'#ffb347'),(1,'#ff4a1c')],'#fff3da',BK,'#ff5a1f',('#ffe2a8','#ff9a3c'))
# A: cold white light, no colour at all
ECLIPSES['Silver']=eclipse([(0,'#232a3c'),(.55,'#0b0e18'),(1,'#04050a')],[(0,'#ffffff'),(.45,'#dbe4f7'),(1,'#7f93bf')],'#ffffff',[(0,'#141822'),(1,'#040509')],'#8094c4',('#eef3ff','#a9bbe6'))
# B: only the edge facing the sun is lit
ECLIPSES['Crescent']=eclipse([(0,'#1b1420'),(.6,'#0a0810'),(1,'#040307')],[(0,'#fff4d6'),(.4,'#ffc45a'),(1,'#ff7a2a')],'url(#ln)',[(0,'#19141f'),(1,'#060509')],'#ff8a34',('#ffe9b8','#ffae4a'),far=(96,.5),near=(40,1),rimv=(.85,.02,.25,.95),streak=False,fr=165,
   veil='<rect width="1024" height="1024" fill="url(#vl)"/>',
   more=lg('ln',[(0,'#fff',1),(.45,'#ffe2a0',1),(.8,'#ffb055',.3),(1,'#ffb055',.22)],.85,.02,.25,.95)+lg('vl',[(.36,'#0a0810',0),(.54,'#0a0810',.5),(.7,'#0a0810',.95),(1,'#08060d',1)],.8,.1,.25,.85))
# C: a thick band of molten light, no flare
ECLIPSES['Ring of fire']=eclipse([(0,'#3a0d08'),(.55,'#150508'),(1,'#070205')],[(0,'#ffd24a'),(.5,'#ff8a1f'),(1,'#ff2a12')],'url(#c)',[(0,'#1a0a0c'),(1,'#070305')],'#ff3a10',None,far=(90,.6),near=(36,1),lw=64,
   front=f'<path d="{play(486,512,374,80)}" fill="none" stroke="#fff3c0" stroke-width="13" opacity=".92"/>')
ECLIPSES['Blue hour']=eclipse([(0,'#0d2450'),(.55,'#06102a'),(1,'#02050f')],[(0,'#f0fbff'),(.4,'#5cc8ff'),(1,'#1f5bff')],'#eefaff',[(0,'#0d1626'),(1,'#03060e')],'#1f6bff',('#bfe9ff','#3f9bff'))
ECLIPSES['Nebula']=eclipse([(0,'#34104e'),(.55,'#140724'),(1,'#07030f')],[(0,'#ffe3fb'),(.42,'#ff5fd0'),(1,'#6a3bff')],'#fff0fc',[(0,'#190f26'),(1,'#07040d')],'#a02aff',('#ffc8f4','#ff5fd0'))
ECLIPSES['Aurora']=eclipse([(0,'#08403a'),(.55,'#041a1e'),(1,'#02090c')],[(0,'#f2ffe0'),(.4,'#5dffa0'),(1,'#10b8c8')],'#f0ffee',[(0,'#0b1a1a'),(1,'#030908')],'#12c98a',('#d6ffd0','#4fffa8'))
# G: the moon itself turns red
ECLIPSES['Blood moon']=eclipse([(0,'#2c0a0e'),(.55,'#120509'),(1,'#060205')],[(0,'#ffd9c0'),(.4,'#ff6a4a'),(1,'#c4122a')],'#ffc9b0',[(0,'#f2553a'),(.5,'#a81c26'),(1,'#3e0614')],'#d0182a',('#ffe0c8','#ff7a50'))
# H: the same shape against a sunrise sky
ECLIPSES['Daybreak']=eclipse([(0,'#ffe9c2'),(.5,'#ffb98a'),(1,'#f0789a')],[(0,'#ffffff'),(.5,'#fff3c8'),(1,'#ffe0a0')],'#ffffff',[(0,'#4a2258'),(1,'#1d0d33')],'#fff2c0',('#fff6d8','#ffe9a8'),far=(80,.7),near=(34,.95))

# ---- files
def slug(family,name): return family if name==family.capitalize() else family+'-'+name.lower().replace(' ','-')
def svg(d,b,data=''): return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024"{data}><defs>{d}</defs>{b}</svg>\n'
def file(a):
    return svg(a.defs,a.body(),f' data-outline="{",".join(map(str,a.outline))}" data-spot="{a.spot}" data-accent="{a.accent}"')
def p3(c): return 'srgb:'+','.join('%.5f'%(v/255) for v in hx(c))+',1.00000'
def main():
    folder=ROOT/'ISAPlayer/AppIcons'; folder.mkdir(exist_ok=True)
    for f in folder.glob('*.svg'): f.unlink()
    gem=first()
    (folder/'gem.svg').write_text(file(gem))
    for family,icons in (('gem',GEMS),('eclipse',ECLIPSES)):
        for name,a in icons.items(): (folder/(slug(family,name)+'.svg')).write_text(file(a))
    # The bundle's own icon: macOS adds the shape and its edge light, so the artwork keeps its own light and shade.
    icon=ROOT/'ISAPlayer/ISAPlayer.icon'; (icon/'Assets').mkdir(exist_ok=True)
    for f in (icon/'Assets').glob('*.svg'): f.unlink()
    (icon/'Assets/gem.svg').write_text(svg(gem.defs,gem.shape))
    fill={'linear-gradient':[p3(FIRST_BG[0][1]),p3(FIRST_BG[1][1])]}
    (icon/'icon.json').write_text(json.dumps({
        'fill-specializations':[{'value':fill},{'appearance':'dark','value':fill}],
        'groups':[{'layers':[{'image-name':'gem.svg','name':'Gem','glass':False}],'shadow':{'kind':'none','opacity':0.5},
                   'specular':False,'translucency':{'enabled':False,'value':0.5}}],
        'supported-platforms':{'squares':'shared'}},indent=2)+'\n')
    S=squircle()
    (ROOT/'docs/images/icon.svg').write_text(svg(gem.defs+f'<clipPath id="sq"><path d="{S}"/></clipPath>',f'<g transform="translate(100,100) scale(.8047)" clip-path="url(#sq)">{BG+gem.shape}</g>'))
if __name__=='__main__': main()
