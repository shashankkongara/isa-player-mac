# src/fs.glsl and src/im.glsl -> ISAPlayer/ISAThemeShader.swift (Iron Man is a program of its own: `iron`)
import os
HERE=os.path.dirname(os.path.abspath(__file__));SRC=os.path.join(HERE,'..','src');APP=os.path.join(HERE,'..','..','..','ISAPlayer')
import re
s=open(os.path.join(SRC,'fs.glsl')).read().replace(' if(gm>1.5){imMain(px);return;}\n','')
raw=s
# Doom greens through the colour matrix (la.js)
def g(m):
    r,gg,b=map(float,m.groups())
    return '(GM*%s)'%m.group(0) if (gg>r*1.5 and gg>b*1.2 and gg>.005) else m.group(0)
s=re.sub(r'vec3\(([\d.]+),([\d.]+),([\d.]+)\)',g,s)
i=s.index('const float PI'); body=s[i:]
j=body.index('float h21'); body=body[j:]
body=body.replace('const mat2 RT=mat2(.8,.6,-.6,.8);\n','')
body=re.sub(r'\bout float (\w+)',r'thread float& \1',body)
body=re.sub(r'\binout (vec3|float) (\w+)',r'thread \1& \2',body)
# comments kept out: the Swift file has its own
body=re.sub(r'/\*.*?\*/\n?','',body,flags=re.S)
body=re.sub(r'\bmod\(','glmod(',body); body=re.sub(r'\batan\(','glatan(',body)
body=re.sub(r'(?<!gl)\bpow\(','glpow(',body); body=re.sub(r'\bsmoothstep\(','glstep(',body)
body=body.replace('texture2D(filmB,uv0).rgb*shade','back0')
# controls above the timeline (the info bar's title line) keep their effects too
body=body.replace('float cm=(1.-glstep(mg*.45,mg,ds))*glstep(sy+5.,sy+11.,PX.y);','float cm=(1.-glstep(mg*.45,mg,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y));')
body=body.replace('float cmL=(1.-glstep(mg,mg+30.,ds))*glstep(sy-6.,sy+10.,PX.y);','float cmL=(1.-glstep(mg,mg+30.,ds))*(c.y<sy?1.:glstep(sy-6.,sy+10.,PX.y));')
body=body.replace('float cm=(1.-glstep(-2.5,0.,ds))*glstep(sy+5.,sy+11.,PX.y)','float cm=(1.-glstep(-2.5,0.,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y))')
k=body.index('*clipY*min(1.,a*1.7)')
body=body.replace(' vec4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,idl=H4.w;\n',' vec4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,idl=H4.w;float clipY=c.y<sy?1.:clipT;\n',1)
body=body.replace(' float clipY=glstep(sy+6.,sy+16.,px.y);',' float clipT=glstep(sy+6.,sy+16.,px.y);')
# main
body=body.replace('void main(){\n vec2 px=vec2(gl_FragCoord.x/k,res.y-gl_FragCoord.y/k);bool G=gm<.5;\n vec2 uv0=px/res;','vec4 paint(vec2 px,vec4 fr){\n bool G=gm<.5;')
a=body.index(' float scr=glstep('); b=body.index('\n',a); body=body[:a]+' vec3 back0=vec3(.022,.021,.02);'+body[b:]
e=body.index(' vec2 uv=uv0+shk/res;'); f=body.index(' vec3 fc=vec3(0.);float fd=0.;')
body=body[:e]+' vec3 col=lightCol*light*.075;float A=0.;\n'+body[f:]
c=body.index(' col=mix(col,smC*(1.+lightCol*light*.6),smA)+smE;')
body=body[:c]+''' /* the film is not here: col is light already multiplied by its cover A, so every mix also moves A */
 smA=clamp(smA,0.,1.);engA=clamp(engA,0.,1.);
 col=mix(col,smC*(1.+lightCol*light*.6),smA)+smE;A=mix(A,1.,smA);
 float over=mCov*glstep(.5,3.5,mIn);
 float dk=clamp(fd*(G?.12:.05)+fd2*.1,0.,1.);col=col*(1.-dk)+fc+fc2;A=1.-(1.-A)*(1.-dk);
 if(mCov>0.){vec3 bc=mCol*(1.+lightCol*light*(G?1.6:.2))+mEm;col=mix(col,bc*(1.-fd2*.25)+fc2+fc*(1.-over*.45),mCov);A=mix(A,max(A,.93),mCov);}
 if(sCov>0.){col=mix(col,sCol*(1.+lightCol*light*1.2),sCov);A=mix(A,1.,sCov);}col+=sEm*max(sCov,.0)+addE;
 if(sCov>0.)col+=(fc+fc2)*sCov*.85;
 float vl=G?max(mCov,sCov)*.3:max(mCov*.85,sCov*.12);col=mix(col,smC,smA*vl)+smE*vl*.5;A=mix(A,1.,smA*vl);
 col=mix(col,(GM*vec3(.006,.01,.008)),engA)+engE;A=mix(A,1.,engA);
 col+=(h21(px+fract(tm*7.))-.5)/180.*min(1.,A+dot(col,vec3(1.)));
 col=clamp(col,0.,1.);
 /* the drawn layer (sparks, chains, lightning, glyphs) lies over it */
 col=col*(1.-fr.a)+fr.rgb;A=A*(1.-fr.a)+fr.a;
 return vec4(clamp(col,0.,1.),clamp(A,0.,1.));
}'''
# outlines keep a two pixel edge however large the control is drawn (they are one design unit wide in the studio)
body=re.sub(r'\bclamp\(\.5-(d|bd|ds|dk|railD),0\.,1\.\)',r'clamp(.5-\1*ka,0.,1.)',body)
body=re.sub(r'\bclamp\((\w+)\+\.5-(\w+),0\.,1\.\)',r'clamp((\1-\2)*ka+.5,0.,1.)',body)
for n in '234': body=re.sub(r'\bvec%s\b'%n,'float'+n,body)
body=re.sub(r'\bmat2\b','float2x2',body)
body=re.sub(r'([;{\n ])(float|float2|float3) (h21|h22|n2|fbm|fbm3|vor|sdRR|sdSeg|bbP|bbF|fxCol|arcCov|perim|fuelRect|fuelCirc|fz|runeD|trHeat|soulF|grE|eo3|trHeadX|paint)\(',r'\1\2 \3(',body)
arr='bR bA bB bC bD bE bF bG bH bI'.split()
v4='sk kn tr ptr o1 o2 o3 o4 o5 o6 pe pw LC sq sq2'.split()
U='struct ThemeU{\n'+''.join(' float4 %s[16];'%n for n in arr)+'\n float4 cR[4];float4 cP[4];\n '+''.join('float4 %s;'%n for n in v4)+'\n float3x3 GM;float2 res;float k;float tm;float gm;float rm;\n};\n'
fx='struct ThemeFX{\n '+''.join('constant float4* %s;'%n for n in arr+['cR','cP'])+'\n '+''.join('float4 %s;'%n for n in v4)+'\n float3x3 GM;float2 res;float tm,gm,rm;float ka;\n ThemeFX(constant ThemeU& u):'+','.join('%s(u.%s)'%(n,n) for n in arr+['cR','cP']+v4+['GM','res','tm','gm','rm'])+',ka(max(1.,u.k*.5)){}\n'
head='''#include <metal_stdlib>
using namespace metal;
constant float PI=3.14159265;constant float TAU=6.2831853;
constant float2x2 RT=float2x2(float2(.8,.6),float2(-.6,.8));
static inline float glmod(float a,float b){return a-b*floor(a/b);}
static inline float2 glmod(float2 a,float2 b){return a-b*floor(a/b);}
static inline float glatan(float y,float x){return atan2(y,x);}
static inline float glpow(float a,float b){return powr(abs(a),b);}
static inline float3 glpow(float3 a,float3 b){return powr(abs(a),b);}
static inline float glstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t);}
'''
tail='''
};
struct ThemeV{float4 pos [[position]];};
vertex ThemeV themeVertex(uint i [[vertex_id]]){float2 p=float2((i&1)?1.:-1.,(i&2)?1.:-1.);ThemeV o;o.pos=float4(p,0.,1.);return o;}
fragment float4 themeFragment(ThemeV in [[stage_in]],constant ThemeU& u [[buffer(0)]],texture2d<float> front [[texture(0)]]){
 ThemeFX fx(u);float4 fr=front.read(uint2(in.pos.xy));return fx.paint(in.pos.xy/u.k,fr);}
/* Large screens: smoke and glow alone at fewer pixels, laid out under the drawn layer; then the controls' own areas at full sharpness. */
fragment float4 themeSoft(ThemeV in [[stage_in]],constant ThemeU& u [[buffer(0)]]){ThemeFX fx(u);return fx.paint(in.pos.xy/u.k,float4(0.));}
fragment float4 themeOver(ThemeV in [[stage_in]],constant float2& size [[buffer(0)]],texture2d<float> front [[texture(0)]],texture2d<float> soft [[texture(1)]]){
 constexpr sampler s(filter::linear,address::clamp_to_edge);float4 c=soft.sample(s,in.pos.xy/size),fr=front.read(uint2(in.pos.xy));return c*(1.-fr.a)+fr;}
vertex ThemeV themeArea(uint i [[vertex_id]],uint n [[instance_id]],constant float4* area [[buffer(0)]]){
 float4 r=area[n];float2 p=r.xy+r.zw*float2(i&1,(i>>1)&1);ThemeV o;o.pos=float4(p.x*2.-1.,1.-p.y*2.,0.,1.);return o;}
'''
msl=head+U+fx+body+tail

# ---- Iron Man: im.glsl with the few helpers it needs from fs.glsl
def once(t,a,b,n=1):
    assert t.count(a)==n,(t.count(a),a[:90]); return t.replace(a,b)
im=open(os.path.join(SRC,'im.glsl')).read()
def helper(sig):
    i=raw.index(sig); j=raw.index('{',i); d=0
    while True:
        d+={'{':1,'}':-1}.get(raw[j],0); j+=1
        if d==0: return raw[i:j]+'\n'
im=''.join(helper(x) for x in ['float h21(','vec2 h22(','float n2(','float fbm3(','float sdRR(','vec3 bbP(','vec3 bbF(','vec3 fxCol(','float trHeat('])+im
im=re.sub(r'/\*.*?\*/','',im,flags=re.S)
im=re.sub(r'const vec3 (IML|IMA)=[^;]*;\s*','',im)
# the film is never read: what the lacquer mirrors at its edges is a dim room
im,n=re.subn(r'texture2D\(filmB,clamp\(\((?:[^()]|\((?:[^()]|\([^()]*\))*\))*\)[^;]*?,0\.,1\.\)\)\.rgb','vec3(.085,.09,.1)',im); assert n>=3,n
im=re.sub(r'\bout (vec\d|float) (\w+)',r'thread \1& \2',im)
im=re.sub(r'\binout (vec\d|float) (\w+)',r'thread \1& \2',im)
for a,b in [('mod','glmod'),('atan','glatan'),('pow','glpow'),('smoothstep','glstep'),('inversesqrt','rsqrt')]: im=re.sub(r'\b%s\('%a,b+'(',im)
im=re.sub(r'\bmat2\((\w+),(\w+),(-\w+),(\w+)\)',r'float2x2(float2(\1,\2),float2(\3,\4))',im)
# controls above the timeline (the info bar's title line) keep their effects too
im=once(im,'float cm=(1.-glstep(mg*.4,mg,ds))*glstep(sy+5.,sy+11.,PX.y);','float cm=(1.-glstep(mg*.4,mg,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y));')
im=once(im,'void imMain(vec2 px){','vec4 paint(vec2 px,vec4 fr){')
i=im.index(' vec2 uv0=px/res;'); j=im.index(' float sy=sk.y'); im=im[:i]+im[j:]
c=im.index(' vec2 uv=uv0+dspF/res;'); e=im.index(' if(imLC>.001)')
im=im[:c]+""" /* the film is not here: col is light already multiplied by its cover A */
 vec3 col=LC.rgb*light*.065;float A=clamp(shadow*.55,0.,1.);
 if(mCov>0.){vec3 bc=mCol*(1.+LC.rgb*light*.25)+mEm;col=mix(col,bc,mCov);A=mix(A,1.,mCov);}
 if(sCov>0.){col=mix(col,sCol,sCov);A=mix(A,1.,sCov);}col+=sEm*sCov+addE;
"""+im[e:]
g=im.index(' col+=(h21(px+fract(tm*7.))-.5)/180.;')
im=im[:g]+""" col+=(h21(px+fract(tm*7.))-.5)/180.*min(1.,A+dot(col,vec3(1.)));
 col=clamp(col,0.,1.);
 col=col*(1.-fr.a)+fr.rgb;A=A*(1.-fr.a)+fr.a;
 return vec4(clamp(col,0.,1.),clamp(A,0.,1.));
}"""
# flake is one design unit wide in the studio: round grains instead of squares where there are more pixels
im=once(im,'float fl=step(.986,fh.x)','float gr=grain(p*1.6);float fl=gr*step(.986,fh.x)')
im=once(im,'col+=vec3(1.)*step(.955,fh.x)*gb','col+=vec3(1.)*gr*step(.955,fh.x)*gb')
im,n=re.subn(r'(float2|vec2) fh=h22\(floor\((\w\*1\.\d)\)([^;]*);float fk=step','\\1 fh=h22(floor(\\2)\\3;float fk=grain(\\2)*step',im); assert n==2,n
im='float grain(vec2 p){float r=length(fract(p)-.5);return mix(1.,(1.-glstep(.18,.5,r))*1.7,clamp(ka*1.4-1.4,0.,1.));}\n'+im
im=re.sub(r'\bclamp\(\.5-(d|bd|railD|nb),0\.,1\.\)',r'clamp(.5-\1*ka,0.,1.)',im)
for n in '234': im=re.sub(r'\bvec%s\b'%n,'float'+n,im)
im=re.sub(r'\n\s*\n+','\n',im)
iron=head+"constant float3 IML=float3(-.39,-.78,.49);constant float3 IMA=float3(-.2,-.6,.775);\n"+U+fx+im+tail

open(os.path.join(APP,'ISAThemeShader.swift'),'w').write('''//
//  ISAThemeShader.swift
//  ISA Player
//
//  The GPU half of the character themes (Ghost Rider, Doom, Iron Man): the controls' material, fire, smoke and
//  every effect that is not drawn by ISAThemeEngine's canvas. `iron` is Iron Man's armour, a program of
//  its own with the same inputs. Drawn over the bar's own area, in design
//  points (y down), giving premultiplied colour over nothing: the film is never read, copied or blurred.
//  Compiled when first used, like Isa's orb.
//
//  Uniforms are packed by ISAThemeView. Per control i: bR frame, bA (corner, hover, fire, heat),
//  bB (press point, spread, kind 0 plate 1 ring 2 play 3 flush 4 timeline 5 volume), bC (press, spin, pass, char),
//  bD (on, start angle, sweep, direction), bE (effect, its time, side, light), bG (strength, reach, glow, smoke),
//  bH (the effect's own dials, idle), bI (own colour).
//

enum ISAThemeShader {
  static let source = #"""
'''+msl+'''"""#

  static let iron = #"""
'''+iron+'''"""#
}
''')
