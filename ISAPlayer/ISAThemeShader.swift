//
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
#include <metal_stdlib>
using namespace metal;
constant float PI=3.14159265;constant float TAU=6.2831853;
constant float2x2 RT=float2x2(float2(.8,.6),float2(-.6,.8));
static inline float glmod(float a,float b){return a-b*floor(a/b);}
static inline float2 glmod(float2 a,float2 b){return a-b*floor(a/b);}
static inline float glatan(float y,float x){return atan2(y,x);}
static inline float glpow(float a,float b){return powr(abs(a),b);}
static inline float3 glpow(float3 a,float3 b){return powr(abs(a),b);}
static inline float glstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t);}
struct ThemeU{
 float4 bR[16]; float4 bA[16]; float4 bB[16]; float4 bC[16]; float4 bD[16]; float4 bE[16]; float4 bF[16]; float4 bG[16]; float4 bH[16]; float4 bI[16];
 float4 cR[4];float4 cP[4];
 float4 sk;float4 kn;float4 tr;float4 ptr;float4 o1;float4 o2;float4 o3;float4 o4;float4 o5;float4 o6;float4 pe;float4 pw;float4 LC;float4 sq;float4 sq2;
 float3x3 GM;float2 res;float k;float tm;float gm;float rm;
};
struct ThemeFX{
 constant float4* bR;constant float4* bA;constant float4* bB;constant float4* bC;constant float4* bD;constant float4* bE;constant float4* bF;constant float4* bG;constant float4* bH;constant float4* bI;constant float4* cR;constant float4* cP;
 float4 sk;float4 kn;float4 tr;float4 ptr;float4 o1;float4 o2;float4 o3;float4 o4;float4 o5;float4 o6;float4 pe;float4 pw;float4 LC;float4 sq;float4 sq2;
 float3x3 GM;float2 res;float tm,gm,rm;float ka;
 ThemeFX(constant ThemeU& u):bR(u.bR),bA(u.bA),bB(u.bB),bC(u.bC),bD(u.bD),bE(u.bE),bF(u.bF),bG(u.bG),bH(u.bH),bI(u.bI),cR(u.cR),cP(u.cP),sk(u.sk),kn(u.kn),tr(u.tr),ptr(u.ptr),o1(u.o1),o2(u.o2),o3(u.o3),o4(u.o4),o5(u.o5),o6(u.o6),pe(u.pe),pw(u.pw),LC(u.LC),sq(u.sq),sq2(u.sq2),GM(u.GM),res(u.res),tm(u.tm),gm(u.gm),rm(u.rm),ka(max(1.,u.k*.5)){}
float h21(float2 p){float3 p3=fract(float3(p.xyx)*.1031);p3+=dot(p3,p3.yzx+33.33);return fract((p3.x+p3.y)*p3.z);}
float2 h22(float2 p){float3 p3=fract(float3(p.xyx)*float3(.1031,.1030,.0973));p3+=dot(p3,p3.yzx+33.33);return fract((p3.xx+p3.yz)*p3.zy);}
float n2(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h21(i),h21(i+float2(1,0)),f.x),mix(h21(i+float2(0,1)),h21(i+float2(1,1)),f.x),f.y);}
float fbm(float2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*n2(p);p=RT*p*2.02+float2(1.7,9.2);a*=.5;}return v/.97;}
float fbm3(float2 p){float v=0.,a=.5;for(int i=0;i<3;i++){v+=a*n2(p);p=RT*p*2.03+float2(3.1,1.7);a*=.5;}return v/.875;}
float2 vor(float2 p){float2 i=floor(p),f=fract(p);float d1=8.,d2=8.;for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){float2 g=float2(float(x),float(y));float2 o=h22(i+g);float d=length(g+o-f);if(d<d1){d2=d1;d1=d;}else if(d<d2)d2=d;}return float2(d1,d2);}
float sdRR(float2 p,float2 c,float2 hs,float r){float2 q=abs(p-c)-hs+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
float sdSeg(float2 p,float2 a,float2 b){float2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
float3 bbP(float T,float3 e,float3 w,float s){T=max(T,0.);return 1.-exp(-s*w*glpow(float3(T)+1e-6,e));}
float3 bbF(float T){return bbP(T,pe.xyz,pw.xyz,pe.w);}
float3 fxCol(float3 de,float4 I){if(I.w<.5)return de;float L=max(max(de.r,de.g),de.b);if(L<=1e-4)return de;float T=sqrt(-log(1.-min(L,.985))/7.);return bbP(T,I.xyz,float3(1.),7.)*max(1.,L/.985);}
float arcCov(float th,float a0,float sw,float dir){if(sw>.995)return 1.;float cen=a0+dir*sw*PI;float hw=sw*PI;float ad=abs(glmod(th-cen+PI,TAU)-PI);return glstep(hw+.42,hw-.08,ad);}
float perim(float2 p,float2 c,float2 hs){float2 q=p-c;float W=hs.x*2.,H=hs.y*2.;float dt=abs(q.y+hs.y),db=abs(q.y-hs.y),dl=abs(q.x+hs.x),dr=abs(q.x-hs.x);float m=min(min(dt,db),min(dl,dr));
 if(m==dt)return clamp(q.x+hs.x,0.,W);if(m==dr)return W+clamp(q.y+hs.y,0.,H);if(m==db)return W+H+clamp(hs.x-q.x,0.,W);return 2.*W+H+clamp(hs.y-q.y,0.,H);}
float fuelRect(float2 p,float2 c,float2 hs,float r,float Ls,float Lu,float d){float dx=abs(p.x-c.x),top=c.y-hs.y,yt,o=0.;
 if(dx<hs.x-r)yt=top;else if(dx<hs.x){float e=dx-(hs.x-r);yt=top+r-sqrt(max(r*r-e*e,0.));}else{o=dx-hs.x;yt=top+r;}
 float h=yt-p.y;if(h>0.)return clamp(1.-o/Ls,0.,1.)*(1.-glpow(clamp(h/Lu,0.,1.),1.5));
 if(d>0.)return clamp(1.-d/Ls,0.,1.)*glstep(c.y+hs.y*.3,c.y-hs.y*.5,p.y);
 return glstep(-5.,0.,d)*glstep(c.y,c.y-hs.y*.7,p.y);}
float fuelCirc(float2 p,float2 c,float R,float Ls,float Lu,float inner,thread float& ang){float2 q=p-c;float d=length(q)-R;float f;
 if(abs(q.x)<R){float yt=-sqrt(R*R-q.x*q.x);float h=yt-q.y;if(h>0.){f=1.-glpow(clamp(h/Lu,0.,1.),1.5);ang=glatan(yt,q.x);}else{f=d>0.?clamp(1.-d/Ls,0.,1.):glstep(-inner,0.,d);ang=glatan(q.y,q.x);}}
 else{float o=abs(q.x)-R;f=clamp(1.-o/Ls,0.,1.)*(q.y<0.?1.-glpow(clamp(-q.y/Lu,0.,1.),1.5):clamp(1.-d/Ls,0.,1.));ang=glatan(q.y,q.x);}
 return f*mix(.3,1.,glstep(R*.5,-R*.3,q.y));}
float fz(float a){return glstep(0.,.14,a);}
float runeD(float2 p,float id){float d=9.;float h=h21(float2(id,7.1)),g=h21(float2(id,3.3)),e=h21(float2(id,9.7));
 if(h>.25)d=min(d,sdSeg(p,float2(0.,-2.6),float2(0.,2.6)));else d=min(d,min(sdSeg(p,float2(0.,-2.6),float2(1.5,0.)),sdSeg(p,float2(1.5,0.),float2(0.,2.6))));
 if(g<.33)d=min(d,sdSeg(p,float2(0.,-1.),float2(1.6,-2.6)));else if(g<.66)d=min(d,sdSeg(p,float2(0.,-.4),float2(-1.6,-2.2)));else d=min(d,sdSeg(p,float2(-1.5,-1.),float2(1.5,-1.)));
 if(e<.4)d=min(d,sdSeg(p,float2(0.,.8),float2(1.6,2.4)));else if(e<.75)d=min(d,sdSeg(p,float2(0.,1.2),float2(-1.5,2.6)));
 return d;}
float trHeat(float x){if(tr.w<.5)return 0.;float L=tr.y-tr.x;if(abs(L)<1.)return 0.;float u=(x-tr.x)/L;if(u<-.01||u>1.01)return 0.;u=clamp(u,0.,1.);
 float tp=.5*(1.-glpow(1.-u,1./3.));float since=tr.z-tp;if(since<0.)return 0.;float tau=.42+.3*h21(float2(floor(x/12.),5.));return glstep(0.,.04,since)*exp(-since/tau)*(.38+.62*glpow(u,.8))*glstep(0.,.12,u);}
float3 soulF(float T){T=max(T,0.);return 1.-exp(-6.5*float3(glpow(T,3.4)*.85,glpow(T,2.3),glpow(T,1.5)*1.1));}
float3 grE(float T){return (o1.x>1.5&&o1.x<2.5)?soulF(T*.95):bbF(T);}
float eo3(float x){x=clamp(x,0.,1.);return 1.-glpow(1.-x,3.);}
void grAct(float act,float at,float2 p,float wd,float wp,float bm,float bpz,float rimD,float inm,float dist,float md,float sd2,float sid,float seed,float4 P,thread float3& col,thread float3& em,thread float& cov){
 if(at<0.)return;
 if(act<1.5){float since=at-wp*.13/P.y;float ht=since>0.?glstep(0.,.02,since)*exp(-since/.7)*P.x:0.;
  float lk=floor(sid/6.5);float lx=sid-(lk+.5)*6.5;float ld=glmod(lk,2.)<.5?abs(length(float2(lx/3.3,wd/1.9))-1.)*1.9-.55:max(abs(lx)-3.6,abs(wd)-.55);
  float imp=(1.-glstep(-.2,.6,ld))*.16;float wn=.75+.5*n2(float2(sid/5.,seed));float band=exp(-glpow(wd/(2.+.8*wn),2.))*wn;
  float on=step(0.,since);col*=1.-(.45*band+.2*imp)*on*exp(-max(at-1.,0.)/3.);
  em+=bbF(.42+.32*ht)*(band*.9+imp)*ht*1.6+bbF(.34)*band*on*.45*exp(-at/1.6);}
 else if(act<2.5){float ring=exp(-glpow((dist-md*P.z*eo3(at/.5))/3.2,2.))*exp(-at/.36);float spot=exp(-dist/6.)*(exp(-at/.15)*.7+.3*exp(-at/.5));
  float sc=exp(-dist/(md*.2*P.z))*min(at*10.,1.)*P.x;col*=1.-.45*sc*exp(-at/3.);
  float cr=1.-glstep(.02,.08,vor(p/3.6+seed).y-vor(p/3.6+seed).x);
  em+=bbF(.5)*ring*.7*exp(-dist/(md*.5))+bbF(.95)*spot*1.6+bbF(.44)*sc*sc*cr*exp(-at/1.2)*1.4+bbF(.38)*sc*exp(-at/.9)*.3;}
 else if(act<3.5){float Tb=at<.06?at/.06:exp(-(at-.06)/1.25);float irr=.55+.6*fbm3(p/4.+seed);float rim=exp(-glpow(rimD/(.7+.5*irr),2.))*irr;
  col*=1.-.38*inm*min(at*8.,1.)*exp(-at/6.);col*=1.-.3*exp(-glpow(rimD/1.6,2.))*min(at*8.,1.)*exp(-at/6.);
  em+=bbF(.28+.5*Tb*irr)*rim*Tb*1.5+bbF(.3)*exp(-rimD/2.4)*Tb*.3;}
 else if(act<4.5){float s=clamp(bpz,0.,1.);float ok=step(0.,bpz)*step(bpz,1.);
    float hT=.38/P.y;float hp=at<hT?1.-glpow(1.-at/hT,2.):1.;float ds=s-hp;float tap=clamp(1.+ds/.85,0.,1.);
  float eN=n2(float2(sid/6.,seed))-.5,eF=fbm3(float2(sid/2.6,seed+3.))-.5;
  float smc=P.w>1.?(P.w>100.?1.6:clamp(80./P.w,1.,1.7)):1.;float wdN=wd+eN*2.6+eF*1.6;float th=(.9+2.5*tap*tap)*P.x*smc;
  float m=1.-glstep(th*.45,th+1.2,abs(wdN-.6*eN));
  m*=.55+.45*glstep(.25,.62,fbm3(float2(sid/4.5,wd/1.6)+seed));if(P.w>100.)m*=.72+.28*glstep(.3,.6,abs(fract(sid/3.4+wd*.22)-.5)*2.);
  float lead=1.-glstep(-.04,.012,ds+eF*.03);m*=lead*ok*glstep(0.,.12,s+eF*.05);
  float laid=m*(1.-glstep(1.8,2.8,at));
  col=mix(col,float3(.008,.006,.006),laid*.88);
  float since=max(-ds,0.)*.42+max(at-hT,0.)*step(.999,hp);float ht=exp(-since/(.38*smc*smc));
  float W=max(md*1.25,30.);float ov=exp(-(glpow(ds*W/(3.8*smc),2.)+glpow((wd+eN)/(2.2*smc),2.)))*step(at,.5)*glstep(0.,.02,at);float cf=glstep(0.,8.,rimD+3.)*glstep(0.,8.,min(s,1.-s)*W+2.);ov*=cf;
  col=mix(col,float3(.03,.028,.027),m*(1.-laid)*.6*step(1.2,smc));em+=bbF(.26+.42*ht)*m*ht*(1.2+.5*(smc-1.))+bbF(.88)*ov*1.15+bbF(.5)*exp(-(glpow(ds*W/9.,2.)+glpow(wd/4.5,2.)))*step(at,.5)*.25*cf+bbF(.3)*m*(1.-glstep(.6,1.,m))*.18*exp(-max(at-1.,0.)/1.2);}
 else if(act<5.5){float env=glstep(0.,.15,at)*exp(-max(at-.7,0.)/.7);em+=bbF(.42+.2*env)*exp(-sd2/1.8)*env*.8+bbF(.3)*inm*env*.12;}
 else{float a2=at<1.2?at:1.2+(at-1.2)*P.y;float f=a2<.8?glstep(.02,.65,a2):a2<1.2?1.:1.-glstep(1.2,2.05,a2);float asc=P.w>1.?clamp(P.w/90.,.5,1.):1.;
  float cz=glstep(4.*asc,13.*asc,sd2)*inm;float nA=.44*fbm3(p/(5.5*asc)+seed)+.2*fbm3(p/(1.7*asc)+seed*2.)+.36*(1.-clamp(dist/(md*P.z),0.,1.))*(1.-cz);float thr=.97-f*.8+.42*cz;
  float gone=glstep(thr,thr+.02,nA);float ash=glstep(thr-.17,thr,nA)*(1.-gone);float e=exp(-glpow((nA-thr)/(.014/asc),2.))*glstep(0.,.06,f);
  col=mix(col,float3(.26,.25,.235)*(.55+.5*n2(p*.9/asc)),ash*.92);em*=1.-gone;em+=(bbF(at<1.2?.52:.58)*e*(1.8+.8*(1.-asc))+bbF(.34)*glstep(thr-.08,thr,nA)*(1.-gone)*.5)*(1.-.75*cz);cov*=1.-gone;}
}
float trHeadX(){return tr.x+(tr.y-tr.x)*(1.-glpow(1.-clamp(tr.z/.5,0.,1.),3.));}
float4 paint(float2 px,float4 fr){
 bool G=gm<.5;
 float3 back0=float3(.022,.021,.02);
 float3 lightCol=LC.rgb;
 float sy=sk.y,x0=sk.x,x1=sk.x+sk.z,pX=sk.w;
 float clipT=glstep(sy+6.,sy+16.,px.y);
 float fuel=0.,bfuel=0.,light=0.,haze=0.,fS=1.;float4 fI=float4(0.);float2 shk=float2(0.);float3 cTn=float3(1.);float3 fc2=float3(0.);float fd2=0.;float3 mCol=float3(0.),mEm=float3(0.),addE=float3(0.);float mCov=0.,mIn=0.;float engA=0.;float3 engE=float3(0.);
  float amt=G?o2.w:o4.x;bool smk=amt>.001&&rm<.5;float Hs=G?15.+9.*o2.w:o6.x+6.*o4.x;float srcS=0.,srcH=0.;
  float2 dsp=float2(0.);
 if(rm<.5)for(int i=0;i<16;i++){float4 E=bE[i];if(abs(E.x-12.)>.5||E.y<0.||E.y>1.6)continue;float4 R=bR[i];float2 hs=R.zw*.5,c=R.xy+hs;float kind=bB[i].w;bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;
  float ds=circ?length(px-c)-rad:sdRR(px,c,hs,bA[i].x);if(ds>10.)continue;
  float2 ip=circ?c:R.xy+float2(bB[i].x,hs.y);float dI=length(px-ip);float2 nq=(px-ip)/max(dI,1.);float St=bG[i].x,Rc=bG[i].y;float mR=(circ?rad*2.:max(R.z,R.w*1.6))*(.6+.5*Rc);float nr=floor(bH[i].x+.5);
  for(int j=0;j<3;j++){if(float(j)>=nr)break;float tj=E.y-float(j)*.17;if(tj<0.)continue;float Rj=mR*(1.-glpow(1.-clamp(tj/.8,0.,1.),2.2));float fade=(1.-glstep(.3,.9,tj))*glstep(0.,.05,tj);float wv=dI-Rj;float wl=4.+2.*Rc;float prof=wv*exp(-glpow(wv/wl,2.))/wl;
   dsp+=nq*prof*5.*min(St,1.6)*fade*(1.-.22*float(j))*(1.-glstep(1.,9.,ds));}
  float inS=1.-glstep(-1.,4.,ds);float swp=clamp((E.y-.04)/.5,0.,1.);float xs=circ?c.x+rad*(2.*swp-1.):R.x+R.z*swp;float ln=exp(-glpow((px.x-xs+3.*sin(px.y*.2+E.y*14.))/5.,2.))*glstep(0.,.05,E.y-.04)*(1.-glstep(.45,.6,E.y));
  dsp.x+=(px.x-xs)/5.*exp(-glpow((px.x-xs)/5.,2.))*4.5*min(St,1.6)*glstep(0.,.05,E.y-.04)*(1.-glstep(.45,.6,E.y))*inS;
  float wb=glstep(.05,.18,E.y)*exp(-max(E.y-.35,0.)/(.25+.4*bH[i].y))*min(St,1.6)*inS;dsp+=float2(sin(px.y*1.1+E.y*34.+sin(px.x*.21)*2.)*1.7,sin(px.x*.33-E.y*26.)*1.)*wb*(.6+.4*bH[i].y);
  float af2=glstep(.03,.2,E.y)*exp(-max(E.y-.45,0.)/.5);dsp+=(float2(fbm3(px/3.5+float2(E.y*9.,0.)),fbm3(px/3.5+float2(4.,E.y*9.)))-.5)*3.4*af2*min(St,1.6)*(1.-glstep(-1.,4.,ds));}
 float2 px0=px;px=px0+dsp;
 float2 PX=px;
  for(int j=0;j<4;j++){float4 Q=cR[j];if(Q.z<=0.)continue;float2 hs=Q.zw*.5,c=Q.xy+hs;float2 ad=abs(px-c)-hs;if(ad.x>30.||ad.y>40.)continue;float d=sdRR(px,c,hs,cP[j].x);
  light+=(G?.05:.03)*cP[j].z*exp(-max(d,0.)/30.);
  if(smk){float above=max(Q.y-px.y,0.);float cl=exp(-above/Hs)*glstep(c.y,Q.y,px.y)*glstep(-6.,10.,hs.x-abs(px.x-c.x))*.55*cP[j].w;srcS=max(srcS,cl);srcH=max(srcH,cl*exp(-above/7.));}
  if(d<1.){float cov=clamp(.5-d*ka,0.,1.);float inner=-d;float3 back=back0;float3 col;float3 em=float3(0.);
   float topn=glstep(c.y+hs.y,c.y-hs.y,px.y);
   if(G){
        float grain=n2(px*.7)*.5+n2(px*2.1+3.)*.35+n2(px*.18)*.15;
    col=mix(back*.4,float3(.058,.043,.037),.82)*(.82+.36*grain);col*=.84+.32*topn;
    float edge=1.-glstep(0.,1.8,inner);col+=float3(.16,.12,.1)*edge*topn*topn;col*=1.-.5*edge*(1.-topn);
    float welt=1.-glstep(.3,.9,abs(inner-3.4));col+=float3(.035,.027,.022)*welt*topn;col*=1.-.2*(1.-glstep(.3,.9,abs(inner-4.3)));
    float seam=(1.-glstep(0.,1.4,abs(inner-1.1)))*glstep(c.y,c.y+hs.y-1.,px.y);float sI=(.11*(.75+.25*sin(tm*.6+float(j)*1.7))+.25*cP[j].z)*o5.w;
    em+=bbF(.3+.32*sI)*seam*sI*1.4;
    col=mix(col,float3(.22,.175,.15)*(.55+.6*topn),(1.-glstep(0.,1.,inner))*.5);
   }else{
        float2 vr=vor(px/6.+float(j)*5.);float dim=vr.x*vr.x;
    col=mix(back*.32,float3(.112,.126,.122),.84)*(.86+.26*dim)*(.95+.08*n2(float2(px.x*.04,px.y*2.3)));col*=.84+.3*topn;
    float edge=1.-glstep(0.,2.3,inner);col+=float3(.26,.29,.28)*edge*glpow(topn,2.);col*=1.-.55*edge*(1.-topn);
    float gd=d+5.;float gl=1.-glstep(.45,1.,abs(gd));float glo=(1.-glstep(.3,.8,abs(gd-1.3)))*(1.-gl);float gw=(1.-glstep(.3,.8,abs(gd+1.3)))*(1.-gl);
    col=mix(col,float3(.006,.009,.008),gl*.95);col+=float3(.09,.1,.095)*glo*(.4+.6*(1.-topn));col*=1.-.35*gw;
    float vary=.45+.55*fbm3(float2(px.x/38.+px.y/30.,tm*.15+float(j)));float cI=(cP[j].z*.8+o4.w*.2)*vary*(.4+.6*cP[j].w);
    em+=bbF(.3+.22*cI)*gl*cI*1.1;
    float lumI=dot(col,float3(.33));em+=(GM*float3(.08,.75,.38))*lumI*(.5+1.6*dim)*step(gd,0.)*exp(-max(-gd,0.)/3.)*cI*1.6;
    col=mix(col,float3(.3,.33,.32)*(.5+.6*topn),(1.-glstep(0.,.9,inner))*.4);
   }
   mCol=col;mEm=em;mCov=cov;mIn=inner;}}
 for(int i=0;i<16;i++){float4 R=bR[i];if(R.z<=0.)continue;float2 hs=R.zw*.5,c=R.xy+hs;float2 ad=abs(PX-c)-hs;if(ad.x>60.||ad.y>100.)continue;
  float4 A=bA[i],B=bB[i],C=bC[i],D=bD[i],E=bE[i];float kind=B.w,hf=A.y,ff=A.z;if(kind>3.5&&kind<4.5)continue;
  float4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,idl=H4.w;float clipY=c.y<sy?1.:clipT;
  float at=E.y,act=E.x;bool on=at>=0.&&act<9.5;bool isI=kind>.5&&kind<1.5;
  float2 px=PX;
    float scl=isI?19.5/max(hs.x-3.5,4.):(kind>1.5&&kind<2.5)?38./hs.x:1.;if(scl!=1.)px=c+(PX-c)*scl;
    float mlt=0.;
  if(G&&on&&abs(act-5.)<.5){mlt=glstep(0.,.15,at)*exp(-max(at-.7,0.)/.7);if(mlt>.003){float2 wq=PX/float2(5.,7.)+float2(0.,tm*2.4);px=PX+(float2(n2(wq),n2(wq+7.3))-.5)*mlt*3.4-float2(0.,mlt*1.6*glstep(c.y-hs.y,c.y+hs.y,PX.y));
   haze=max(haze,mlt*.9*exp(-max(max(ad.x,ad.y),0.)/9.));
   float bot=isI?c.y+19.5:R.y+R.w;for(int j=0;j<4;j++){float fj=float(j);if(isI&&j>1)break;float xj=isI?c.x+(fj-.5)*9.:R.x+R.z*(kind>1.5?.36+.28*fj/3.:.16+.23*fj);if(kind>1.5)bot=c.y+sqrt(max(hs.x*hs.x-(xj-c.x)*(xj-c.x),0.));
    float hj=h21(float2(fj,float(i)+3.));if(hj<.3)continue;xj+=(h21(float2(fj,float(i)))-.5)*14.;float L=(3.+9.*hj*hj)*eo3((at-.05-.22*h21(float2(fj+7.,float(i))))/1.)*glstep(1.9,1.2,at);float yy=clamp((PX.y-bot)/max(L,.1),0.,1.);float dd=sdSeg(PX,float2(xj,bot-2.),float2(xj,bot+L))-(.7+.4*yy+.9*glstep(.75,1.,yy));
    float Tt=.62-.22*yy;addE+=(bbF(Tt)*(1.-glstep(-.5,.7,dd))*.85+bbF(.4)*exp(-max(dd,0.)/2.5)*.3)*mlt;}}}
  float sg=at>=0.?glstep(0.,.08,at)*exp(-at/1.4)*o3.w*(G?.45:1.)*G4.w:0.;
    if(!G&&on&&abs(act-4.)<.5&&at<1.25&&rm<.5){float rx=isI?hs.x-1.:hs.x,ry=isI?hs.x-1.:hs.y;float2 q=PX-c;float sp=(kind>.5&&kind<2.5?3.:kind>2.5?4.:12.)*Rc;
   float n=fbm3(float2(PX.x/28.-clamp(q.x/(rx+sp),-1.,1.)*at*1.2,PX.y/17.-at*.4)+float(i)*3.1);
   float u=(kind>2.5?length(q*float2(1.,(rx+sp)/(ry+sp)))*.92:abs(q.x))/(rx+sp)+(n-.5)*.32;
   float inF=1.-glpow(1.-clamp(at*H4.x/.3,0.,1.),2.);float outT=glstep(.42,.95,at);
   float cIn=glstep(1.02-inF*1.12,1.14-inF*1.12,u);float cOut=glstep(outT*1.3-.12,outT*1.3+.06,u);
   float nE=fbm3(PX/4.3+float2(at*1.5,float(i)));float bd=(kind>.5&&kind<2.5?length(q)-rx-2.*Rc:kind>2.5?(length(q/float2(rx+4.,ry+4.))-1.)*min(rx,ry)+(nE-.5)*9.:length(max(abs(q)-float2(rx+3.*Rc,ry+2.*Rc),0.)))+(n-.5)*(kind>2.5?9.:8.);float vm=1.-glstep(kind>2.5?-5.:0.,min((kind>2.5?3.:7.)*Rc,kind>2.5?3.:7.),bd);
   float body=glstep(.18,.5,n);float dns=cIn*cOut*vm*body*(1.-glstep(1.,1.25,at))*(kind<.5?(1.-glstep(rx+7.,rx+11.,abs(q.x)))*(1.-glstep(ry+7.,ry+11.,abs(q.y))):1.);
   float rim=dns*(1.-glstep(.25,.5,n));
   float flare=glstep(.14,.26,at)*exp(-max(at-.4,0.)/.35);float f2=fbm3(float2(PX.x/22.,PX.y/9.)+float2(at*.7,float(i)));float fil=glpow(max(0.,1.-abs(2.*f2-1.)),20.)*glstep(.55,.8,n);
   float eD=isI?abs(length(q)-rx):abs(sdRR(PX,c,hs,A.x));float edg=exp(-eD/1.4)*glstep(.12,.3,at)*exp(-max(at-.55,0.)/.4);
   engA=max(engA,dns*.9*min(1.,.45+.55*St)*min(1.,.4+.6*G4.w));engE+=fxCol((GM*float3(.06,.85,.42))*((fil*flare*2.8*H4.y*Gl+glstep(.45,.85,n)*(.3+flare*1.*Gl)+rim*.75)*dns+edg*(kind>2.5?.12:.75)*Gl*(1.-.6*dns))*St,I4);}
  if(smk){float top=isI?c.y-hs.x+3.5:R.y;float above=max(top-PX.y,0.);float hxd=max(abs(PX.x-c.x)-(isI?12.:kind>1.5?hs.x*.6:hs.x-8.),0.);
   float cl=exp(-above/(Hs*(1.+.8*sg)))*exp(-hxd/(8.+6.*sg))*glstep(c.y+hs.y*.3,top,PX.y);cl*=idl;srcS=max(srcS,cl*(1.+1.6*sg));srcH=max(srcH,cl*exp(-above/7.)*(1.+sg));}
  if(kind<.5){
   float d=sdRR(px,c,hs,A.x);float2 ip=R.xy+B.xy;float W2=R.z;
      float a=0.;
   if(ff>.003){float ex=clamp(px.x,R.x,R.x+R.z);float dxI=abs(ex-ip.x)/W2;
    float wd=.1+.26*B.z;float reach=exp(-glpow(dxI/wd,2.));
    float taper=1.;
    float endT=glstep(2.,34.,min(px.x-R.x,R.x+R.z-px.x));
    float patchy=.5+.7*fbm3(float2(px.x/(G?19.:26.)+float(i)*4.,tm*(G?.2:.13)));
    a=G?ff*reach*taper*patchy*endT:0.;}
   if(a>.003){a*=.45+.8*glstep(.3,.72,fbm3(float2(px.x/6.5+float(i)*2.,tm*.9)));float Lu=min((4.+30.*a*a+6.*a)*H4.x,13.);float s=fuelRect(px,c,hs,A.x,2.5+3.*a,Lu,d)*clipY*min(1.,a*1.7)*(1.-glstep(7.,12.,d));if(s>fuel){fuel=s;fI=I4;fS=.72;}haze=max(haze,a*fuelRect(px,c,hs,A.x,8.,Lu*1.4,d)*clipY*(1.-glstep(8.,12.,d)));}
   light+=(G?max(max(hf*.25,ff*.7*Gl),a*.55*Gl):max(ff*.12,E.w*.1*Gl))*exp(-max(d,0.)/24.);
      if(G&&on&&abs(act-1.)<.5&&d>-1.&&at<.6){float u=E.z>0.?(px.x-R.x+34.)/(R.z+68.):(R.x+R.z+34.-px.x)/(R.z+68.);float yw=R.y+R.w-9.5+(px.x<R.x?(R.x-px.x)*.35:px.x>R.x+R.z?(px.x-R.x-R.z)*-.35:0.);
    float since=at-u*.17;float ht=since>0.&&u>0.&&u<1.?glstep(0.,.015,since)*exp(-since/.09):0.;float lx=glmod(px.x,6.5)-3.25;
    addE+=(bbF(.5)*exp(-glpow((px.y-yw)/2.4,2.))*.55+bbF(.4)*exp(-d/6.)*.3)*ht*step(0.,d)*(1.-glstep(6.,12.,d));light+=ht*.25*exp(-max(d,0.)/20.);}
      if(!G){float lv=max(max(A.w*.9,D.x*.45),hf*.3);float under=exp(-max(px.y-(R.y+R.w),0.)/5.)*step(R.y+R.w-1.,px.y)*glstep(hs.x+4.,hs.x-10.,abs(px.x-c.x));addE+=(GM*float3(.05,.5,.22))*under*lv*.55*step(0.,d);}
   if(d<1.){float cov=clamp(.5-d*ka,0.,1.);float inner=-d;float3 back=back0;float3 col;float3 em=float3(0.);float topn=glstep(c.y+hs.y,c.y-hs.y,px.y);float press=C.x;
    float labZ=1.-.5*(1.-glstep(7.,12.,abs(px.y-c.y)));
    if(G){
     float grain=n2(px*.7)*.5+n2(px*2.1+3.)*.35+n2(px*.18)*.15;
     col=mix(back*.4,float3(.062,.046,.039),.8)*(.82+.36*grain);
     col*=.84+.32*topn-.12*press;
     float edge=1.-glstep(0.,1.8,inner);
     col+=float3(.16,.12,.1)*edge*topn*topn*(1.-fz(a));col*=1.-.5*edge*(1.-topn);
     float welt=1.-glstep(.3,.9,abs(inner-3.2));col+=float3(.035,.027,.022)*welt*topn;col*=1.-.18*(1.-glstep(.3,.9,abs(inner-4.1)));
     float nb=fbm3(px/7.+float(i)*3.1);
     float2 vw=px+8.*(float2(n2(px/11.),n2(px/11.+5.))-.5);float2 vr=vor(vw/10.+float(i)*7.);float crack=1.-glstep(.015,.07,vr.y-vr.x);
     float2 vr2=vor(vw/4.+float(i)*3.);float crack2=1.-glstep(.02,.06,vr2.y-vr2.x);
     float pz=glstep(.38,.68,fbm3(px/13.+float(i)*1.7));
     float cr=max(crack*pz,crack2*.5*pz*glstep(.5,.7,nb));
          float br=B.z*length(R.zw)*.9;
     float bv=br>.5?length((px-ip)*float2(1.,1.35))/br+(nb-.5)*.6:9.;
     float burnt=(1.-glstep(.82,1.,bv))*C.w;
     float front=exp(-glpow((bv-1.)/.09,2.))*glstep(0.,.2,ff)*(1.-glstep(.75,.98,B.z));
     col*=1.-.55*burnt;
     float Tc=A.w*(.3+.48*nb)*burnt*labZ;
     em+=bbF(Tc*.95)*cr*burnt;
     em+=bbF(.6)*cr*1.2*front*labZ;
     float root=(1.-glstep(0.,6.,inner))*step(px.y,c.y)*a;em+=bbF(.4+.35*a)*root*max(cr,crack*.8)*1.4;
          float rimH=(1.-glstep(0.,4.5,inner))*(.45+.55*glstep(c.y-hs.y*.4,c.y+hs.y,px.y));
     float eL=max(A.w,D.x*.75);float eT=(A.w*.48+D.x*.12)*(.55+.8*nb);
     float nearI=exp(-glpow((px.x-ip.x)/(R.z*.3),2.));em+=bbF(eT*(.6+.4*nearI))*rimH*eL*max(cr,crack*.5)*(.25+.75*nearI);
          float spot=hf*exp(-dot(px-ptr.xy,px-ptr.xy)/(36.*36.))*ptr.w;
     em+=(bbF(.18+.26*spot)*cr*1.1+bbF(.28)*.1)*spot*labZ;
          float smP=glstep(.42,.78,fbm3(px/15.+float2(float(i)*2.,tm*.05)));
     float smB=smP*(.35+.65*glstep(c.y-hs.y*.2,c.y+hs.y,px.y));float botM=glstep(c.y+hs.y*.35,c.y+hs.y-3.,px.y);float botE=(1.-glstep(0.,5.,inner))*glstep(c.y+hs.y-9.,c.y+hs.y-1.,px.y)*glstep(hs.x+2.,hs.x-16.,abs(px.x-c.x));float spots=exp(-glpow((px.x-R.x-R.z*.31)/9.,2.))+exp(-glpow((px.x-R.x-R.z*.7)/7.,2.))*.8;em+=(bbF(.3+.02*sin(tm*.5))*botE*.55+bbF(.36)*crack*spots*botM*.6)*D.x;
     float seam=(1.-glstep(0.,1.4,abs(inner-1.1)))*glstep(c.y+hs.y-8.,c.y+hs.y-1.,px.y)*glstep(hs.x+2.,hs.x-14.,abs(px.x-c.x));
     float sI=.12*(.75+.25*sin(tm*.6+float(i)*1.7))+.3*hf;
     em+=bbF(.3+.32*sI)*seam*sI*1.4;
     col=mix(col,float3(.22,.175,.15)*(.55+.6*topn),(1.-glstep(0.,1.,inner))*.5);
     if(on&&act>.5){float dr=E.z;float wp=dr>0.?(px.x-R.x)/R.z:(R.x+R.z-px.x)/R.z;float yc=c.y+(hs.y-13.)*sin(wp*PI*1.5+.6);
      float3 e0=em,c0=col;grAct(act,at,px,act<1.5?px.y-(R.y+R.w-9.5+1.2*sin(wp*PI*2.)):abs(act-4.)<.5?px.y-(R.y+R.w-9.5):abs(px.y-yc)*.85,wp,glstep(4.,2.8,abs(px.y-(R.y+R.w-11.))),(dr>0.?px.x-R.x-6.:R.x+R.z-6.-px.x)/(R.z-12.),abs(inner-3.5),glstep(5.,10.,inner),length(px-float2(ip.x,c.y)),R.z*.8,inner,px.x,float(i)*3.7,float4(H4.xy,Rc,R.z),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
      float2 vr=vor(px/6.+float(i)*5.);float dim=vr.x*vr.x;
      col=mix(back*.32,float3(.118,.132,.128),.84)*(.86+.26*dim)*(.95+.08*n2(float2(px.x*.04,px.y*2.3)));
      col*=.84+.3*topn-.1*press;
      float edge=1.-glstep(0.,2.3,inner);
      col+=float3(.26,.29,.28)*edge*glpow(topn,2.);col*=1.-.55*edge*(1.-topn);
            float2 ih=hs-6.;float P=4.*(ih.x+ih.y);float vel=P*.5/.35*H4.x;
      float gd=d+6.;float gl=1.-glstep(.45,1.,abs(gd));float gwall=(1.-glstep(.3,.8,abs(gd+1.3)))*(1.-gl);float glo=(1.-glstep(.3,.8,abs(gd-1.3)))*(1.-gl);
      col=mix(col,float3(.006,.009,.008),gl*.95);col+=float3(.09,.1,.095)*glo*(.4+.6*(1.-topn));col*=1.-.35*gwall;
      float sp=perim(px,c,ih);float s0=perim(ip,c,ih);float ds=abs(sp-s0);ds=min(ds,P-ds);
      float sinceC=C.z>=0.?C.z-ds/vel:-1.;
      float cool=(.8+.9*fbm3(float2(sp/14.+float(i)*5.,2.3)))*H4.y;float litC=sinceC>-.04?glstep(-.03,.03,sinceC)*exp(-max(sinceC-.06,0.)/cool):0.;float headC=sinceC>-.04?(exp(-glpow(sinceC/.045,2.))+.35*exp(-max(sinceC,0.)/.12))*glstep(-.035,0.,sinceC):0.;float s2C=C.z>=0.?C.z-(P*.5/vel)-(P*.5-ds)/vel:-1.;headC=max(headC,s2C>-.05?.7*exp(-glpow(s2C/.05,2.))*glstep(-.05,0.,s2C)*exp(-max(C.z-.35,0.)/.6):0.);litC=max(litC,s2C>-.03?.6*glstep(-.03,.03,s2C)*exp(-max(s2C,0.)/.35):0.);
      float mt=C.z>=0.?C.z-.35/H4.x:-1.;float meet=mt>0.?glstep(0.,.03,mt)*exp(-mt/.32)*St*1.2:0.;float far=exp(-(P*.5-ds)/(P*.12));litC*=St*(.3+.7*Gl);headC*=St*(.3+.7*Gl);meet*=(.3+.7*Gl);float2 qA=(px-c)/ih;float2 qA0=(ip-c)/ih;float dA=abs(glmod(glatan(qA.y,qA.x)-glatan(qA0.y,qA0.x)+PI,TAU)-PI)/PI*P*.5;float sA=C.z>=0.?C.z-dA/vel:-1.;float litA=sA>-.15?glstep(-.15,.08,sA)*exp(-max(sA-.06,0.)/cool):0.;float headA=sA>-.04?(exp(-glpow(sA/.045,2.))+.35*exp(-max(sA,0.)/.12))*glstep(-.035,0.,sA):0.;float farA=exp(-(P*.5-dA)/(P*.12));litA*=St*(.3+.7*Gl);headA*=St*(.3+.7*Gl);
      float pp=perim(clamp(ptr.xy,R.xy,R.xy+R.zw),c,ih);float dp=abs(sp-pp);dp=min(dp,P-dp);
      float hovC=hf*ptr.w*exp(-glpow(dp/26.,2.))*.4;
      float onC=D.x*.3*glstep(c.y+hs.y*.2,c.y+hs.y,px.y);
      float vary=.45+.55*fbm3(float2(sp/9.+float(i)*3.,tm*.3));float pkt=C.z>=0.?(.65+.9*glpow(n2(float2(sp/7.-C.z*26.,float(i)*2.)),3.))*glstep(1.4,.3,C.z):1.;
      float cI=max(max(litC*vary*.95*pkt,E.w*vary*.85),max(hovC,onC*vary));
      float core=1.-glstep(0.,.6,abs(gd));
      float hw=1.-glstep(.0,2.4,abs(gd));
      float hd=max(headC,meet*far);
      em+=bbF(.3+.22*cI)*(.35+.65*core)*gl*cI*1.1;
      if(C.z>=0.){float inw2=max(-gd,0.);float eF2=glstep(0.,.1,C.z)*exp(-max(C.z-.35,0.)/.5);em+=(GM*float3(.06,.72,.36))*step(gd,0.)*(exp(-inw2/.9)*max(litC*pkt,hd)*.4+exp(-inw2/3.)*max(litA,headA)*.35*glstep(.3,2.5,inw2)+exp(-inw2/9.)*(eF2*.3+meet*.3))*Gl;}
      float hdD=mix(hd,max(headA,meet*farA),glstep(.3,2.5,max(-gd,0.)));em+=(bbF(.8)*core*1.6+bbF(.58)*hw*1.2)*hd+bbF(.5)*exp(-abs(gd)/3.5)*.55*hdD;
            float lumI=dot(col,float3(.33));float inw=max(-gd,0.);
      float envF=C.z>=0.?glstep(0.,.12,C.z)*exp(-max(C.z-.3,0.)/.7):0.;float wA=glstep(.3,2.5,inw);float cIA=mix(cI,max(litA*.95,cI*(1.-litC/max(cI,1e-3))),wA);float hdA=hdD;float sh=step(gd,0.)*(exp(-inw/2.5)*max(cIA*.6,hdA*1.2)+exp(-inw/7.)*(envF*.5+meet*.6+hf*ptr.w*exp(-length(px-ptr.xy)/40.)*.3));
      em+=(GM*float3(.08,.75,.38))*lumI*(.5+1.6*dim)*sh*2.4;
            if(on&&abs(act-2.)<.5){float bx=E.z>0.?px.x-R.x:R.x+R.z-px.x;float env=glstep(0.,.04,at)*exp(-at/.5);float reach=R.z*(1.-glpow(1.-clamp(at/.22,0.,1.),2.));
       em+=(GM*float3(.1,.85,.42))*(lumI*(.6+1.8*dim)*2.6+.03)*exp(-bx/(34.*Rc))*glstep(reach+12.,reach-12.,bx)*env*1.6*St*glstep(c.y+2.,c.y+hs.y*.6,px.y);}
            for(int r=0;r<2;r++){float2 rp=float2(r==0?R.x+10.5:R.x+R.z-10.5,c.y);float2 rq=px-rp;float rd=length(rq);float m=1.-glstep(1.7,2.5,rd);float2 nn=rq/2.5;
       float dr=abs(perim(float2(r==0?R.x+6.:R.x+R.z-6.,c.y),c,ih)-s0);dr=min(dr,P-dr);float sr=C.z>=0.?C.z-dr/vel:-1.;
       float fl=sr>0.?glstep(0.,.03,sr)*(.35+.65*exp(-sr/.2))*exp(-max(sr-.4,0.)/.8):0.;fl=max(max(fl,meet*1.3),E.w*.8);fl=max(fl,max(D.x*.45,hf*ptr.w*exp(-glpow((ptr.x-rp.x)/40.,2.))*.4));
       col=mix(col,float3(.012),(1.-glstep(2.3,3.2,rd))*(1.-m)*.7);col=mix(col,float3(.22,.24,.235)*(.45+.6*(-nn.y)-.15*nn.x),m);col+=float3(.25)*m*glpow(max(0.,1.-length(nn+float2(.35,.45))*1.6),3.);
       em+=bbF(.4+.25*fl)*m*glpow(max(0.,1.-length(nn-float2(0.,.4))*1.2),1.5)*fl*1.2+(GM*float3(.03,.3,.14))*exp(-rd/3.)*(1.-m)*fl*.3;}
            float by=R.y+R.w-10.5;float cw=24.;float n0=floor((R.z-36.)/cw);float x0r=c.x-n0*cw*.5;float cx=floor((px.x-x0r)/cw+.5);float ccx=x0r+cx*cw;
      float inBand=step(-.5,cx)*step(cx,n0+.5)*step(abs(px.y-by),4.)*step(abs(px.x-ccx),4.);
      float rid=cx+float(i)*71.;
      float rd2=runeD(float2(px.x-ccx,px.y-by),rid);
      float rl=(1.-glstep(.45,1.,rd2))*inBand;float rhi=(1.-glstep(.3,.8,runeD(float2(px.x-ccx,px.y-by-.9),rid)))*inBand*(1.-rl);float rsh=(1.-glstep(.3,.8,runeD(float2(px.x-ccx,px.y-by+.8),rid)))*inBand*(1.-rl);
      col=mix(col,float3(.005,.008,.007),rl*.7);col+=float3(.07,.08,.075)*rhi*.5;col*=1.-.3*rsh;
      float dq=abs(perim(float2(ccx,R.y+R.w-6.),c,ih)-s0);dq=min(dq,P-dq);float sq=C.z>=0.?C.z-dq/vel-.04:-1.;
      float gq=sq>0.?glstep(0.,.08,sq)*exp(-max(sq-.35,0.)/1.):0.;gq=max(max(gq*.8,max(meet*1.1,hf*ptr.w*exp(-glpow((ccx-ptr.x)/30.,2.))*.35)),max(E.w*.9,o4.w*(.42+.08*sin(tm*.7+ccx*.05))));
      float rcore=1.-glstep(0.,.55,rd2);
      em+=bbF(.34+.2*gq)*rl*gq*(.5+.5*rcore)*1.1+(GM*float3(.02,.2,.1))*exp(-rd2/1.4)*inBand*(1.-rl)*gq*.25;
      col=mix(col,float3(.3,.33,.32)*(.5+.6*topn),(1.-glstep(0.,.9,inner))*.4);
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=inner;}
  }else if(kind<1.5){
   float2 q=px-c;float rr=length(q);float ang=glatan(q.y,q.x);float ny=q.y/max(rr,1.);
   float cv=arcCov(ang,D.y,D.z,D.w)*step(.001,D.z);
   light+=ff*.35*exp(-abs(rr-17.)/14.);
   float dw=D.w!=0.?D.w:1.;
   float bd=max(14.5-rr,rr-19.5);
   if(bd<1.){float cov=clamp(.5-bd*ka,0.,1.);float3 back=back0;float3 col;float3 em=float3(0.);
    float t=clamp((rr-17.)/2.5,-1.,1.);float bev=sqrt(max(0.,1.-t*t));
    float eo=1.-glstep(0.,1.,19.5-rr),ei=1.-glstep(0.,1.,rr-14.5);
    if(G){
     float mach=.88+.07*sin(rr*5.1)+.1*(n2(float2(ang*40.,rr*.6))-.5);
     float3 st=mix(back*.3,float3(.15,.145,.14),.88)*mach*(.62+.5*(-ny)*bev+.18);
     float an=glpow(abs(cos(ang+.95)),24.)+.6*glpow(abs(cos(ang-.95)),24.);st+=float3(.26,.25,.24)*an*.35*bev;
     st+=float3(.2,.19,.18)*eo*max(0.,-ny)*.8;st*=1.-.5*ei*max(0.,-ny)-.35*eo*max(0.,ny);
     float hd0=D.y+D.w*D.z*TAU;float bh=D.w!=0.?glmod(D.w*(hd0-ang),TAU)/TAU:abs(glmod(ang-D.y+PI,TAU)-PI)/PI;float Tb=A.w*cv*(.05+.29*glpow(1.-bh,1.6))*(.9+.2*fbm3(float2(ang*2.,rr*.2+float(i))));
     float hp=A.w*exp(-glpow((D.w!=0.?min(bh,1.-bh):bh*.5)*TAU*17./3.2,2.))*step(.001,D.z);
     float t1=glstep(.02,.1,Tb),t2=glstep(.1,.2,Tb),t3=glstep(.22,.32,Tb);
     st*=mix(float3(1.),mix(float3(1.5,1.,.38),float3(.42,.55,1.5),t2),t1*(1.-t3));
     col=st;em+=bbF(Tb)*glstep(.2,.4,Tb)*(.7+.3*bev)+bbF(.62)*hp*.8*bev;
     float sp=hf*exp(-glpow(length(px-ptr.xy)/22.,2.))*ptr.w;em+=bbF(.3)*sp*.25*bev;
     if(on&&act>.5){float3 e0=em,c0=col;grAct(act,at,px,rr-17.,glmod(dw*(ang-D.y),TAU)/TAU,exp(-glpow((rr-17.)/1.5,2.)),glmod(dw*(ang-D.y),TAU)/TAU,min(abs(rr-15.3),abs(rr-18.7)),0.,rr,24.,min(rr-14.5,19.5-rr),ang*17.,float(i)*3.7,float4(H4.xy,Rc,0.),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
     float2 vr=vor(px/4.5+float(i)*3.);float3 iron=mix(back*.3,float3(.12,.134,.13),.86)*(.86+.26*vr.x*vr.x);
     col=iron*(.6+.55*(-ny)*bev+.2);col+=float3(.24,.27,.26)*eo*max(0.,-ny)*.9;col*=1.-.55*ei*max(0.,-ny)-.4*eo*max(0.,ny);
     float seg=TAU/10.;float idx=glmod(floor((ang+PI*.5)/seg+.5),10.);float ca=-PI*.5+idx*seg;
     float2 tg=float2(-sin(ca),cos(ca)),rd=float2(cos(ca),sin(ca));float2 lp=float2(dot(q,tg),17.-dot(q,rd));
     float gd=runeD(lp/.72,idx*3.+float(i)*11.)*.72;
     float rl=1.-glstep(.28,.7,gd);float rh=(1.-glstep(.25,.65,runeD((lp-float2(0.,.6))/.72,idx*3.+float(i)*11.)*.72))*(1.-rl);
     col=mix(col,(GM*float3(.006,.01,.008)),rl*.85);col+=float3(.09,.1,.095)*rh*.45;
     float k=D.w>0.?idx:(D.w<0.?glmod(10.-idx,10.):min(idx,10.-idx)*2.);
     float since=C.z>=0.?C.z-k*.045/H4.x:-1.;float L=since>0.?glstep(0.,.07,since)*exp(-max(since-.3,0.)/(.9*H4.y))*St:0.;float hot=since>0.?exp(-since/.16):0.;
     float hov=hf*.45;float gI=max(max(L,hov),max(E.w,o4.w*.42*(.85+.15*sin(tm*.7+idx))));
     em+=bbF(.34+.18*gI+.2*hot)*rl*gI*1.3+bbF(.3)*exp(-gd/1.)*gI*.15;
     em+=(GM*float3(.05,.42,.2))*(eo+ei)*.35*max(L*.6,hov*.3);
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=-bd;}
  }else if(kind<2.5){
   float2 q=px-c;float Rr=38.;float r=length(q);float d=r-Rr;float ang0;
   float f=fuelCirc(px,c,Rr,5.,30.,6.,ang0);float cv=arcCov(ang0,D.y,D.z,D.w)*(.45+.75*fbm3(float2(ang0*2.6,tm*.22)));float a=G?ff*cv*.42:0.;
   if(a>.003){f=fuelCirc(px,c,Rr,4.,min(G?(4.+20.*a)*H4.x:5.+24.*a,9.*scl),5.,ang0)*clipY*min(1.,a*1.8)*(1.-glstep(5.*scl,8.*scl,d));if(f>fuel){fuel=f;fI=I4;fS=.8;}float a2;haze=max(haze,max(a,A.w*.5)*fuelCirc(px,c,Rr,10.,14.+40.*ff,6.,a2)*clipY);}
   light+=max(ff*cv,A.w*.7)*exp(-max(d,0.)/30.)*.7;
   if(d<1.){float cov=clamp(.5-d*ka,0.,1.);float3 back=back0;float3 col;float3 em=float3(0.);float ny=q.y/max(r,1.);float ang=glatan(q.y,q.x);
    if(G){
     float sa=ang-C.y;float holes=0.;
     for(int j=0;j<3;j++){float rr=25.+float(j)*4.6;float seg=TAU/12.;float aa=sa+float(j)*.19;float am=glmod(aa+seg*.5,seg)-seg*.5;float2 hp=float2(am*rr,r-rr);holes=max(holes,1.-glstep(1.15,1.85,length(hp)));}
     float disc=glstep(20.3,21.3,r);
     float mach=.9+.06*sin(r*3.4)+.08*(n2(float2(sa*26.,r*.5))-.5);
     float3 steel=float3(.16,.155,.15)*mach*(1.-.25*ny);
     float an=glpow(abs(cos(ang+.95)),28.)+.7*glpow(abs(cos(ang-.95)),28.);
     steel+=float3(.3,.29,.28)*an*.55;
          float w=2.2+5.5*A.w;float rad=exp(-glpow((r-29.8)/w,2.));
     float Tr=min(A.w*.44,.4)*rad*(.75+.5*fbm3(float2(sa*1.6,r*.12)));float w0=w;
     float t1=glstep(.015,.08,Tr),t2=glstep(.08,.17,Tr),t3=glstep(.2,.3,Tr);
     float3 tint=mix(float3(1.),mix(float3(1.25,.95,.5),float3(.55,.62,1.25),t2),t1*(1.-t3));
     steel*=tint;
     float3 hub=mix(back*.35,float3(.05,.038,.032),.85)*(1.-.35*ny);
     col=mix(hub,steel,disc);
     col+=float3(.14,.13,.12)*(1.-glstep(.3,1.,abs(r-20.8)))*(.5-.5*ny);
     float ge=glstep(.2,.4,Tr);
     col=mix(col,float3(.008),holes*disc);
     em+=bbF(Tr)*disc*ge*(1.-holes)*.95;
     float hrim=0.;for(int j=0;j<3;j++){float rr=25.+float(j)*4.6;float seg=TAU/12.;float aa=sa+float(j)*.19;float am=glmod(aa+seg*.5,seg)-seg*.5;float hd=length(float2(am*rr,r-rr));hrim=max(hrim,(1.-glstep(.0,.9,abs(hd-1.55)))*glstep(.12,.3,min(A.w*.44,.4)*exp(-glpow((rr-29.8)/w,2.))));}
     em+=bbF(min(Tr*1.3+.06,.48))*hrim*disc*1.1;
     float ed=1.-glstep(0.,1.6,-d);col+=float3(.22,.2,.18)*ed*(.5-.5*ny);col*=1.-.4*ed*(.5+.5*ny);
     col*=1.-.12*C.x;
     if(on&&act>.5){float dw=D.w!=0.?D.w:1.;float wp=glmod(dw*(ang-D.y),TAU)/TAU;float3 e0=em,c0=col;grAct(act,at,px,r-33.5,wp,exp(-glpow((r-29.8)/2.6,2.)),wp,abs(r-(Rr-2.5)),glstep(22.,12.,r),r,Rr+4.,-d,ang*30.,float(i)*3.7,float4(H4.xy,Rc,0.),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
     float2 vr=vor(px/5.5+11.);float3 iron=mix(back*.3,float3(.12,.134,.13),.86)*(.86+.26*vr.x*vr.x);
     float tor=clamp((r-34.)/3.6,-1.,1.);float bev=sqrt(max(0.,1.-tor*tor));
     float3 ring=iron*(.75+.55*(-ny)*bev+.25*bev)+float3(.18,.2,.19)*glpow(max(0.,-ny*bev),6.)*.6;
     float lv=max(max(A.w,E.w),max(hf*.35,D.x*.4));
     float seg=TAU/8.;float am=glmod(ang+PI/8.+seg*.5,seg)-seg*.5;float2 rp=float2(am*34.,r-34.);float rd=length(rp);float rv=1.-glstep(1.6,2.4,rd);float2 rn=rp/2.4;
     ring=mix(ring,float3(.01),(1.-glstep(2.2,3.1,rd))*(1.-rv)*.6);ring=mix(ring,float3(.23,.25,.245)*(.45+.6*(-rn.y)),rv);
     float pulse=ff*ff;em+=(GM*float3(.08,.6,.3))*rv*glpow(max(0.,1.-length(rn-float2(0.,.5))*1.3),2.)*max(lv*.8,pulse*1.4);
     float band=glstep(30.,30.8,r);
     float3 field=iron*(.7+.3*ny)*.85;
     col=mix(field,ring,band);
     float gl=1.-glstep(.35,.9,abs(r-29.6));float gh=1.-glstep(.3,.8,abs(r-28.4));
     col=mix(col,float3(.01,.014,.012),gl*.9);col+=float3(.05,.06,.055)*gh*(.5+.5*ny);
     float ig=1.-glstep(.3,.8,abs(r-21.5));col=mix(col,float3(.012),ig*.7);col+=float3(.06)*(1.-glstep(.3,.8,abs(r-22.4)))*(.5-.5*ny);
     float sweep=arcCov(ang,D.y,D.z,D.w)*step(.001,D.z);
     float gI=max(max(sweep*A.w,E.w*.9),max(hf*.3,max(D.x*.35,o4.w*.3)));
     em+=bbF(.26+.26*gI)*gl*gI*.5+bbF(.45)*gl*pulse*.6+bbF(.4)*ig*pulse*.45;
     em+=(GM*float3(.06,.4,.2))*glpow(max(0.,ny),2.)*band*bev*lv*.7+(GM*float3(.07,.72,.36))*(gl*1.1+rv*.6)*A.w*1.3;
     float ed=1.-glstep(0.,1.4,-d);col+=float3(.22,.24,.23)*ed*(.5-.5*ny);
     col*=1.-.1*C.x;
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=-d;}
  }else if(kind<3.5){
      float d=sdRR(PX,c,hs,A.x);float2 ip=R.xy+B.xy;
   light+=(G?max(hf*.2,ff*.6*Gl):max(ff*.1,E.w*.1*Gl))*exp(-max(d,0.)/22.);
   if(G&&ff>.003){float patchy=.5+.7*fbm3(float2(PX.x/19.+float(i)*4.,tm*.2));float a=ff*patchy*exp(-glpow((PX.x-ip.x)/(R.z*(.3+.45*B.z)),2.));
    a*=.45+.8*glstep(.3,.72,fbm3(float2(PX.x/5.+float(i)*2.,tm*.9)));if(a>.003){float Lu=min((3.+22.*a*a+5.*a)*H4.x,9.);float s=fuelRect(PX,c,hs,A.x,2.5+3.5*a,Lu,d)*clipY*min(1.,a*1.9)*(1.-glstep(5.,8.,d));if(s>fuel){fuel=s;fI=I4;fS=.6;}haze=max(haze,a*fuelRect(PX,c,hs,A.x,7.,Lu*1.4,d)*clipY*(1.-glstep(5.,8.,d)));}}
   if(d<1.&&mCov>.01){float inner=-d;float fm=glstep(-1.,7.,inner);float3 col=mCol,em=float3(0.);float cov=1.;
    if(G){
     float2 vw=PX+8.*(float2(n2(PX/11.),n2(PX/11.+5.))-.5);float2 vr=vor(vw/9.+float(i)*7.);float crack=1.-glstep(.015,.07,vr.y-vr.x);float nb=fbm3(PX/7.+float(i)*3.1);
     float br=B.z*length(R.zw)*.9;float bv=br>.5?length((PX-ip)*float2(1.,1.35))/br+(nb-.5)*.6:9.;float burnt=(1.-glstep(.82,1.,bv))*C.w;
     float front=exp(-glpow((bv-1.)/.09,2.))*glstep(0.,.2,ff)*(1.-glstep(.75,.98,B.z));
     float labC=1.-.5*(1.-glstep(5.,10.,abs(PX.y-c.y)));
     col*=1.-.5*burnt*fm;em+=bbF(A.w*(.3+.48*nb)*.95*labC)*crack*burnt+bbF(.6)*crack*front*labC*1.1;
     float spot=hf*exp(-dot(PX-ptr.xy,PX-ptr.xy)/(30.*30.))*ptr.w;em+=bbF(.2+.24*spot)*(crack*.9+.12)*spot*labC;
     em+=bbF(.33)*D.x*crack*glstep(c.y,c.y+hs.y,PX.y)*.5;
     if(on&&act>.5){float3 e0=em,c0=col;float dr=E.z;float wp=dr>0.?(PX.x-R.x)/R.z:(R.x+R.z-PX.x)/R.z;float yc=c.y+(hs.y-9.)*sin(wp*PI*1.5+.6);
      grAct(act,at,PX,act<1.5?PX.y-(R.y+R.w-6.5+1.*sin(wp*PI*2.)):abs(act-4.)<.5?PX.y-(R.z<70.?c.y+hs.y*.3:R.y+R.w-7.):abs(PX.y-yc)*.85,wp,glstep(4.,2.8,abs(PX.y-(R.y+R.w-8.))),(dr>0.?PX.x-R.x-4.:R.x+R.z-4.-PX.x)/(R.z-8.),abs(inner-2.5),glstep(3.,7.,inner),length(PX-float2(ip.x,c.y)),R.z*.8,inner,PX.x,float(i)*3.7,float4(H4.xy,Rc,R.z),col,em,cov);
      em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
          float2 ih=hs-4.;float P=4.*(ih.x+ih.y);float vel=P*.5/.35*H4.x;float gd=d+4.;
     float sp=perim(PX,c,ih);float s0=perim(ip,c,ih);float ds=abs(sp-s0);ds=min(ds,P-ds);float sinceC=C.z>=0.?C.z-ds/vel:-1.;
     float cool=(.8+.9*fbm3(float2(sp/14.+float(i)*5.,2.3)))*H4.y;float litC=sinceC>-.04?glstep(-.03,.03,sinceC)*exp(-max(sinceC-.06,0.)/cool):0.;float headC=sinceC>-.04?(exp(-glpow(sinceC/.045,2.))+.35*exp(-max(sinceC,0.)/.12))*glstep(-.035,0.,sinceC):0.;float s2C=C.z>=0.?C.z-(P*.5/vel)-(P*.5-ds)/vel:-1.;headC=max(headC,s2C>-.05?.7*exp(-glpow(s2C/.05,2.))*glstep(-.05,0.,s2C)*exp(-max(C.z-.35,0.)/.6):0.);litC=max(litC,s2C>-.03?.6*glstep(-.03,.03,s2C)*exp(-max(s2C,0.)/.35):0.);
     float mt=C.z>=0.?C.z-.35/H4.x:-1.;float meet=mt>0.?glstep(0.,.03,mt)*exp(-mt/.32)*1.2:0.;float far=exp(-(P*.5-ds)/(P*.12));
     float2 qA=(PX-c)/ih;float2 qA0=(ip-c)/ih;float dA=abs(glmod(glatan(qA.y,qA.x)-glatan(qA0.y,qA0.x)+PI,TAU)-PI)/PI*P*.5;float sA=C.z>=0.?C.z-dA/vel:-1.;float litA=sA>-.15?glstep(-.15,.08,sA)*exp(-max(sA-.06,0.)/cool):0.;float headA=sA>-.04?(exp(-glpow(sA/.045,2.))+.35*exp(-max(sA,0.)/.12))*glstep(-.035,0.,sA):0.;float farA=exp(-(P*.5-dA)/(P*.12));
     float pp=perim(clamp(ptr.xy,R.xy,R.xy+R.zw),c,ih);float dp=abs(sp-pp);dp=min(dp,P-dp);
     float cI=max(litC*.95*St,max(E.w*.85,max(hf*ptr.w*exp(-glpow(dp/22.,2.))*.45,D.x*.3)));float hd=max(headC,meet*far)*St;
     float gl=1.-glstep(.4,1.,abs(gd));float core=1.-glstep(0.,.6,abs(gd));float vis=clamp(cI*2.5+hd,0.,1.);
     col=mix(col,float3(.006,.009,.008),gl*.85*vis);
     em+=bbF(.3+.22*cI)*(.35+.65*core)*gl*cI*1.2+(bbF(.8)*core*1.6+bbF(.55)*(1.-glstep(0.,2.4,abs(gd)))*1.1)*hd;
     float lumI=dot(col,float3(.33));float wA=glstep(.3,2.5,max(-gd,0.));float cIA=mix(cI,max(litA*.95*St,cI-litC*.95*St),wA);float hdA=mix(hd,max(headA,meet*farA)*St,wA);float sh=step(gd,0.)*exp(-max(-gd,0.)/3.)*max(cIA*.6,hdA*1.2)+hf*ptr.w*exp(-length(PX-ptr.xy)/34.)*.22;
     em+=(GM*float3(.08,.75,.38))*lumI*sh*3.*Gl;
     if(abs(act)<.5&&C.z>=0.){float eF=glstep(0.,.1,C.z)*exp(-max(C.z-.35,0.)/.5);float inw2=max(-gd,0.);em+=(GM*float3(.06,.72,.36))*(exp(-inw2/.9)*max(litC,hd)*.4+exp(-inw2/3.)*max(litA,headA)*.35*glstep(.3,2.5,inw2)+exp(-inw2/8.)*(eF*.3+meet*.3))*Gl*St*(.8+.4*n2(float2(PX.x/5.-C.z*14.,PX.y/5.)));}
     if(on&&abs(act-2.)<.5){float bx=E.z>0.?PX.x-R.x:R.x+R.z-PX.x;float env=glstep(0.,.04,at)*exp(-at/.5);float reach=R.z*(1.-glpow(1.-clamp(at/.22,0.,1.),2.));
      em+=(GM*float3(.1,.85,.42))*(lumI*2.6+.03)*exp(-bx/(34.*Rc))*glstep(reach+12.,reach-12.,bx)*env*1.6*St*glstep(c.y+2.,c.y+hs.y*.6,PX.y);}
    }
    mCol=mix(mCol,col,fm);mEm+=fxCol(em,I4)*fm;mCov*=mix(1.,cov,fm);}
  }else{
      float L0=R.x+5.,L1=R.x+R.z-5.;float kx=mix(L0,L1,clamp(D.x,0.,1.));float dy=PX.y-c.y;float vact=(on||act>39.5)&&at>=0.?1.:0.;
   float env=vact*glstep(0.,.05,at)*exp(-at/.9)*1.5*min(1.,St*1.25);float dr=D.z;
   float d=sdRR(PX,float2((L0+L1)*.5,c.y),float2((L1-L0)*.5,G?1.9:2.6),G?1.9:2.6);float fillM=glstep(kx+1.,kx-1.,PX.x);
   float3 col,em=float3(0.);float v=clamp(dy/(G?1.9:2.6),-1.,1.);float bev=sqrt(max(0.,1.-v*v));
   if(G){
    float3 steel=float3(.17,.16,.155)*(.45+.7*bev*(.6-.4*v));
    float T=fillM*(.19+.2*D.x+.1*hf+.12*dr)*(.85+.3*fbm3(float2(PX.x/14.-tm*.2,1.)))*idl;
    if(abs(act-40.)<.5){T+=fillM*env*St*.42*(.45+.55*glstep(L0,kx,PX.x));addE+=bbF(.42)*exp(-max(d,0.)/4.)*step(0.,d)*fillM*env*min(St,2.)*.55*Gl;haze=max(haze,fillM*env*min(St,1.5)*.5*exp(-max(d,0.)/5.));}
    if(abs(act-42.)<.5&&rm<.5){float h=c.y-1.5-PX.y;float tg=.3+.95*glstep(.25,.75,fbm3(float2(PX.x/5.5-tm*.4,tm*1.3)));float Lb=(4.+8.*H4.x)*min(St,1.6)*max(env*1.15,dr*.6+.3*env)*tg*glstep(L0,L0+14.,PX.x)*(.55+.45*glstep(kx-60.,kx,PX.x));Lb=min(Lb,14.);float pm=fillM*glstep(L0,L0+6.,PX.x);
     if(h>-3.&&h<Lb+2.&&Lb>.5){float u=max(h,0.)/Lb;float s=pm*(1.-glpow(u,1.2))*glstep(-3.,0.,h)*(.75+.35*tg);if(s>fuel){fuel=s;fI=I4;fS=.5;}haze=max(haze,s*.6);}
     T+=fillM*.12*max(env,dr*.5)*tg;}
    float hot=glstep(.08,.26,T);col=mix(steel,steel*.15,hot);em=bbF(T*(.8+.3*bev))*hot;
    addE+=bbF(T*.8)*exp(-max(d,0.)/3.)*step(0.,d)*.2*hot*Gl;
   }else{
    col=float3(.14,.155,.15)*(.5+.6*bev*(.6-.4*v));float inC=1.-glstep(.6,1.1,abs(dy));col=mix(col,float3(.004,.007,.006),inC);
    float Ev=fillM*(.32+.25*D.x+.18*hf+.3*dr)*(.7+.3*fbm3(float2(PX.x/12.-tm*.6,1.3)))*idl;
    if(abs(act-45.)<.5&&rm<.5){float xa=PX.x-kx;float lenS=(55.+25.*Rc);float along=clamp(-xa/lenS,0.,1.);float nS=fbm3(float2(PX.x/9.+tm*.7,PX.y/5.-tm*.6));float hgt=(5.+10.*along)*(.3+.55*min(G4.w,2.))*(.8+.3*min(St,1.5))+(nS-.5)*6.;
     float mS=glstep(7.,-1.,xa)*glstep(-lenS-12.,-lenS*.4,xa)*(1.-glstep(hgt-3.,hgt+2.,abs(dy+along*4.)))*glstep(.15,.5,nS+.2);float eS2=max(env*.67,dr*.85)*min(1.,St*1.2)*min(1.,G4.w*1.5);
     float fS=fbm3(float2(PX.x/7.-tm*.9,PX.y/3.5+tm*.4)+3.);float filS=glpow(max(0.,1.-abs(2.*fS-1.)),9.);engA=max(engA,mS*.85*eS2*min(1.,.3+.7*G4.w));engE+=(float3(.11,.16,.13)*(.5+.9*nS)+(GM*float3(.06,.8,.4))*filS*1.4*Gl+(GM*float3(.04,.5,.25))*exp(-abs(dy)/3.5)*.5*Gl)*mS*eS2;}
    if(abs(act-43.)<.5)Ev+=fillM*env*St*1.3*(.4+.6*exp(-abs(PX.x-kx)/(24.*Rc)))+env*St*exp(-glpow((PX.x-mix(L0,kx,clamp(at/.25,0.,1.)))/5.,2.))*fillM*1.5;
    em=(bbF(.38+.4*min(Ev,1.4))*exp(-dy*dy/.8)*1.15+bbF(.36)*inC*.4)*Ev;
    if(abs(act-44.)<.5||D.w>.5){float n=7.;float tx=L0+floor((PX.x-L0)/((L1-L0)/n)+.5)*((L1-L0)/n);float tk=(1.-glstep(.4,.9+.5*St*step(.5,abs(act-44.)<.5?1.:0.),abs(PX.x-tx)))*(1.-glstep(1.,1.6,abs(abs(dy)-5.5)))*step(L0-.5,tx)*step(tx,L1+.5);
     float lit=step(tx,kx+.5)*(abs(act-44.)<.5?St*(.3+.7*exp(-max(at-abs(tx-L0)/((L1-L0)*2.5),0.)/.5))*step(abs(tx-L0)/((L1-L0)*2.5),at):.25);addE+=bbF(.45+.3*lit)*tk*lit*1.2*Gl+(GM*float3(.02,.12,.06))*tk*.5+bbF(.4)*exp(-abs(PX.x-tx)/2.2)*exp(-glpow((abs(dy)-5.5)/2.6,2.))*step(tx,kx+.5)*step(L0-.5,tx)*step(tx,L1+.5)*lit*(.45*lit+.35)*Gl;}
    addE+=(GM*float3(.05,.5,.25))*exp(-max(d,0.)/4.)*step(0.,d)*.25*max(Ev*.4,env)*Gl;
   }
   float kr=G?4.6:5.2;float kd=length(PX-float2(kx,c.y));float kc=clamp((kr-kd)*ka+.5,0.,1.);
   if(G){float2 vr=vor((PX-float2(kx,c.y))/2.2+7.);float ck=1.-glstep(.02,.13,vr.y-vr.x);float Tc=.42+.12*hf+.18*dr+.28*env*St;
    float3 kc2=float3(.05,.035,.03)*(1.-.4*(PX.y-c.y)/kr);float3 ke=bbF(Tc)*ck*(.6+.4*(1.-kd/kr))+bbF(Tc*.85)*glpow(1.-clamp(kd/kr,0.,1.),2.)*.5;col=mix(col,kc2,kc);em=mix(em,ke,kc);
    addE+=bbF(.5)*exp(-max(kd-kr,0.)/4.)*(1.-kc)*(.12+.3*dr+.4*env)*Gl;}
   else{float ny=(PX.y-c.y)/kr;float3 kc2=float3(.15,.165,.16)*(.55+.6*(-ny));float well=1.-glstep(1.8,2.6,kd);col=mix(col,mix(kc2,float3(.006),well),kc);
    em=mix(em,bbF(.45+.12*hf+.2*dr+.3*env*St)*well,kc);addE+=(GM*float3(.05,.55,.27))*exp(-max(kd-kr,0.)/4.)*(1.-kc)*(.1+.3*dr+.5*env)*Gl;}
   float cv=max(clamp(.5-d*ka,0.,1.),kc);em=fxCol(em,I4);
   if(mCov<.01){mCol=col;mEm=em;mCov=cv;mIn=-min(d,kd-kr);}else{mCol=mix(mCol,col,cv);mEm=mix(mEm,em,cv);mCov=max(mCov,cv);}
  }
  }
  float2 dspS=float2(0.);
 if(abs(sq.x-32.)<.5&&sq.y>=0.&&rm<.5){float dyS=px0.y-sy;if(abs(dyS)<16.){float dl=abs(px0.x-pX);float at=sq.y;
   for(int j=0;j<2;j++){float tj=at-float(j)*.16;if(tj<0.)continue;float Rj=(8.+110.*sq.w)*(1.-glpow(1.-clamp(tj/.7,0.,1.),2.5));float fade=(1.-glstep(.25,.8,tj))*glstep(0.,.04,tj);float wv=dl-Rj;float prof=wv*exp(-glpow(wv/6.,2.))/6.;
    dspS+=float2(sign(px0.x-pX)*prof*3.2,prof*1.6*sign(dyS+.01))*sq.z*fade*exp(-glpow(dyS/9.,2.));}}}
 float dI=abs(ptr.z),dDir=ptr.z>=0.?1.:-1.,dSp=clamp(abs(kn.y)/400.,0.,1.);
 if(G&&abs(o6.w-32.)<.5&&dI>.01&&rm<.5){float2 lq=px0-float2(pX,sy+2.);float w=exp(-dot(lq*float2(1.,1.3),lq*float2(1.,1.3))/(30.*30.));dspS+=(float2(n2(px0/2.6+float2(tm*10.,0.)),n2(px0/2.6+float2(5.,-tm*12.)))-.5)*4.5*w*dI*min(sq.z,1.5);}
 px=px0+dspS;PX=px;
 float3 sCol=float3(0.);float sCov=0.;float3 sEm=float3(0.);
 if(abs(px.y-sy)<70.&&px.x>x0-40.&&px.x<x1+40.){
  float dy=px.y-sy;float hx=trHeadX();float act=tr.w*(1.-glstep(.35,.75,tr.z));
  if(G){
   float u=px.x-x0;float P=12.;float m=floor(u/P);
   float2 oc=float2(x0+(m+.5)*P,sy);float2 eq=(px-oc)/float2(5.5,3.1);float e=length(eq);float ringD=abs(e-1.)*3.-.95;
   float capD=min(sdSeg(px,float2(x0+m*P-3.4,sy),float2(x0+m*P+3.4,sy)),sdSeg(px,float2(x0+(m+1.)*P-3.4,sy),float2(x0+(m+1.)*P+3.4,sy)))-1.05;
   float chD=min(ringD,capD);float inside=step(x0,px.x)*step(px.x,x1);
   sCov=clamp(.6-chD,0.,1.)*inside;
   float shv;float lc;if(ringD<capD){float v=clamp((e-1.)*3./.95,-1.,1.);shv=sqrt(1.-v*v)*(.65+.35*clamp(-dy/3.1,-1.,1.));lc=oc.x;}else{float v=clamp(dy/1.05,-1.,1.);shv=sqrt(1.-v*v)*(.75-.25*v);lc=x0+floor((u+P*.5)/P)*P;}
   float pl=glstep(pX+2.,pX-2.,px.x);
   float T=pl*(.21+.52*exp(-(pX-px.x)/55.)+.07*(fbm3(float2(px.x/36.-tm*.12,1.))-.5));
      float th=trHeat(lc)*(1.-.92*glstep(pX-1.,pX+6.,lc))*min(sq.z,1.4);T=max(T,th*(.88+.1*h21(float2(lc,2.))));
   float lkI=0.;if(abs(o6.w)<.5&&dI>.01){float al=(pX-lc)*dDir;float pop=glpow(.5+.5*sin(tm*14.-al*.09+h21(float2(lc,3.))*2.),6.);lkI=dI*glstep(-8.,0.,al)*exp(-max(al,0.)/(55.+90.*dSp))*min(sq.z,1.4);T=max(T,lkI*(.7+.12*pop+.06*h21(float2(lc,5.))));}
      if(abs(o6.w)<.5&&sq.y>=0.&&abs(sq.x)<.5&&rm<.5){float at=sq.y;float dx=abs(lc-pX);float fr=(26.+120.*min(sq.w*2.,1.6))*(1.-glpow(1.-clamp(at/.4,0.,1.),2.));float wv=exp(-glpow((dx-fr)/14.,2.))*(1.-glstep(.6,1.,at))+glstep(fr+8.,fr-10.,dx)*exp(-max(at-.15,0.)/.55)*.85;float lf=wv*glstep(0.,.03,at)*min(sq.z,1.4);lkI=max(lkI,lf);T=max(T,lf*(.78+.1*h21(float2(lc,5.))));}
      float st=o1.x;float rgn=o1.w;float lcx=clamp(lc,x0,x1);
   float bm2=rgn<.5?step(lcx,pX)*(.3+.7*exp(-(pX-lcx)/340.)):rgn<1.5?step(lcx,pX)*exp(-(pX-lcx)/120.):(lcx<pX?.55+.45*exp(-(pX-lcx)/340.):.42);
   float bI=o1.y*bm2*inside*sq2.z;
   if(st>2.5){float tw=glpow(h21(float2(lc,9.)),3.)*(.5+.5*sin(tm*1.1*o2.y+h21(float2(lc,4.))*6.3));T=max(T,bI*(.38+.16*fbm3(float2(lc/24.-tm*.08*o2.y,3.)))+tw*.5*bI);}
   else if(st>.5&&st<1.5)T=max(T,bI*(.32+.16*fbm3(float2(lc/20.-tm*.06*o2.y,3.))));
   else T=max(T,bI*.27);
   float3 cold=float3(.19,.18,.18)*(.3+.9*shv)+float3(.35)*glpow(shv,10.)*.6;
   float hot=glstep(.08,.26,T);
   sCol=mix(cold*.7,cold*.12,hot);sEm=grE(T*(.72+.34*shv))*hot;
   float halo=exp(-max(chD,0.)/3.5)*(1.-sCov)*inside;
   addE+=grE(T*.8)*halo*(.22+.6*lkI)*hot;
   light+=trHeat(px.x)*exp(-abs(dy)/14.)*.35;
      if(rm<.5){float pm=glstep(pX+1.5,pX-1.5,px.x)*glstep(x0,x0+12.,px.x);float m=(rgn<.5?pm*(.42+.58*exp(-(pX-px.x)/340.)):pm*exp(-(pX-px.x)/130.))*min(sq2.z,1.5);
    if(abs(o6.w)<.5&&dI>.01)m*=1.-.85*dI*glstep(-10.,4.,(pX-px.x)*dDir)*exp(-max((pX-px.x)*dDir,0.)/120.);if(m>.01){float h=sy-2.-px.y;float nearW=exp(-max(pX-px.x,0.)/48.);
     float Lb=o1.z*(.7+.55*fbm3(float2(px.x/26.-tm*.09*o2.y,4.)))*(.55+.45*m)*(.8+.3*o1.y);
     Lb+=(3.5+3.*kn.z)*nearW+2.5*kn.z*m;if(st>.5&&st<1.5)Lb*=.5;if(st>1.5&&st<2.5)Lb*=1.15;Lb=min(Lb,14.);
     if(st<2.5&&h>-3.&&h<Lb+3.){float u=max(h,0.)/Lb;float lx=px.x+o5.x*max(h,0.)*.9-tm*o5.x*14.;
      float2 q=float2(lx/(st>1.5?4.5:6.),(px.y+tm*24.*o2.y)/7.);float2 w=float2(fbm3(q*.5+float2(0.,tm*.2*o2.y)),fbm3(q*.5+float2(3.7,1.1)))-.5;q+=w*1.7*o5.y;
      float n=fbm(q*float2(1.,.6));float v=1.-u*1.05+(n-.5)*(.5+1.6*u);float dsty=glstep(0.,.45,v)*glstep(-3.,0.,h);
      float base=exp(-glpow(max(h,0.)/2.2,2.));float T=(.24+.36*clamp(v,0.,1.)*(.75+.5*n))*(.78+.3*o1.y)*(st>.5&&st<1.5?.8:1.);
      fd2=dsty*m;fc2=grE(T)*dsty*min(1.,m*1.5)*(1.-.45*base);
      haze=max(haze,m*.5*clamp(1.-h/(Lb*2.2),0.,1.));light+=m*.16*exp(-abs(dy)/14.);}
     addE+=grE(.34+.1*o1.y)*exp(-max(h+1.5,0.)/2.)*step(-4.,h)*m*.4;}}
      if(act>.01&&rm<.5){float dir=sign(tr.y-tr.x+.001);float lx=px.x+dir*max(sy-px.y,0.)*.5;float al=(hx-lx)*dir;
    float env=glstep(-3.,3.,al)*(1.-glstep(4.,abs(sq.x-30.)<.5?26.+50.*sq.z:26.,al));float fl=.45+.75*n2(float2(lx/4.5,tm*2.6));float am=act*env*fl;
    float h=sy-3.-px.y;float Lu=(3.+11.*am)*(abs(sq.x-30.)<.5?(1.+1.8*sq.w)*min(sq.z,1.6):1.);float sv=h>0.?1.-glpow(clamp(h/Lu,0.,1.),1.5):clamp(1.-(px.y-sy+3.)/4.,0.,1.);
    fuel=max(fuel,sv*am*.95);haze=max(haze,am*clamp(1.-h/(Lu*2.),0.,1.));}
  }else{
   float inside=step(x0-3.,px.x)*step(px.x,x1+3.);
   float railD=sdRR(px,float2((x0+x1)*.5,sy),float2(sk.z*.5+3.,6.),3.5);
   sCov=clamp(.5-railD*ka,0.,1.);
   float v=clamp(dy/6.,-1.,1.);float bev=sqrt(max(0.,1.-v*v));
   float2 vr=vor(px/4.+3.);
   float3 rc=float3(.15,.168,.162)*(.5+.7*(-v)*bev+.2)*(.86+.28*vr.x*vr.x)+float3(.4)*glpow(max(0.,-v),8.)*.4;
   rc*=1.-.5*(1.-glstep(0.,1.3,-railD));
      float cw=2.5;float inC=1.-glstep(cw-.4,cw+.3,abs(dy));
   float lipT=1.-glstep(.0,.7,abs(dy+cw+.5));float lipB=1.-glstep(.0,.7,abs(dy-cw-.5));
   rc=mix(rc,float3(.004,.007,.006),inC);rc+=float3(.14,.15,.145)*lipT*.8;rc*=1.-.45*lipB;
      float rxp=x0+20.+floor((px.x-x0)/40.)*40.;float rvd=min(length(px-float2(rxp,sy-4.4)),length(px-float2(rxp,sy+4.4)));float rv=1.-glstep(.8,1.3,rvd);
   rc=mix(rc,float3(.24,.26,.255)*(.6+.5*glstep(sy+4.,sy-4.,px.y)),rv*inside);
   float pl=glstep(pX+1.5,pX-1.5,px.x)*inside;
   float flow=.72+.28*fbm3(float2(px.x/22.-tm*.6,1.3));
   float spdD=clamp(abs(kn.y)/220.,0.,1.);
   float E=pl*(.42+.3*exp(-(pX-px.x)/90.))*flow*sq2.z;
   float sg=trHeat(px.x)*sq.z;
   float pk=exp(-glpow((px.x-hx)/22.,2.))*act*sq.z;
   float dal=(pX-px.x)*dDir;float dg=abs(o6.w)<.5?max(spdD,dI*.8)*exp(-max(dal,0.)/(90.+120.*spdD))*glstep(-3.,3.,dal)*(.35+.65*glpow(.5+.5*sin(dal*.22-tm*30.),3.))*2.:spdD*exp(-max(pX-px.x,0.)/50.)*glstep(pX+3.,pX-3.,px.x)*.5;
   E=max(E,max(sg*1.2,max(pk*2.6,dg*2.)));
   float core=exp(-dy*dy/1.1);float side=exp(-abs(dy)/.9)*inC;float under=(1.-glstep(0.,1.2,abs(dy+cw-.3)))*inC;
   sCol=rc;sEm=(bbF(.38+.4*min(E,1.4))*core*1.15+bbF(.36)*side*.5+bbF(.4)*under*.35)*E;
   float rflash=max(trHeat(rxp)*1.2,spdD*exp(-max(pX-rxp,0.)/55.)*step(rxp,pX+3.)*1.6);
   sEm+=bbF(.5+.2*rflash)*rv*rflash*1.3*inside;addE+=bbF(.45)*exp(-rvd/2.)*rflash*.25*(1.-rv)*inside;
   float bl=max(pk*1.3,max(dg*.8,sg*.35));addE+=bbF(.45+.3*E)*exp(-abs(dy)/6.)*E*.07*(1.-sCov)*inside+bbF(.5)*exp(-abs(dy)/9.)*bl*.35*inside;
   light+=(sg*.4+pk*.6)*exp(-abs(dy)/12.);
   addE+=(bbF(.85)*exp(-length(px-float2(hx,sy))/4.5)*.9+bbF(.55)*exp(-abs(px.x-hx)/26.)*exp(-abs(dy)/9.)*.5)*act;
  }
    float2 q=px-float2(kn.x,sy);float r=length(q);float R0=(G?9.+2.5*kn.z:11.+3.*kn.z);float kc=clamp((R0-r)*ka+.5,0.,1.);
  float spd=clamp(abs(kn.y)/420.,0.,1.);
  if(G){
   float ka=max(spd*.55*(1.-act),kn.z*.0)*(o1.x>2.5?.6:1.);
   if(ka>.003&&rm<.5){float2 lp=px;lp.x+=sign(kn.y)*max(sy-px.y,0.)*.55*spd;float a2;float f=fuelCirc(lp,float2(kn.x,sy),R0-1.,3.5,4.+20.*ka,4.,a2);fuel=max(fuel,fz(ka)*f);haze=max(haze,ka*fuelCirc(lp,float2(kn.x,sy),R0,8.,16.+40.*ka,4.,a2));light+=ka*exp(-max(r-R0,0.)/18.)*.7;}
   float Th=.5+.05*sin(tm*1.1)+.18*spd+.08*kn.z+.2*act;
   float3 kcol,kem;
   if(o2.x<.5){
    float ang=glatan(q.y,q.x)-kn.w;float sp=1.-glstep(.55,1.25,abs(glmod(ang+.6283,1.2566)-.6283)*r);
    float tyre=glstep(R0-3.4,R0-2.4,r);float hub=1.-glstep(1.8,2.8,r);
    kcol=float3(.06,.042,.035)*(1.-.4*q.y/R0);
    kem=grE(Th)*sp*(1.-tyre)*glstep(2.,3.5,r)+grE(Th+.15)*hub+grE(Th*.82)*(1.-glstep(.3,1.1,abs(r-(R0-1.))));
    kcol+=float3(.2,.18,.17)*tyre*glpow(max(0.,-q.y/R0),3.)*.6;
   }else if(o2.x<1.5){
        float s=1.22+.15*kn.z;float2 hq=q/s;float2 cq=hq-float2(0.,1.9);float ha=glatan(cq.y,cq.x);
    float gap=step(-1.5708,ha)*step(ha,-.25);float th=ha>-.25?mix(.45,1.55,glstep(-.25,.9,ha)):1.55;
    float dH=gap>.5?length(cq-4.3*float2(cos(-.25),sin(-.25)))-.45:abs(length(cq)-4.3)-th;
    dH=min(dH,length(cq-float2(0.,-4.3))-1.55);
    float dE=abs(length(hq-float2(0.,-6.3))-2.3)-.85;float dS=sdSeg(hq,float2(0.,-4.2),float2(0.,-2.6))-1.05;
    float dk=min(dH,min(dE,dS))*s;kc=clamp(.5-dk*ka,0.,1.);
    float ins=clamp(-dk/1.6,0.,1.);float lit=.55+.45*clamp(-cq.y/4.3,-1.,1.);
    kcol=float3(.16,.15,.145)*(.4+.6*lit)*(1.-.5*ins);
    kem=grE(Th*(.85+.25*ins)+.04*n2(hq*2.+tm*.4))*(.5+.6*ins)*glstep(-8.,4.,hq.y);
    addE+=grE(.45)*exp(-max(dk,0.)/3.5)*(1.-kc)*.2;
   }else{
        float Rc=R0-1.2;kc=clamp((Rc-r)*ka+.5,0.,1.);float2 vr=vor(q/3.1+float2(kn.w*.05,0.)+7.);float ck=1.-glstep(.02,.13,vr.y-vr.x);
    float Tc=.44+.06*sin(tm*.8)+.16*spd+.2*act;float ny=q.y/max(Rc,1.);
    kcol=float3(.05,.035,.03)*(1.-.45*ny)*(.7+.5*vr.x);
    kem=grE(Tc)*ck*(.6+.4*(1.-r/Rc))+grE(Tc*.8)*glpow(1.-clamp(r/Rc,0.,1.),2.)*.55+grE(Tc*.9)*(1.-glstep(.3,1.2,abs(r-Rc+.6)))*.45;
   }
   sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
   addE+=bbF(.5)*exp(-max(r-R0,0.)/5.)*(1.-kc)*.18;
  }else{
   float ny=q.y/max(r,1.);float tor=clamp((r-(R0-2.4))/2.4,-1.,1.);float bev=sqrt(max(0.,1.-tor*tor));
   float2 kv=vor(q/2.6+7.);float3 kcol=float3(.15,.165,.16)*(.86+.28*kv.x*kv.x)*(.55+.7*(-ny)*bev+.25)+float3(.3)*glpow(max(0.,-ny*bev),6.)*.5;
   float ang=glatan(q.y,q.x)-kn.w*.35;float seg=TAU/6.;float id=floor((ang+seg*.5)/seg);float ca=id*seg;float2 tg=float2(-sin(ca),cos(ca)),rdv=float2(cos(ca),sin(ca));float2 lp=float2(dot(q,tg),dot(q,rdv)-7.9);
   float mk=1.-glstep(.3,.75,runeD(lp/.78,id+3.)*.78);
   float act2=max(clamp(abs(kn.y)/220.,0.,1.),act)*.8+kn.z*.25;
   float well=1.-glstep(4.,5.,r);float core=1.-glstep(2.6,3.6,r);
   kcol=mix(kcol,float3(.006),well*(1.-core));kcol=mix(kcol,float3(.008),mk*.8);kcol+=float3(.12)*(1.-glstep(.3,.8,abs(r-5.1)))*max(0.,ny);
   float cg=.48+.05*sin(tm*1.57)+.25*act2;
   float3 kem=bbF(cg)*core+bbF(cg*.8)*well*(1.-core)*.35*(.5+.5*glstep(2.,4.5,r))+bbF(.36+.3*act2)*mk*(.12+act2*1.6+o4.w*.5);
   sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
   addE+=bbF(.5)*exp(-max(r-4.,0.)/4.)*(1.-kc)*.25*cg+bbF(.5)*exp(-max(r-R0,0.)/5.)*(1.-kc)*act2*.35;
  }
 }
 px=px0;PX=px0;shk+=dspS*2.5+dsp;
  float smA=0.;float3 smC=float3(0.),smE=float3(0.);
 if(smk&&px.y>sy-110.){
  float inb=glstep(x0-6.,x0+30.,px.x)*glstep(x1+6.,x1-30.,px.x);float abv=max(sy-px.y,0.);
  float S,core;
  if(G){
      float ws=exp(-abs(px.x-(pX-5.+3.*sin(abv*.12-tm*.6)))/(4.5+abv*.12))*exp(-abv/30.)*glstep(sy+3.,sy-2.,px.y);
   float bs=exp(-abv/16.)*glstep(sy+6.,sy-1.,px.y)*glstep(pX+10.,pX-30.,px.x)*(o1.w<.5?.35+.4*exp(-max(pX-px.x,0.)/300.):.6*exp(-max(pX-px.x,0.)/130.))*sq2.z;ws*=sq2.z;
   S=max(srcS*.5,max(bs*.8,ws*1.6));core=0.;
   if(S>.004){
    float2 q=float2((px.x+o5.x*abv*.8-tm*o5.x*12.)/16.,(px.y+tm*10.*o2.y)/20.);float2 w=float2(fbm3(q*.6+float2(0.,tm*.05)),fbm3(q*.6+float2(5.2,1.3-tm*.05)));q+=(w-.5)*2.*o5.y;
    float n=fbm3(q);float cap=glstep(sy-80.,sy-30.,px.y);float dens=clamp(glstep(.3,.72,n)*S*amt*cap*1.4,0.,1.);
    smC=float3(.36,.335,.31)*(.65+.55*n);smA=dens*.5*o3.x;smE=bbF(.28)*dens*exp(-abv/8.)*.12*o3.x;
        if(o5.z>.01){float n3=fbm3(q*.55+float2(7.1,-tm*.04));float d2=clamp(glstep(.38,.75,n3)*S*cap*1.9*o5.z,0.,1.);float3 sc=float3(.025,.02,.018)*(.6+.8*n3);
     smC=mix(smC,sc,d2/max(smA+d2,1e-3));smA=max(smA,d2*.85);smE+=bbF(.3)*d2*exp(-abv/7.)*.1;}
        float wm=exp(-abv/14.)*glstep(sy+2.,sy-3.,px.y)*glstep(pX+20.,pX-40.,px.x)*(o1.w<.5?.5+.5*exp(-max(pX-px.x,0.)/260.):exp(-max(pX-px.x,0.)/130.));
    smE+=bbF(.38)*wm*amt*.16*o3.z;haze=max(haze,o3.z*amt*.55*wm);}
  }else{
      float bw=.5+.35*glstep(pX+10.,pX-10.,px.x)+.5*exp(-abs(px.x-pX)/60.);
   float bs=exp(-abv/(Hs*.9))*glstep(sy+9.,sy-1.,px.y)*inb*bw*sq2.z;S=max(srcS,bs);core=clamp(max(srcH,bs*exp(-abv/6.)),0.,1.);
   if(S>.004){
    float drift=o4.z;float2 q=float2((px.x+o5.x*abv*.9-tm*o5.x*10.)/58.,(px.y+tm*drift)/30.);
    float2 w=float2(fbm3(q*.7+float2(0.,tm*.03)),fbm3(q*.7+float2(5.2,1.3-tm*.03)));q+=(w-.5)*1.8*o5.y;
    float n=fbm3(q);float cap=glstep(sy-36.-2.*Hs,sy-10.-Hs,px.y);
    float body=glstep(.28,.62,n);float dens=clamp(body*S*amt*cap*2.,0.,1.);float inner=glstep(.58,.82,n);
    float rim=glstep(.24,.4,n)*(1.-glstep(.4,.62,n))*.6;
    float f2=fbm3(q*float2(1.6,2.4)+float2(3.1,-tm*.04));float fil=glpow(max(0.,1.-abs(2.*f2-1.)),10.)*glstep(.5,.75,n)*.7*o6.y;
    float Sa=clamp(S*cap*1.6,0.,1.)*min(amt,.62)*1.3;float3 gC=(GM*float3(.05,.75,.36));smC=float3(0.);
    if(o4.y<.5){smC=(GM*float3(.03,.17,.095))*(.45+.9*n);smA=dens*.55;smE=gC*(inner*.6+fil*.8+rim*.25+core*.15)*Sa;}
    else if(o4.y<1.5){smC=float3(.05,.066,.058)*(.45+.9*n);smA=dens*.72;smE=gC*(inner*.3+fil*.8+rim*.2)*Sa*.85;}
    else{smC=float3(.006,.008,.007);smA=dens*.9;float rl=glstep(.22,.32,n)*(1.-glstep(.32,.46,n));smE=(GM*float3(.04,.62,.3))*(rl*.9+fil*.35+core*inner*.35)*Sa;}
   }
  }
 }
  if(!G&&rm<.5){for(int i=0;i<16;i++){float4 E=bE[i];if(abs(E.x-2.)>.5||E.y<0.)continue;float4 R=bR[i];if(R.z<=0.)continue;float4 G4=bG[i],H4=bH[i];float ta=E.y-.03;if(ta<0.||ta>1.)continue;
  float kind=bB[i].w;float2 hs=R.zw*.5,c=R.xy+hs;bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;float ds=circ?length(PX-c)-rad:sdRR(PX,c,hs,bA[i].x);float mg=kind<.5?12.:8.;if(ds>mg)continue;
  float sd=E.z>=0.?1.:-1.;float W=circ?rad*2.:R.z;float hh=circ?rad:hs.y;bool smc=kind>2.5&&R.z<80.;bool pan=smc&&R.z>R.w*1.2;float2 o=float2(c.x-sd*(W*.5-(circ?3.:smc?4.:6.)),pan?c.y+2.:c.y+hh*(circ?.15:smc?.08:.6));float2 dir=float2(sd,0.);float RL=(W-(circ?6.:smc?8.:13.))*min(1.,.8+.2*G4.y);
  float2 v=PX-o;float al=dot(v,dir);float pp=v.y;
  float L=RL*(1.-glpow(1.-clamp(ta/.22,0.,1.),2.));float env=glstep(0.,.04,ta)*exp(-max(ta-.2,0.)/(smc?.7:.5));float u=clamp(al/RL,0.,1.);float sd2=float(i)*5.3;
  pp+=((fbm3(float2(al/14.-ta*5.,sd2))-.5)*min(hh*.3,5.)*u+(n2(float2(al/5.-ta*9.,sd2+2.))-.5)*1.5*u)*H4.x;
  float w=min(hh*mix(smc?.42:.3,smc?.24:.14,u),pan?3.4:circ||smc?99.:4.5)*H4.y;float n=fbm3(float2(al/10.-ta*6.,pp/5.)+sd2);
  float body=glstep(.15,.65,n+.55-abs(pp)/(w*1.5))*glstep(L+10.,L-10.,al+(n-.5)*16.)*glstep(-6.,3.,al);
  float core=exp(-glpow(pp/(w*(smc&&!pan?.6:.42)),2.))*glstep(L,L-(smc?10.:20.),al)*(.7+.6*n);
  float f2=fbm3(float2(al/12.-ta*4.,pp/3.)+sd2+9.);float fil=glpow(max(0.,1.-abs(2.*f2-1.)),14.)*body;
  float sm=glstep(.4,.72,fbm3(float2(al/18.-ta*2.5,pp/9.-ta)+sd2+4.))*exp(-abs(pp)/(w*1.6+5.*u))*glstep(-4.,14.,al)*glstep(L+20.,L-8.,al);
  float ev=env*(1.-glstep(.7,1.,ta));float cm=(1.-glstep(-2.5,0.,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y))*(pan?glstep(c.y-5.,c.y-2.,PX.y)*(1.-glstep(c.y+5.,c.y+7.,PX.y)):circ||smc?1.:glstep(c.y+3.,c.y+7.5,PX.y))*glstep(-2.,4.,al)*(1.-glstep(RL-6.,RL+2.,al));
  float fl=exp(-length(PX-o-dir*3.)/(4.+hh*(smc?.45:.2)))*glstep(0.,.03,ta)*(exp(-ta/.12)+(smc?.35*exp(-ta/.4):0.));
  engA=max(engA,sm*.62*ev*min(G4.w,1.5)*cm);float bS=smc&&!pan?1.9:1.;engE+=fxCol(((GM*float3(.06,.8,.4))*(body*.45*bS+fil*1.1*bS)+(GM*float3(.55,1.,.72))*core*(smc?1.6:.9)*bS*G4.z)*ev*(1.-.5*sm)*min(G4.x,1.7)*cm+(GM*float3(.6,1.,.75))*fl*1.2*G4.z*cm,bI[i]);}}
  for(int i=0;i<16;i++){float4 E=bE[i];if(E.x<9.5||E.x>29.5||E.y<0.)continue;float4 R=bR[i];if(R.z<=0.)continue;float4 B=bB[i];float kind=B.w;
  float2 hs=R.zw*.5,c=R.xy+hs;float4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,Sm=G4.w;float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;
  bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;
  float2 q=PX-c;float ds=circ?length(q)-rad:sdRR(PX,c,hs,bA[i].x);
  if(ds>48.)continue;
  float2 ip=circ?c:R.xy+float2(B.x,hs.y);
  float3 eA=float3(0.),eS=float3(0.);float cS=0.;float3 tn=float3(1.);float topY=circ?c.y-sqrt(max(rad*rad-q.x*q.x,0.)):R.y;
  float cl2=glstep(sy+3.,sy+12.,PX.y);
    float mg=kind<.5?12.:8.;float cm=(1.-glstep(mg*.45,mg,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y));
  float fu0=fuel,hz0=haze,ea0=engA,li0=light;float3 ee0=engE;float2 sh0=shk;
  float mn=circ?rad:min(hs.x,hs.y);float2 qn=circ?q/rad:q/hs;float th=glatan(qn.y,qn.x);float inF=1.-glstep(-1.5,.5,ds);
  if(act<10.5){
      float a0=circ?-PI*.5:glatan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(glmod(th-a0+PI,TAU)-PI)/PI;
   float spd=H4.y;float trv=1.-glpow(1.-clamp(at*spd/.34,0.,1.),2.);float lit=glstep(trv+.1,trv-.03,da);
   float env=lit*glstep(0.,.04,at)*(1.-glstep(.75,1.3,at*(.45+.55*spd)));float frt=exp(-glpow((da-trv)/.045,2.))*(1.-glstep(.3,.5,at*spd))*glstep(0.,.03,at)*(1.-glstep(.7,.95,trv));
   float up=glstep(c.y+mn*.2,c.y-mn*.9,PX.y);float Lu=(1.5+(mg-.5)*clamp(H4.x,0.,2.)*.5)*(.15+.85*up)*min(St,1.3);
   float tong=.55+.7*fbm3(float2(PX.x/4.+float(i)*3.,at*3.-PX.y/5.));
   float f=(ds>0.?1.-glpow(clamp(ds/max(Lu,.5),0.,1.),1.1):glstep(-1.5,0.,ds))*max(env*tong*(.35+.65*up),frt*.9)*min(St,1.5);
   if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.7);
   float2 vrh=vor(PX/3.2+float(i));float crh=1.-glstep(.02,.09,vrh.y-vrh.x);eS+=bbF(.34+.25*frt+.1*env*tong)*exp(-max(-ds,0.)/1.6)*(env*.55*tong+frt*1.2)*min(St,1.5)+bbF(.4)*crh*exp(-max(-ds,0.)/4.)*env*.6;
   cS+=.35*exp(-max(-ds,0.)/3.)*lit*glstep(.2,.6,at);
   eA+=bbF(.8)*frt*exp(-max(ds,0.)/2.5)*.6*Gl;light+=env*.45*Gl*exp(-max(ds,0.)/40.);
  }else if(act<11.5){
      float W=circ?rad*2.:R.z;float2 o=circ?c-float2(sd*rad*.92,-rad*.25):float2(sd>0.?R.x+3.:R.x+R.z-3.,c.y+hs.y*.3);
   float2 dir=normalize(float2(sd,-.04-.05*H4.y));float2 v=PX-o;float al0=dot(v,dir);float cu=H4.y*max(al0,0.)*max(al0,0.)/(W*7.);
   float2 v2=v+float2(0.,cu);float al=dot(v2,dir);float pp=dot(v2,float2(-dir.y,dir.x));float np=floor(H4.x+.5);
   for(int j=0;j<4;j++){if(float(j)>=np)break;float tj=at-float(j)*.26;if(tj<0.)continue;
    float env=glstep(0.,.015,tj)*exp(-tj/.3);float Lj=W*(.6+.35*Rc)*(1.-exp(-tj/.045))*(1.-.12*float(j))*(.3+.6*min(St,1.6));float u=clamp(al/max(Lj,1.),0.,1.);float wj=(2.3+max(al,0.)*.24)*(.7+.3*clamp(mn/18.,0.,1.5));
    float nz=.7+.6*n2(float2(al/4.-tj*30.,float(j)+float(i)));
    float f=exp(-glpow(pp/wj,2.))*glpow(1.-u,.7)*glstep(-2.,1.,al)*glstep(Lj,Lj-6.,al)*env*1.6*min(St,1.5)*nz;if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.7);
    float jet=exp(-glpow(pp/(wj*.55),2.))*glpow(1.-u,1.4)*glstep(-2.,1.5,al)*step(al,Lj)*env*nz;eA+=bbF(.5+.4*(1.-u))*jet*1.8*min(St,1.5)+bbF(.9)*exp(-length(v)/((2.4+1.2*Rc)*(.5+.5*min(St,1.6))))*env*min(St,1.5)*Gl;eS+=bbF(.55)*exp(-glpow(pp/(wj*1.4),2.))*glstep(-2.,1.,al)*step(al,Lj)*(1.-u)*env*.5;light+=env*.55*Gl*exp(-length(v)/50.);
    float soot=glstep(.05,.25,tj)*exp(-max(tj-.25,0.)/.35)*glstep(.45,.7,fbm3(v2/5.+float2(-tj*3.,float(j))))*exp(-glpow(pp/(wj*2.2),2.))*glstep(0.,6.,al)*(1.-glstep(Lj*.6,Lj*1.1,al));engA=max(engA,soot*.35*min(Sm,1.5));}
   cS+=.3*exp(-length(PX-o)/6.)*glstep(0.,.1,at);
  }else if(act<12.5){
      float hz=exp(-max(ds,0.)/5.)*glstep(0.,.2,at)*exp(-max(at-.3,0.)/(.3+.7*H4.y));haze=max(haze,hz*.8*H4.y*min(St,1.5));
   float dI=length(PX-ip);float mR=(circ?rad*2.:max(R.z,R.w*1.6))*(.6+.5*Rc);float nr=floor(H4.x+.5);float lens=0.;
   for(int j=0;j<3;j++){if(float(j)>=nr)break;float tj=at-float(j)*.17;if(tj<0.)continue;float Rj=mR*(1.-glpow(1.-clamp(tj/.8,0.,1.),2.2));float fade=(1.-glstep(.3,.9,tj))*glstep(0.,.05,tj);float wl=4.+2.*Rc;float wv=dI-Rj;lens+=-(1.-2.*wv*wv/(wl*wl))*exp(-glpow(wv/wl,2.))*fade*(1.-.22*float(j));}
   float aft=glstep(.03,.2,at)*exp(-max(at-.45,0.)/(.2+.6*H4.y))*(.5+.5*H4.y)*inF;lens+=((fbm3(PX/3.5+float2(0.,at*9.))-.5)*2.2+(fbm3(PX/8.+float2(at*4.,3.))-.5)*1.2)*aft;
   float rimE=glstep(0.,.04,at)*exp(-max(at-.08,0.)/.4)*min(St,1.5);eS+=bbF(.42+.12*exp(-at/.15))*exp(-glpow((ds+.6)/1.3,2.))*rimE*1.3*(.75+.5*n2(float2(th*8.,at*10.)));eA+=bbF(.4)*exp(-max(ds,0.)/2.5)*step(0.,ds)*rimE*.4*Gl;
   tn=float3(1.+.75*lens*min(St,1.5));eS+=(bbF(.36)*max(lens,0.)*.22+float3(.05,.035,.02)*abs(lens))*inF*min(St,1.5)*(1.-.85*aft);
   float wbE=glstep(.05,.18,at)*exp(-max(at-.35,0.)/(.25+.4*H4.y))*min(St,1.5)*(.6+.4*H4.y)*inF;float bnd=sin(PX.y*1.1+at*34.+sin(PX.x*.21)*2.+(fbm3(PX/6.)-.5)*4.);eS+=bbF(.4)*glpow(max(bnd,0.),4.)*wbE*.26*(.5+fbm3(PX/9.+at*2.));tn*=1.+.18*bnd*wbE;
   float swp=clamp((at-.04)/.5,0.,1.);float xs=circ?c.x+rad*(2.*swp-1.):R.x+R.z*swp;float lnE=glstep(0.,.05,at-.04)*(1.-glstep(.45,.6,at));float lq=(PX.x-xs+3.*sin(PX.y*.2+at*14.))/3.2;
   eS+=(bbF(.5)*exp(-lq*lq)*1.1+bbF(.4)*exp(-abs(lq)/3.)*.35)*lnE*inF*min(St,1.5)*(.8+.4*n2(float2(PX.y*.4,at*12.)));
   eS+=bbF(.36)*exp(-at/.18)*glstep(0.,.03,at)*inF*.35*min(St,1.5);light+=exp(-at/.2)*.35*Gl*exp(-max(ds,0.)/30.);
  }else if(act<13.5){
      float spd=H4.x;float W=circ?rad*2.:R.z;float xa=circ?c.x-rad:R.x;float u=clamp(at*spd/.55,0.,1.2);float fx=sd>0.?xa-4.+(W+10.)*u:xa+W+4.-(W+10.)*u;
   float nF=fbm3(float2(PX.y/6.,at*1.4+float(i)))-.5;float nF2=n2(PX*.4+float(i))-.5;
   float beh=(sd>0.?fx-PX.x:PX.x-fx)+nF*13.+nF2*3.+(PX.y-c.y)*.55;float env=glstep(0.,.04,at)*(1.-glstep(.6/spd,.85/spd,at));
   float rim=exp(-glpow(beh/1.1,2.))*inF*env;float glow=exp(-glpow((beh-2.5)/3.5,2.))*inF*env;
   float h=topY-PX.y;float Lw=min(mg-1.,(3.+6.*H4.y)*min(St,1.5));float lick=exp(-glpow((beh+1.)/(3.+2.*H4.y),2.))*env*(.55+.7*n2(float2(PX.x/3.,at*9.)));
   float f=lick*(h>0.?1.-glpow(clamp(h/Lw,0.,1.),1.2):inF*.35*glstep(.45,.8,n2(PX*.5+at*4.)))*(.9+.2*H4.y)*min(St,1.8);if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.6);
   float burnt=glstep(0.,7.,beh)*inF;float cool=exp(-max(at-.4,0.)/1.);float2 vr=vor(PX/3.6+float(i));float cr=1.-glstep(.02,.08,vr.y-vr.x);
   cS+=.5*burnt*(1.-glstep(1.6,3.2,at))*min(1.,.3+.7*St);eS+=(bbF(.3+.18*cool)*cr*burnt*cool*.6*exp(-max(beh-6.,0.)/14.)*(.3+.7*glstep(.35,.7,fbm3(PX/8.)))+(bbF(.5)*rim*1.1+bbF(.4)*glow*.45))*(.1+.9*min(St,2.));
   light+=env*.45*Gl*exp(-abs(PX.x-fx)/40.)*exp(-max(ds,0.)/30.);
  }else if(act<14.5){
      float nd=floor(H4.x+.5);float vis=H4.y;float Wd=circ?rad*1.2:R.z-14.;float sc=.55+.45*clamp(mn/18.,0.,1.);
   for(int j=0;j<7;j++){if(float(j)>=nd)break;float fj=float(j);float hj=h21(float2(fj,float(i)*3.1));
    float xj=c.x+(nd>1.5?(fj/(nd-1.)-.5)*Wd:0.)+(hj-.5)*5.;float yb=circ?c.y+sqrt(max(rad*rad-(xj-c.x)*(xj-c.x),0.))-1.:R.y+R.w-1.;
    float tj=(at-.12*hj-fj*.08)*vis;if(tj<0.)continue;float form=glstep(0.,.4,tj);float st=glstep(.3,.9,tj);float fall=max(tj-(1.+.25*hj),0.);
    float yD=yb+1.+(2.5+3.*Rc)*sc*st+(mg+6.)*min(fall*fall*6.,1.6);float rB=(1.3+1.3*form)*sc;
    float2 dq=PX-float2(xj,yD);float ell=length(float2(dq.x*(1.+.35*clamp(-dq.y/rB,0.,2.)),dq.y*(.5-.14*st)))-rB;
    float neckW=mix(.9,.25,st)*sc;float dN=fall>0.?9.:sdSeg(PX,float2(xj,yb),float2(xj,yD-rB))-neckW;
    float dS=length((PX-float2(xj,yb+.5))*float2(.7,1.2))-(1.+1.3*form)*sc*(1.-.4*st);
    float dm=min(min(ell,dS),dN);float m=1.-glstep(-.6,.6,dm);float core=1.-glstep(-rB*.9,0.,ell);
    float T=(.62-.26*glstep(0.,.6,fall))*(.78+.3*core)*(.85+.15*clamp(dq.y/rB+.5,0.,1.));float fz2=1.-glstep(mg*.55,mg,yD-yb);
    eA+=(bbF(T)*m*(.95+.45*core)+bbF(T*.75)*exp(-max(dm,0.)/2.2)*.5*Gl)*fz2*min(St,1.6);}
   eS+=bbF(.4)*glstep(c.y,c.y+mn,PX.y)*exp(-max(-ds,0.)/2.5)*glstep(0.,.2,at)*exp(-max(at-.9,0.)/.8)*.9*min(St,1.5);
   light+=glstep(0.,.2,at)*exp(-max(at-.8,0.)/.8)*.25*Gl*exp(-max(ds,0.)/30.);
  }else if(act<15.5){
      float u=clamp(at/.8,0.,1.);float2 cp,cs;
   if(circ){float a0=-PI*.5-sd*.5,a1=a0+sd*H4.y*u*2.4*(.3+.55*min(St,1.6));cp=c+rad*float2(cos(a1),sin(a1));float aa=glatan(q.y,q.x);float lo=min(a0,a1),hi=max(a0,a1);float am=glmod(aa-lo+PI,TAU)-PI;
     float onArc=step(0.,am)*step(am,hi-lo);float tpass=(hi-lo)>1e-3?(sd>0.?am:(hi-lo)-am)/(hi-lo)*u*.8:0.;eS+=bbF(.62*exp(-max(at-tpass,0.)/.35))*exp(-glpow((length(q)-rad+1.)/1.,2.))*onArc*St;}
   else{float xs=clamp(ip.x,R.x+8.,R.x+R.z-8.);float xe=clamp(xs+sd*H4.y*R.z*.5*u*(.3+.55*min(St,1.6)),R.x+8.,R.x+R.z-8.);cp=float2(xe,R.y+1.);float lo=min(xs,xe),hi=max(xs,xe);
     float onL=glstep(lo-1.,lo,PX.x)*glstep(hi+1.,hi,PX.x);float tpass=abs(PX.x-xs)/max(abs(xe-xs),1.)*u*.8;eS+=bbF(.62*exp(-max(at-tpass,0.)/.35))*exp(-glpow((PX.y-(R.y+1.6))/1.4,2.))*onL*St*1.4;}
   float env=glstep(0.,.04,at)*(1.-glstep(.75,.95,at));float dc=length(PX-cp);
   eA+=bbF(1.)*exp(-dc/(1.6+1.4*min(St,1.6)))*env*2.*min(St,1.5)+bbF(.6)*exp(-dc/(4.+5.*min(St,1.6)))*env*.7*Gl*min(St,1.5);light+=env*.7*Gl*exp(-dc/45.);
  }else if(act<16.5){
      float turns=H4.x;float env=glstep(0.,.12,at)*(1.-glstep(1.3,1.8,at));float u=clamp(at/1.25,0.,1.);float ex=circ?rad:hs.x,ey=circ?rad:hs.y;
   for(int j=0;j<22;j++){float fj=float(j);float hj=h21(float2(fj,float(i)+5.));float h2=h21(float2(fj,9.3));float uj=clamp(u*1.15-hj*.12+.05,0.,1.);if(uj<=0.)continue;
    float an=fj/22.*TAU+uj*turns*TAU*sd*(.8+.4*h2)+hj*2.;float off=mix(mg*.75,-1.5,uj*uj)*(.4+.6*h2)+(n2(float2(fj,at*3.))-.5)*2.;float lift=mg*.45*H4.y*uj;
    float2 P=c+float2(cos(an)*(ex+off),sin(an)*(ey+off)*.5+(h2-.5)*ey*1.3-lift);float2 tg=normalize(float2(-sin(an)*(ex+off),cos(an)*(ey+off)*.85)+1e-4)*sd;
    float dS=sdSeg(PX,P-tg*(.6+1.2*h2),P);float hid=step(sin(an),-.05)*inF;float T=(.7-.3*uj)*(.75+.45*hj)*(.8+.2*sin(at*23.+fj*4.));float a=env*(1.-hid*.92)*(1.-glstep(.85,1.,uj));float sz=.35+.55*h2;
    eA+=(bbF(T)*(1.-glstep(sz*.5,sz+.8,dS))*1.6+bbF(T*.85)*exp(-dS/2.6)*.45*Gl)*a*min(St,1.6);}
   light+=env*.25*Gl*exp(-max(ds,0.)/20.);
   haze=max(haze,exp(-max(ds,0.)/6.)*env*.5);eS+=bbF(.36)*exp(-max(-ds,0.)/3.)*env*.4*St;light+=env*.3*Gl*exp(-max(ds,0.)/40.);
  }else if(act<17.5){
      float hold=H4.x;float pk=min(St,1.6);float up=glstep(0.,.28,at);float dn=1.-glstep(.6+hold,2.+hold,at);
   float2 hp=circ?c:float2(ip.x,c.y+hs.y*.2);float dI=length((PX-hp)*float2(1.,1.25))+(fbm3(PX/5.+float(i))-.5)*mn*.35;float L=(3.+mn*(circ?.75:.45)*Rc+(circ?0.:hs.x*.24))*(.3+.7*up)*(circ?1.:1.2);
   float n=fbm3(PX/6.+float(i)*2.);float vr=vor(PX/5.+float(i)).x;
   float T=((circ?.6:.52)*pk)*up*dn*exp(-max(dI,0.)/L)*(.85+.25*n)*inF;float brush=.75+.5*n2(float2(PX.x*.12,PX.y*1.6)+float(i));
   float bw=.016;float k1=exp(-glpow((T-.07)/bw,2.)),k2=exp(-glpow((T-.11)/bw,2.)),k3=exp(-glpow((T-.15)/bw,2.)),k4=exp(-glpow((T-.195)/(bw*1.3),2.));
   bool smallP=circ||R.z<80.;float3 sheen=float3(.95,.75,.32)*k1+float3(.85,.45,.2)*k2+(float3(.5,.22,.3)*k3*.3+float3(.2,.3,.6)*k4*.2)*(smallP?.7:1.);float tw=H4.y*(smallP?.9:1.);
   tn=mix(float3(1.),float3(1.)+sheen*1.6,tw*inF);eS+=sheen*.14*tw*(.55+.6*vr)*brush*inF;cS+=.08*glstep(.25,.35,T)*inF;
   eS+=bbF(T*.95+.04)*glstep(.18,.36,T)*(.7+.5*n)*(circ?(kind>1.5?1.6:2.6):1.9)*(.45+.6*Gl)+(smallP?bbF(.26+.3*T)*glstep(.06,.3,T)*(.6+.5*n)*(circ?1.5:.9)*(.3+.75*Gl):float3(0.));
   haze=max(haze,up*dn*.6*exp(-max(ds,0.)/8.)*step(PX.y,c.y+2.)*(.4+.6*Sm));light+=T*(circ?1.2:1.8)*Gl*exp(-max(ds,0.)/40.);eA+=bbF(.3)*T*.5*exp(-max(ds,0.)/4.)*step(0.,ds)*Gl;
  }else if(act<18.5){
      float coil=glstep(0.,.38,at);float tight=glstep(.3,.42,at)*(1.-glstep(.95,1.4,at));
   float a0=circ?-PI*.5:glatan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(glmod(th-a0+PI,TAU)-PI)/PI;float on2=glstep(coil+.06,coil-.02,da);
   float up=glstep(c.y+mn*.3,c.y-mn*.9,PX.y);float Lu=min(mg-1.,(2.+5.*min(St,1.5))*(.2+.8*up));float tong=glstep(.45,.8,fbm3(float2(th*9.+float(i),at*3.2-PX.y*.08)))*1.2;
   float ht=on2*(.25+.75*tight)*(1.-glstep(1.,1.5,at))*up;float dc=ds-3.5;
   float f=(dc>0.?1.-glpow(clamp(dc/max(Lu,.5),0.,1.),1.2):glstep(-2.5,0.,dc))*ht*tong*min(St,1.5);if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.6);
   eS+=bbF(.34+.15*tight)*exp(-glpow(ds/.8,2.))*tight*.3*St;eA+=bbF(.4)*exp(-max(ds,0.)/3.)*step(0.,ds)*ht*.4*Gl;light+=ht*.6*Gl*exp(-max(ds,0.)/40.);
  }else if(act<20.5){
      float fl=(.6+.4*sin(at*70.))*exp(-at/.5)*glstep(0.,.03,at);eS+=(GM*float3(.08,.75,.38))*fl*.7*exp(-max(-ds,0.)/6.)*St;light+=fl*.6*Gl*exp(-max(ds,0.)/50.);
  }else if(act<21.5){
   float e=glstep(0.,.2,at)*(1.-glstep(.9,1.3,at));eS+=(GM*float3(.06,.7,.34))*e*.7*exp(-max(-ds,0.)/4.)*St;eA+=(GM*float3(.05,.6,.3))*e*.35*exp(-max(ds,0.)/3.)*step(0.,ds)*Gl;light+=e*.3*Gl*exp(-max(ds,0.)/50.);
  }else if(act<22.5){
      float2 ipf=circ?R.xy+B.xy:float2(ip.x,c.y+hs.y*.15);float dI=length(PX-ipf);float fl=exp(-at/.12)+.55*exp(-at/.6);float big=clamp(mn/18.,.85,1.4)*(circ?1.:1.2);
   eA+=(float3(.75,1.,.85)*exp(-dI/(4.+4.*big))*1.5+(GM*float3(.06,.8,.4))*exp(-dI/(16.*big))*.7)*fl*Gl*min(St,1.5);
   float Rmax=(circ?rad:max(hs.x,hs.y))*(.8+.4*Rc);float Rr=Rmax*(1.-glpow(1.-clamp(at/.32,0.,1.),2.));float ring=exp(-glpow((dI-Rr)/(1.4+.8*big),2.))*exp(-at/.45)*(1.-glstep(-2.5,-.5,ds));eS+=(GM*float3(.1,.85,.45))*ring*1.4*St;
   for(int j=0;j<12;j++){float fj=float(j);float hj=h21(float2(fj,float(i)+2.));float aj=-PI*.5+(hj-.5)*PI*1.7;float2 dj=float2(cos(aj),sin(aj));float rj=(3.+(mn+mg)*(.7+.5*h21(float2(fj,9.))))*eo3(at/.4)*1.25;
    float2 P=ipf+dj*rj+float2(0.,30.*at*at);float dS=sdSeg(PX,P-dj*min(rj*.6,9.),P);float a=exp(-at/.6)*glstep(0.,.02,at);eA+=(GM*float3(.55,1.,.72))*(1.-glstep(.25,.9,dS))*a*1.3*min(St,1.5)+(GM*float3(.06,.8,.4))*exp(-dS/2.)*a*.2*Gl;}
   float spt=exp(-glpow(dI/((4.2+3.*H4.y)*big),2.));float Tm=H4.x*(.85*exp(-at/1.)+.15*exp(-at/2.2));eS+=bbF(.22+.62*Tm)*spt*2.4*min(St,1.4)+bbF(.34)*exp(-dI/(9.*big))*Tm*.6*min(St,1.4)+(GM*float3(.06,.8,.4))*exp(-dI/(6.*big))*Tm*.5*min(St,1.4);
   cS+=.38*H4.y*spt*glstep(0.,.05,at);eS+=float3(.1)*exp(-glpow((dI-(3.6+2.*H4.y)*big)/.8,2.))*H4.y*glstep(0.,.05,at)*.6;light+=fl*.9*Gl*exp(-dI/50.);
  }else if(act<23.5){
      float cs=(3.5+3.5*H4.x)*clamp(mn/16.,.65,1.2);float2 hp=(PX-c)/cs;float2 r2=float2(1.,1.732);float2 hh=r2*.5;float2 a=glmod(hp,r2)-hh;float2 b=glmod(hp-hh,r2)-hh;float2 gv=dot(a,a)<dot(b,b)?a:b;float2 id=hp-gv;
   float hd=max(dot(abs(gv),normalize(float2(1.,1.732))),abs(gv).x);float line=1.-glstep(.0,.08,.5-hd);
   float dI=length(PX-ip);float m=glstep(0.,.08,at-dI/(220.*H4.y));float rp=exp(-glpow((dI-at*170.*H4.y)/6.,2.))*step(at,.6);
   float alive=1.-glstep(.0,.08,at-(.62+.35*h21(id+float(i))));float inF2=1.-glstep(-.5,1.,ds);float fres=exp(-max(-ds,0.)/3.5);float edge=exp(-glpow(ds/1.,2.));
   float3 e=(GM*float3(.1,.9,.45))*(line*(.22+.78*fres)*.65+rp*line*1.2+fres*.1+edge*.55)*m*alive*inF2;
   eA+=e*min(St,1.6)*(.6+.4*Gl);light+=m*alive*.25*Gl*exp(-max(ds,0.)/30.);
  }else if(act<24.5){
      float coil=glstep(0.,.38,at);float tight=glstep(.3,.42,at)*(1.-glstep(.95,1.4,at));
   float a0=circ?-PI*.5:glatan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(glmod(th-a0+PI,TAU)-PI)/PI;float on2=glstep(coil+.06,coil-.02,da)*(1.-glstep(1.,1.5,at));
   eS+=(GM*float3(.06,.7,.34))*exp(-glpow((ds+1.4)/1.3,2.))*tight*1.5*St+(GM*float3(.05,.5,.25))*exp(-max(-ds,0.)/5.)*on2*.25*St;eA+=(GM*float3(.05,.6,.3))*exp(-max(ds,0.)/2.5)*step(0.,ds)*on2*(.3+.7*tight)*.4*Gl;light+=on2*.3*Gl*exp(-max(ds,0.)/40.);
  }else if(act<25.5){
      float nw=min(7.,floor(H4.x+.5)+(circ||R.z<80.?0.:2.));float Wd=circ?rad*1.3:R.z*.82;float top=circ?c.y-rad:R.y;float y0=top+mn*.7;float cap=mn*.7+mg;
   for(int j=0;j<7;j++){if(float(j)>=nw)break;float fj=float(j);float hj=h21(float2(fj,float(i)+1.7));float xw=c.x+((nw>1.5?fj/(nw-1.):.5)-.5)*Wd;
    float tj=at-fj*.07-hj*.1;if(tj<0.)continue;float rise=min(tj*(34.+20.*Rc),cap);float hy=y0-PX.y;if(hy<-4.||hy>rise+10.)continue;
    float cu=H4.y;float pxw=xw+sin(hy*.16*cu+tj*2.6+hj*6.3)*(2.+hy*.25)*cu+(hj-.5)*hy*.3;float w=(circ||R.z<80.?2.2:3.2)+hy*.13;float pxw2=pxw+(2.5+hy*.22)*sin(hy*.21+tj*3.1+hj*4.)*cu;float dx=min(abs(PX.x-pxw),abs(PX.x-pxw2)*1.3);
    float n=fbm3(float2(PX.x/7.,(PX.y+tj*35.)/9.)+fj*3.1);float body=exp(-glpow(dx/(w*1.7),2.))*glstep(rise+8.,rise-10.,hy)*glstep(-4.,4.,hy)*glstep(.2,.6,n+.25)*glstep(cap+2.,cap-8.,hy);
    float fade=1.-glstep(.85,1.5,tj);engA=max(engA,body*.92*fade*min(Sm,1.5));engE+=fxCol((GM*float3(.04,.42,.22))*body*(.25+.35*glstep(.4,.8,n))*fade*min(St,1.6)*(.4+.6*Gl),I4);
    engE+=fxCol((GM*float3(.08,.85,.42))*(exp(-glpow(dx/(w*.5),2.))*2.1*glstep(rise+4.,rise-16.,hy)+body*glstep(.5,.8,n)*.7)*fade*min(St,1.6)*body*(.4+.6*Gl)+(GM*float3(.5,1.,.7))*exp(-glpow(dx/(w*.22),2.))*glstep(rise+2.,rise-10.,hy)*body*fade*.9*Gl,I4);}
   eS+=(GM*float3(.06,.7,.34))*exp(-max(-ds,0.)/4.)*glstep(0.,.1,at)*(1.-glstep(.9,1.4,at))*.6*St;light+=glstep(0.,.1,at)*(1.-glstep(.9,1.4,at))*.35*Gl*exp(-max(ds,0.)/40.);
  }else if(act<26.5){
      float colp=glstep(.6,1.,at);float2 e2=qn*(1.+1.6*colp);float r=length(e2);float an=glatan(e2.y,e2.x);
   float env=glstep(0.,.15,at)*(1.-glstep(.85,1.,at));float arms=floor(H4.y+.5);float spin=H4.x*sd;
   float an2=an+(1.3/(r+.2))*(.4+at*2.)*spin;float2 p2=float2(cos(an2),sin(an2))*r*2.6;
   float f1=fbm3(p2*1.4+float(i)*3.);float fil=glpow(max(0.,1.-abs(2.*f1-1.)),12.);float armM=.4+.6*glpow(.5+.5*sin(an2*arms),2.);
   float f2=fbm3(p2*.9+float2(5.,1.));float rm2=glstep(1.05,.75,r)*glstep(.0,.3,r);
   engA=max(engA,glstep(.45,.75,f2)*rm2*.45*env*min(Sm,1.5)*inF);
   engE+=fxCol((GM*float3(.08,.85,.42))*(fil*armM*rm2*1.15+glstep(.6,.85,f2)*rm2*.2)*env*min(St,1.6)*inF+float3(.7,1.,.8)*exp(-r*4.)*exp(-glpow((at-.9)/.05,2.))*1.4*Gl*inF,I4);
   light+=env*.35*Gl*exp(-max(ds,0.)/40.);
  }else if(act<27.5){
      float ng=floor(H4.x+.5);float ws=H4.y*1.35;float fade=1.-glstep(1.5,2.2,at);float fl=exp(-glpow((at-(.62/ws+.12))/.07,2.));
   float2 lp;float gi;float gs=1.35;
   if(circ){float aa=glatan(q.y,q.x)+PI*.5;float seg=TAU/ng;gi=floor(glmod(aa,TAU)/seg);float ca=(gi+.5)*seg-PI*.5;float2 tg=float2(-sin(ca),cos(ca)),rd=float2(cos(ca),sin(ca));lp=float2(dot(q,tg),(rad-5.)-dot(q,rd));gs=1.75;}
   else if(R.z<80.){float2 ih=hs-5.;float Pp=4.*(ih.x+ih.y);float sp=perim(PX,c,ih);float seg=Pp/ng;gi=floor(sp/seg);lp=float2(sp-(gi+.5)*seg,sdRR(PX,c,ih,max(bA[i].x-5.,1.)));gs=1.3;if(abs(lp.y)>4.5)lp=float2(99.);}
   else{float xa=R.x+16.,xb=R.x+R.z-16.;float cw=(xb-xa)/ng;gi=floor((PX.x-xa)/cw);lp=float2(PX.x-(xa+(gi+.5)*cw),PX.y-(R.y+R.w-9.5));if(gi<0.||gi>=ng)lp=float2(99.);}
   float ord=sd>0.?gi:ng-1.-gi;float tj=at-ord/ng*(.6/ws);float app=glstep(0.,.05,tj);float hot=tj>0.?exp(-tj/.12):0.;
   float gd=runeD(lp/gs,gi*3.+float(i)*7.)*gs;float m=(1.-glstep(.35,.9,gd))*step(abs(lp.y),6.5)*step(abs(lp.x),5.);
   cS+=.6*m*app*fade;eS+=bbF(.42+.3*hot+.2*fl)*m*(app*1.05+hot*1.6+fl*1.4)*fade*St+(GM*float3(.04,.4,.2))*exp(-gd/1.5)*step(abs(lp.y),7.)*step(abs(lp.x),5.5)*(app*.4+hot+fl)*.8*Gl;
   if(circ){float bandR=exp(-glpow((length(q)-(rad-5.))/2.6,2.));eS+=(GM*float3(.06,.7,.36))*bandR*(app*.45+fl*1.6)*fade*min(St,1.6)*(.3+.7*Gl);eA+=(GM*float3(.05,.6,.3))*exp(-max(ds,0.)/3.)*step(0.,ds)*(fl*1.2+app*.25)*fade*Gl*min(St,1.6);light+=(fl+app*.2)*fade*.5*Gl*exp(-max(ds,0.)/40.);}
  }
  if(fuel>fu0+1e-4)fS=clamp(min(R.z,R.w)/60.,.6,1.);
  fuel=fu0+(fuel-fu0)*cm;haze=hz0+(haze-hz0)*cm;engA=ea0+(engA-ea0)*cm;engE=ee0+(engE-ee0)*cm;shk=sh0+(shk-sh0)*cm;
  float cmL=(1.-glstep(mg,mg+30.,ds))*(c.y<sy?1.:glstep(sy-6.,sy+10.,PX.y));light=li0+(light-li0)*cmL;
  eA*=cm;
  addE+=fxCol(eA,I4);
  if(ds<1.){float cv=clamp(.5-ds*ka,0.,1.)*step(.01,mCov);mEm+=fxCol(eS,I4)*cv;mCol*=1.-cS*cv;mCol*=mix(float3(1.),tn,cv);}
 }

  if(sq.y>=0.&&rm<.5){float2 lq=px-float2(pX,sy);float dl=length(lq);float at=sq.y;
  if(G&&abs(sq.x)<.5){addE+=grE(.7)*exp(-max(dl-10.,0.)/3.)*step(9.,dl)*exp(-at/.6)*glstep(0.,.03,at)*1.1*sq.z+grE(.5)*exp(-dl/26.)*exp(-at/.4)*.3*sq.z;light+=exp(-at/.3)*.35*sq2.x*exp(-dl/50.);}
    if(G&&abs(sq.x-30.)<.5){float ev=glstep(0.,.06,at)*exp(-max(at-.2,0.)/.4);float fl=.6+.55*n2(float2(px.x/5.,tm*3.2));float h=sy-6.-px.y;float wx=exp(-glpow(lq.x/(14.+10.*sq.w),2.));
   float Lu=(26.+30.*min(sq.z,1.6))*wx*fl*sqrt(ev);float sv=h>0.?1.-glpow(clamp(h/max(Lu,.5),0.,1.),1.3):clamp(1.-(px.y-sy+6.)/4.,0.,1.)*step(.05,ev*wx);fuel=max(fuel,sv*ev*wx);haze=max(haze,ev*wx*clamp(1.-h/(Lu*2.+1.),0.,1.));light+=ev*.4*sq2.x*exp(-dl/40.);}
  if(abs(sq.x-32.)<.5){haze=max(haze,glstep(0.,.1,at)*exp(-at/.6)*exp(-glpow(lq.y/10.,2.))*exp(-abs(lq.x)/(30.+60.*sq.w))*.8*sq.z);light+=exp(-at/.15)*.4*sq2.x*exp(-dl/40.);if(G)addE+=grE(.58)*exp(-max(dl-11.,0.)/3.5)*step(10.,dl)*exp(-at/.5)*glstep(0.,.03,at)*1.4*sq.z+grE(.45)*exp(-dl/34.)*exp(-at/.55)*.5*sq.z;}
  if(abs(sq.x-35.)<.5){float Rb=(12.+34.*sq.w)*(1.-glpow(1.-clamp(at/.3,0.,1.),2.));float n=fbm3(float2(px.x/16.,px.y/12.-at*.5)+3.);float dd=dl-Rb+(n-.5)*16.;
    float dns=(1.-glstep(-6.,6.,dd))*glstep(.25,.55,n)*(1.-glstep(.5,1.3,at));engA=max(engA,dns*.75*min(sq2.y,1.5));
    float f2=fbm3(float2(px.x/12.,px.y/7.)+at*.8);float fil=glpow(max(0.,1.-abs(2.*f2-1.)),16.)*dns;engE+=(GM*float3(.06,.85,.42))*(fil*1.2+glstep(.55,.85,n)*dns*.35)*sq.z*(1.-glstep(.4,1.,at))*sq2.x;}
 }
  if(dI>.01&&rm<.5){float2 lq=px-float2(pX,sy);float dl=length(lq);
  if(G&&abs(o6.w-30.)<.5){float lx=px.x+dDir*max(sy-px.y,0.)*(.5+.4*dSp);float al=(pX-lx)*dDir;float env=glstep(-6.,4.,al)*(1.-glstep(16.,46.+90.*dSp,al));
   float fl=.6+.55*n2(float2(lx/5.,tm*3.2));float h=sy-5.-px.y;float Lu=(12.+20.*dI*min(sq.z,1.6)*(.6+.4*sq.w*2.))*(1.-.55*glstep(0.,60.,al))*fl;
   float sv=h>0.?1.-glpow(clamp(h/Lu,0.,1.),1.3):clamp(1.-(px.y-sy+5.)/4.,0.,1.);fuel=max(fuel,sv*env*dI);haze=max(haze,env*dI*clamp(1.-h/(Lu*2.),0.,1.));light+=env*dI*.25*exp(-abs(lq.y)/20.);}
  if(G&&abs(o6.w-32.)<.5){float w=exp(-dot(lq,lq)/(28.*28.));haze=max(haze,w*.85*dI);addE+=grE(.5)*exp(-max(dl-10.,0.)/3.)*step(9.,dl)*.5*dI*(.6+.4*sin(tm*25.))+grE(.42)*exp(-dl/24.)*.25*dI;}
  if(!G&&abs(o6.w-35.)<.5){float al=(pX-px.x)*dDir;float2 sq2p=float2(px.x+dDir*tm*30.,px.y-tm*14.);float n=fbm3(sq2p/float2(11.,9.)+3.);float trail=exp(-max(al,0.)/(30.+50.*dSp))*glstep(-16.,0.,al);
   float rad=(10.+8.*sq.w)*(1.+.6*glstep(0.,40.,al));float dd=length(float2(lq.x*.8,(lq.y+4.)*1.15))-rad*(.6+.6*trail);float dns=(1.-glstep(-5.,7.,dd+(n-.5)*14.))*glstep(.28,.6,n)*dI;
   engA=max(engA,dns*.95*min(sq2.y,1.5));float f2=fbm3(float2(px.x/9.,px.y/6.)+tm*.7);engE+=(GM*float3(.06,.85,.42))*(glpow(max(0.,1.-abs(2.*f2-1.)),10.)*1.8+glstep(.5,.85,n)*.6+exp(-max(dd,0.)/4.)*.25)*dns*min(sq.z,1.5)*sq2.x;}
 }
 if(rm>.5){fuel=0.;haze=0.;bfuel=0.;}
 float3 col=lightCol*light*.075;float A=0.;
 float3 fc=float3(0.);float fd=0.;
 if(fuel>.004){
  float hgt=1.-fuel;
  if(G){
   float2 q=px/(13.5*fS);q.y+=tm*1.9/fS;q.x-=o5.x*(hgt*2.4+tm*1.1);
   float2 w=float2(fbm3(q*.45+float2(0.,tm*.18)),fbm3(q*.45+float2(5.2,1.3+tm*.18)));
   q+=(w-.5)*(1.+2.3*hgt)*o5.y;
   float n=fbm(q*float2(1.75,.5));float N=clamp((n-.5)*2.7,-1.,1.);
   float nk=min(1.,fuel*3.5);float v=fuel*1.12-.38+N*(.26+.56*hgt)*nk;
   fd=glstep(0.,.12,v);
   float T=(.25+.5*clamp(v*1.2,0.,1.))*(.84+.3*n);
   fc=(fI.w>.5?bbP(T,fI.xyz,float3(1.),7.):bbF(T))*glstep(0.,.22,fd);
  }else{
      float2 q=px/22.;q.y+=tm*.35;
   float2 w=float2(fbm3(q*.6+float2(0.,tm*.08)),fbm3(q*.6+float2(4.1,2.7+tm*.08)));
   q+=(w-.5)*(1.4+2.2*hgt);
   float n=fbm(q*float2(1.,.7));
   float dens=glstep(.42,.78,n)*glstep(0.,.6,fuel)*.55;
   fc=(GM*float3(.16,.3,.24))*dens*.55+bbF(.3)*dens*.35;fd=dens*.25;
  }
 }
 if(!G)smA*=1.-.8*glstep(7.,3.,abs(px.y-sy))*step(x0-8.,px.x)*step(px.x,x1+8.);
 /* the film is not here: col is light already multiplied by its cover A, so every mix also moves A */
 smA=clamp(smA,0.,1.);engA=clamp(engA,0.,1.);
 col=mix(col,smC*(1.+lightCol*light*.6),smA)+smE;A=mix(A,1.,smA);
 float over=mCov*glstep(.5,3.5,mIn);
 float dk=clamp(fd*(G?.12:.05)+fd2*.1,0.,1.);col=col*(1.-dk)+fc+fc2;A=1.-(1.-A)*(1.-dk);
 if(mCov>0.){float3 bc=mCol*(1.+lightCol*light*(G?1.6:.2))+mEm;col=mix(col,bc*(1.-fd2*.25)+fc2+fc*(1.-over*.45),mCov);A=mix(A,max(A,.93),mCov);}
 if(sCov>0.){col=mix(col,sCol*(1.+lightCol*light*1.2),sCov);A=mix(A,1.,sCov);}col+=sEm*max(sCov,.0)+addE;
 if(sCov>0.)col+=(fc+fc2)*sCov*.85;
 float vl=G?max(mCov,sCov)*.3:max(mCov*.85,sCov*.12);col=mix(col,smC,smA*vl)+smE*vl*.5;A=mix(A,1.,smA*vl);
 col=mix(col,(GM*float3(.006,.01,.008)),engA)+engE;A=mix(A,1.,engA);
 col+=(h21(px+fract(tm*7.))-.5)/180.*min(1.,A+dot(col,float3(1.)));
 col=clamp(col,0.,1.);
 /* the drawn layer (sparks, chains, lightning, glyphs) lies over it */
 col=col*(1.-fr.a)+fr.rgb;A=A*(1.-fr.a)+fr.a;
 return float4(clamp(col,0.,1.),clamp(A,0.,1.));
}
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
"""#

  static let iron = #"""
#include <metal_stdlib>
using namespace metal;
constant float PI=3.14159265;constant float TAU=6.2831853;
constant float2x2 RT=float2x2(float2(.8,.6),float2(-.6,.8));
static inline float glmod(float a,float b){return a-b*floor(a/b);}
static inline float2 glmod(float2 a,float2 b){return a-b*floor(a/b);}
static inline float glatan(float y,float x){return atan2(y,x);}
static inline float glpow(float a,float b){return powr(abs(a),b);}
static inline float3 glpow(float3 a,float3 b){return powr(abs(a),b);}
static inline float glstep(float a,float b,float x){float t=clamp((x-a)/(b-a),0.,1.);return t*t*(3.-2.*t);}
constant float3 IML=float3(-.39,-.78,.49);constant float3 IMA=float3(-.2,-.6,.775);
struct ThemeU{
 float4 bR[16]; float4 bA[16]; float4 bB[16]; float4 bC[16]; float4 bD[16]; float4 bE[16]; float4 bF[16]; float4 bG[16]; float4 bH[16]; float4 bI[16];
 float4 cR[4];float4 cP[4];
 float4 sk;float4 kn;float4 tr;float4 ptr;float4 o1;float4 o2;float4 o3;float4 o4;float4 o5;float4 o6;float4 pe;float4 pw;float4 LC;float4 sq;float4 sq2;
 float3x3 GM;float2 res;float k;float tm;float gm;float rm;
};
struct ThemeFX{
 constant float4* bR;constant float4* bA;constant float4* bB;constant float4* bC;constant float4* bD;constant float4* bE;constant float4* bF;constant float4* bG;constant float4* bH;constant float4* bI;constant float4* cR;constant float4* cP;
 float4 sk;float4 kn;float4 tr;float4 ptr;float4 o1;float4 o2;float4 o3;float4 o4;float4 o5;float4 o6;float4 pe;float4 pw;float4 LC;float4 sq;float4 sq2;
 float3x3 GM;float2 res;float tm,gm,rm;float ka;
 ThemeFX(constant ThemeU& u):bR(u.bR),bA(u.bA),bB(u.bB),bC(u.bC),bD(u.bD),bE(u.bE),bF(u.bF),bG(u.bG),bH(u.bH),bI(u.bI),cR(u.cR),cP(u.cP),sk(u.sk),kn(u.kn),tr(u.tr),ptr(u.ptr),o1(u.o1),o2(u.o2),o3(u.o3),o4(u.o4),o5(u.o5),o6(u.o6),pe(u.pe),pw(u.pw),LC(u.LC),sq(u.sq),sq2(u.sq2),GM(u.GM),res(u.res),tm(u.tm),gm(u.gm),rm(u.rm),ka(max(1.,u.k*.5)){}
float grain(float2 p){float r=length(fract(p)-.5);return mix(1.,(1.-glstep(.18,.5,r))*1.7,clamp(ka*1.4-1.4,0.,1.));}
float h21(float2 p){float3 p3=fract(float3(p.xyx)*.1031);p3+=dot(p3,p3.yzx+33.33);return fract((p3.x+p3.y)*p3.z);}
float2 h22(float2 p){float3 p3=fract(float3(p.xyx)*float3(.1031,.1030,.0973));p3+=dot(p3,p3.yzx+33.33);return fract((p3.xx+p3.yz)*p3.zy);}
float n2(float2 p){float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h21(i),h21(i+float2(1,0)),f.x),mix(h21(i+float2(0,1)),h21(i+float2(1,1)),f.x),f.y);}
float fbm3(float2 p){float v=0.,a=.5;for(int i=0;i<3;i++){v+=a*n2(p);p=RT*p*2.03+float2(3.1,1.7);a*=.5;}return v/.875;}
float sdRR(float2 p,float2 c,float2 hs,float r){float2 q=abs(p-c)-hs+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
float3 bbP(float T,float3 e,float3 w,float s){T=max(T,0.);return 1.-exp(-s*w*glpow(float3(T)+1e-6,e));}
float3 bbF(float T){return bbP(T,pe.xyz,pw.xyz,pe.w);}
float3 fxCol(float3 de,float4 I){if(I.w<.5)return de;float L=max(max(de.r,de.g),de.b);if(L<=1e-4)return de;float T=sqrt(-log(1.-min(L,.985))/7.);return bbP(T,I.xyz,float3(1.),7.)*max(1.,L/.985);}
float trHeat(float x){if(tr.w<.5)return 0.;float L=tr.y-tr.x;if(abs(L)<1.)return 0.;float u=(x-tr.x)/L;if(u<-.01||u>1.01)return 0.;u=clamp(u,0.,1.);
 float tp=.5*(1.-glpow(1.-u,1./3.));float since=tr.z-tp;if(since<0.)return 0.;float tau=.42+.3*h21(float2(floor(x/12.),5.));return glstep(0.,.04,since)*exp(-since/tau)*(.38+.62*glpow(u,.8))*glstep(0.,.12,u);}
float3 imE(float T){return bbF(T);}
float imBr(float ph){return .5+.5*sin(tm*1.571*o3.z+ph);}
float2 imGr(float2 p,float2 c,float2 hs,float r){float2 e=float2(.6,0.);return float2(sdRR(p+e.xy,c,hs,r)-sdRR(p-e.xy,c,hs,r),sdRR(p+e.yx,c,hs,r)-sdRR(p-e.yx,c,hs,r))/1.2;}
float3 imFE=float3(0.);float imLC=0.;float imLS=0.,imCi=0.;float3 imLH=float3(0.);float imSK=1.,imSfl=0.,imShell=0.,imSpin=0.,imLb=0.,imLbR=0.,imFlk=0.,imLat=1.,imRim=9.;
float imLum(float3 c){return dot(c,float3(.3,.55,.15));}
float3 imRef(float3 N){return float3(2.*N.z*N.xy,2.*N.z*N.z-1.);}
float imLabW(float2 p,float4 L){if(L.z<=L.x+1.)return 0.;float2 c=(L.xy+L.zw)*.5,h=(L.zw-L.xy)*.5+float2(1.,0.);float2 d=abs(p-c)-h;return 1.-glstep(0.,9.,length(max(d,0.))+min(max(d.x,d.y),0.));}
float imLab(float2 p,float4 L){if(L.z<=L.x+1.)return 0.;float2 c=(L.xy+L.zw)*.5,h=(L.zw-L.xy)*.5+float2(1.,0.);float2 d=abs(p-c)-h;return 1.-glstep(-2.,4.,length(max(d,0.))+min(max(d.x,d.y),0.));}
float3 imChrome(float3 R,float3 N,float2 px){float lq=1.-.8*imLbR;float hz=exp(-glpow((R.y+.12)*16.,2.))*1.15+exp(-glpow((R.y+.12)*4.,2.))*.18;float3 sky=float3(.16,.18,.22)*glstep(-.1,-.9,R.y);
 float3 film=float3(.085,.09,.1);float ra=max(dot(R,IMA),0.);
 return float3(.012,.014,.018)+(sky+float3(.85,.9,.95)*hz*.9+film*.3+float3(1.)*glpow(ra,60.)*.5*o1.w)*lq+imE(.4)*glpow(1.-clamp(N.z,0.,1.),2.)*.18;}
float3 imLacq(float2 p,float2 px,float3 N,float id,float gb,float tint,float liq){
 float3 base=o1.rgb;float lum=max(imLum(base),.02);float3 sat=clamp(base+(base-float3(lum))*.45,0.,1.);float3 deep=sat*sat;
 float dif=clamp(dot(N,IML),0.,1.);
 float3 col=deep*(.08+.8*dif*dif)+sat*.035;
 float3 R=imRef(N);float ra=max(dot(R,IMA),0.);float s1=glpow(ra,38.),s2=glpow(ra,12.);float gl=o1.w;float lm=1.-.75*imLb;
 col+=mix(sat,float3(1.),.55)*s1*.62*gl+mix(sat,float3(1.),.25)*s2*.09*gl;
 float2 fh=h22(floor(p*1.6)+id*7.);float gr=grain(p*1.6);float fl=gr*step(.986,fh.x)*glstep(.25,.8,s1)*(.55+.45*sin(tm*.7+fh.y*6.283));
 col+=mix(sat,float3(1.),.6)*fl*.9*o4.z;col+=float3(1.)*gr*step(.955,fh.x)*gb*imFlk*.7*(.6+.4*sin(tm*9.+fh.y*30.))*lm;
 col+=mix(float3(1.),sat,.15)*gb*(.3+.7*s2)*.5*gl*lm;
 float fr=glpow(1.-clamp(N.z,0.,1.),3.);col+=float3(.085,.09,.1)*fr*.22*gl;
 if(tint>0.){float tq=min(tint,1.4);float tc2=tq*min(tq,1.);float tk=min(tc2,1.);float lu=dot(col,float3(.3,.55,.15));col=mix(col,float3(.08,.42,1.)*(lu*1.6+.018),.9*tk)*(1.-.35*tk);col+=imE(.4)*tc2*(.13+1.1*s2+.7*fr)*(1.-.5*imLb)+imE(.5)*tc2*s1*.6*(1.-.8*imLb);}
 if(lum>.6)col=mix(col,max(col,sat*(.8+.15*dif)),imLbR*glstep(.68,.76,lum)*.8);
 if(liq>0.)col=mix(col,imChrome(R,N,px),liq);
 return col;}
float3 imGold(float3 N,float al,float ac,float gb){float3 t=o2.rgb;
 float st=n2(float2(al*.7,ac*3.))*.5+n2(float2(al*2.3,ac*8.))*.5;float dif=clamp(dot(N,IML),0.,1.);float ra=max(dot(imRef(N),IMA),0.);
 return t*t*(.2+.75*dif)*(.85+.3*st)+mix(t,float3(1.),.35)*(glpow(ra,14.)*.95+glpow(ra,3.)*.13)*(.8+.4*st)+mix(t,float3(1.),.5)*gb*.5;}
float3 imMetal(float3 N,float gb){float dif=clamp(dot(N,IML),0.,1.);float ra=max(dot(imRef(N),IMA),0.);
 return float3(.045,.05,.058)*(.55+.8*dif)+float3(.55,.58,.62)*(glpow(ra,40.)*.26+glpow(ra,6.)*.04)*o1.w+float3(.6,.63,.67)*gb*.25*o1.w;}
float3 imGap(float I){return imE(.3+.32*min(I,1.8))*(I/(1.+.3*I))*1.25;}
float3 imGun(float s){return float3(.03,.034,.04)*(.7+.6*s);}
float imWear(float2 p,float e){float n=fbm3(p*.45)*.65+n2(p*2.1)*.35;return glstep(-.015,.015,n-(.97-.5*o2.w-.2*glstep(.45,1.,e)))*step(.05,e)*step(.005,o2.w);}
float3 imPart(float at,float hold){float to=.12,th=.2*hold,tc=.08;float lockT=to+th+tc;
 float o=at<to?1.-glpow(1.-at/to,2.):at<to+th?1.:at<lockT?1.-glpow((at-to-th)/tc,2.):0.;
 float t2=at-lockT;float fl=t2>0.?exp(-t2/.035)*step(t2,.08)+exp(-t2/.08)*.3:0.;return float3(o,fl,t2);}
struct IMF{float g;float gB;float sp;float2 cd;float ch;float I;float2 lp;float lk;float fl;float gb;float liq;float tint;float rk;float run;float vent;float asmT;float heat;float rr;float ra;float hl;float gl2;float sh;float jet;};
IMF imNone(){IMF f;f.g=0.;f.gB=0.;f.sp=0.;f.cd=float2(0.);f.ch=0.;f.I=0.;f.lp=float2(-999.);f.lk=0.;f.fl=0.;f.gb=0.;f.liq=0.;f.tint=0.;f.rk=-9.;f.run=-1.;f.vent=0.;f.asmT=-1.;f.heat=0.;f.gl2=0.;f.rr=-1.;f.ra=0.;f.hl=0.;f.sh=0.;f.jet=0.;return f;}
IMF imFx(float2 PX,float2 c,float2 hs,float2 ip,float4 E,float4 G4,float4 H4,float hov,float lev,float seed,float gsc){imFlk=0.;imLat=1.;
 IMF f=imNone();float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;float St=min(G4.x,1.6),Rc=G4.y,Gl=G4.z;bool on=at>=0.;
 float br=imBr(seed*2.1);f.I=(.05+.09*br)*imSK*lev;
 if(rm<.5){float gp=fract(tm*(.45+.35*o4.w)/(6.+2.*h21(float2(seed,4.)))+h21(float2(seed,1.)));float gx=(PX.x-c.x)/(hs.x+18.)+(PX.y-c.y)/(hs.x+18.)*.7;float gpos=-1.5+3.*glstep(0.,.3,gp);
  f.gb=exp(-glpow((gx-gpos)/.2,2.))*step(gp,.31)*.45*o4.w*min(lev*1.4,1.);
  float mp=fract(tm/(11.+5.*h21(float2(seed,9.)))+h21(float2(seed,3.)));float mv=glstep(0.,.03,mp)*(1.-glstep(.05,.12,mp));f.g+=o3.w*.8*mv*min(lev*1.5,1.)*gsc;f.I+=o3.w*mv*.25*min(lev,1.)*imSK;}
 f.g+=hov*1.2*o3.w*gsc;f.lp=ptr.xy;f.lk=hov*ptr.w*3.;f.I+=hov*.18*imSK;
 if(!on)return f;
 float I0=f.I,gb0=f.gb;
 if(abs(act-50.)<.5){float3 pt=imPart(at,H4.y);f.g=max(f.g,pt.x*7.*H4.x*St*(.55+.45*Rc)*gsc);f.sp=f.g*.35;f.I+=pt.x*1.5*St+pt.y*1.6*St;f.fl=pt.y*St;f.ch=-pt.x*.6;
  f.cd.y=pt.z>0.?-sin(pt.z*55.)*exp(-pt.z/.05)*1.*St:0.;f.lp=ip;f.lk=max(f.lk,1.2);}
 else if(abs(act-51.)<.5){f.asmT=at;f.I+=glstep(.05,.2,at)*exp(-max(at-.9,0.)/.4)*.22*St;}
 else if(abs(act-52.)<.5){float tc=.28*H4.x;float t2=at-tc;f.lp=c;
  if(t2<0.){float u=at/tc;f.I+=(u*1.4+u*u*1.8)*St;f.lk=3.*u;f.g=max(f.g,u*1.8*gsc);f.rr=(1.-u)*max(hs.x,hs.y)*1.05;f.ra=-u*St;}
  else{f.fl=exp(-t2/.06)*1.3*St;f.g=max(f.g,(2.6*exp(-t2/.12)+.6*exp(-t2/.5))*St*gsc);f.I+=(exp(-t2/.1)*2.+exp(-t2/.6)*.5)*St;f.rr=t2*(hs.x+hs.y)*2.8*(.4+.6*Rc);f.ra=1.6*St*exp(-t2/.35)*H4.y;f.I+=exp(-t2/.25)*.6*St*(H4.y-1.);}}
 else if(abs(act-53.)<.5){float env=glstep(0.,.05,at)*exp(-max(at-.3,0.)/.22);f.tint=env*St*1.1*(.15+.85*H4.x*H4.x*.6);f.I+=env*.7*St*H4.y;f.lp=float2(c.x,c.y-hs.y);f.lk=2.;}
 else if(abs(act-54.)<.5){float env=glstep(0.,.06,at)*(1.-glstep(.72,.98,at));f.gB=env*4.4*min(St,1.2)*gsc*(.35+.2*H4.x)*(.75+.25*H4.y);f.jet=env*St*(.5+.15*H4.x);f.heat=glstep(0.,.45,at)*(1.-glstep(.85,1.5,at))*St;f.I+=env*.5*St;}
 else if(abs(act-55.)<.5){float lk=at-.36;float npl=floor(H4.y+.5);f.I+=lk>0.?(exp(-lk/.06)+.9*exp(-glpow((lk-.22)/.06,2.))*step(1.5,npl)+.9*exp(-glpow((lk-.44)/.06,2.))*step(2.5,npl))*1.4*St:at/.36*.3*St;f.g=max(f.g,lk>.15?(exp(-glpow((lk-.22)/.08,2.))*step(1.5,npl)+exp(-glpow((lk-.44)/.08,2.))*step(2.5,npl))*2.4*gsc*St:0.);f.fl=lk>0.?exp(-lk/.08)*St:0.;f.g=max(f.g,lk>0.?(exp(-lk/.1)*3.2+exp(-lk/.4)*.8)*gsc*St:0.);f.I+=lk>0.?exp(-lk/.35)*.8*St:0.;}
 else if(abs(act-56.)<.5){f.run=at/(.35*H4.x);f.I+=.3*St*(1.-glstep(.7,1.,at));}
 else if(abs(act-57.)<.5){f.I+=glstep(0.,.05,at)*exp(-at/.4)*.8*St;f.g=max(f.g,glstep(0.,.05,at)*exp(-at/.3)*1.2*gsc);}
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;f.run=at<tb?at/tb:-1.;f.I+=at<tb?glpow(at/tb,2.)*.9*St:(exp(-t2/.07)*3.*St+exp(-t2/.6)*.6*St);f.fl=t2>0.?exp(-t2/.06)*1.5*St:0.;
  f.g=max(f.g,t2>0.?exp(-t2/.1)*.8*H4.y*St*gsc:0.);f.cd.y=t2>0.?-exp(-t2/.06)*H4.y*St:0.;}
 else if(abs(act-60.)<.5){f.vent=glstep(0.,.2,at)*(1.-glstep(1.,1.35,at));f.I+=f.vent*.9*St;f.heat=f.vent*.35*H4.y*St;}
 else if(abs(act-61.)<.5){f.sh=glstep(0.,.08,at)*(1.-glstep(.9,1.3,at))*St;f.rr=at*120.*(.4+.6*Rc)*(.45+.55*gsc);f.ra=floor(H4.x+.5);f.lp=ip;f.I+=f.sh*.6*H4.y;imLat=H4.y;}
 else if(abs(act-62.)<.5){float bw=.3*H4.x;float gx=((PX.x-c.x)*sd/(hs.x+14.)+(PX.y-c.y)/(hs.x+14.)*.45);float gpos=-1.4+2.8*glstep(0.,.55,at);
  if(imCi>.5){float2 dq=PX-c;float ga=-PI*.85+sd*TAU*.95*glstep(0.,.6,at);float dA=abs(glmod(glatan(dq.y,dq.x)-ga+PI,TAU)-PI);gx=dA*max(length(dq),3.)/(hs.x+14.);gpos=0.;}
  float gk2=1.+1.1*(1.-gsc);f.gb+=(exp(-glpow((gx-gpos)/bw,2.))*.8*St+exp(-glpow((gx-gpos)/(bw*.18),2.))*.9*St*(1.-glstep(.75,.92,at)))*gk2;f.gl2=(exp(-glpow((gx-gpos)/(bw*.8),2.))*.55+exp(-glpow((gx-gpos)/(bw*.15),2.))*.6)*St*(1.-glstep(.75,.92,at))*(.8+.4*(1.-gsc));f.tint=0.;f.liq=0.;f.ra=H4.y;imFlk=H4.y;}
 else if(abs(act-63.)<.5){float up=glstep(0.,.22,at),dn=glstep(.95,1.25,at);f.hl=(1.-glpow(1.-up,3.))*(1.-dn*dn)*St*min(H4.x,1.6);f.ch=f.hl*2.;f.cd.y=-f.hl*1.6*gsc;f.g=max(f.g,f.hl*2.6*gsc);f.I+=f.hl*1.8;f.run=at;}
 float gk=.2+.8*Gl;f.I=I0+(f.I-I0)*gk;f.gb=gb0+(f.gb-gb0)*gk;f.gl2*=gk;f.fl*=gk;
 return f;}
float imSegD(float2 q,float2 c,float2 hi,float ri,float yb,float gw,float sl,float row,float l0,float l1,thread float2& n){
 float dr=sdRR(q,c,hi,ri)+gw*1.4;float y=q.y-c.y;float dy;float2 ny;
 if(row<.5){dy=abs(y)-(yb-gw);ny=float2(0.,y<0.?-1.:1.);}else if(row<1.5){dy=y+yb+gw;ny=float2(0.,1.);}else{dy=yb+gw-y;ny=float2(0.,-1.);}
 float u=q.x-y*sl;float kn=rsqrt(1.+sl*sl);float d0=(l0+gw-u)*kn,d1=(u-l1+gw)*kn;
 float d=dr;n=float2(0.);float sel=0.;if(dy>d){d=dy;sel=1.;}if(d0>d){d=d0;sel=2.;}if(d1>d){d=d1;sel=3.;}
 if(sel<.5){float2 g=imGr(q,c,hi,ri);n=g/max(length(g),.001);}else if(sel<1.5)n=ny;else if(sel<2.5)n=float2(-1.,sl)*kn;else n=float2(1.,-sl)*kn;
 return d;}
float imCut(float k,float n,float x0,float W,float id){return x0+W*k/(n+1.)+(h21(float2(k,id))-.5)*W/(n+1.)*.3;}
void imSeg(float2 q,float2 px,float3 Nf,float2 bn,float e,float BW,float id,IMF f,float Il,float open,float lift,bool metal,thread float3& col,thread float3& em){
 float b=clamp(1.-e/BW,0.,1.);b*=b;float3 N=normalize(float3(Nf.xy+bn*b*1.7,Nf.z));
 col=metal?imMetal(N,f.gb):imLacq(q,px,N,id,f.gb,f.tint,f.liq);
 col=mix(col,float3(.6,.58,.54)*(.55+.55*clamp(-N.y,0.,1.)),imWear(q*1.2+id*3.,b*.9)*.8*(metal?0.:1.));
 col+=float3(1.,.98,.95)*.16*exp(-e/.28)*max(dot(bn,normalize(IML.xy)),0.)*o1.w*(1.-f.liq);
 float It=Il/(1.+.35*Il);em=imE(.3+.08*min(Il,1.5))*It*b*(.2+1.1*open)*(1.-f.liq)+(imE(.42)*exp(-e/1.2)*.55+imE(.3)*.22*(1.-.85*imLb))*f.fl;
 col*=1.+.12*lift;
 if(f.sh>0.){
  float dI=length(px-f.lp);float rip=0.;for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float tj=f.rr-float(j)*14.;rip+=exp(-glpow((dI-tj)/2.2,2.))*exp(-max(tj,0.)/90.);}rip*=1.4;
  float fres=exp(-max(imRim,0.)/(1.3*imLat))*1.3+exp(-max(imRim,0.)/(5.*imLat))*.22;
  em+=(imE(.33+.12*fres)*fres+imE(.4)*rip*.55+imE(.28)*.05)*f.sh*(1.-.85*imLb);}}
void imCav(float2 p,float d1,float d2,float Il,IMF f,float id,thread float3& col,thread float3& em){
 float w=d1+d2;float m=min(d1,d2);float open=glstep(.3,3.,w);
 float2 g=glmod(p+float2(id*5.,0.),float2(15.,5.));float hc=h21(floor((p.x+id*5.)/15.)+float2(id,3.));float rw=.4+.9*hc;float rib=(1.-glstep(rw,rw+.45,min(g.x,15.-g.x)))*step(.35,hc)*.6+(1.-glstep(.25,.55,abs(g.x-4.-6.*hc)))*.25;float bolt=1.-glstep(.5,.9,length(g-float2(4.,2.5)));
 float ao=glstep(0.,1.6,m);col=imGun(.3+.3*bolt)*(.3+.7*ao)*(1.-.4*rib);
 float x=(d1-d2)/max(w,.6);float body=exp(-x*x*1.1);float core=exp(-x*x*7.);
 float pool=.6+.4*n2(float2(p.x*.09+id,id*.3));float Ig=Il*(.04+.96*open*open)*pool;float t=Ig/(1.+.35*Ig);
 float3 eb=imE(.27+.03*min(t,2.))*t*body*(.3+.7*ao)*1.45;
 float3 ec=imE(.45+.4*min(t*core*pool,1.))*t*core*core*.8*open*glstep(1.5,4.,w)*pool;
 em=(eb+ec)*(1.-.8*rib*glstep(1.5,3.,w))+imE(.45)*f.fl*(.4+.6*body)*1.;if(f.asmT>=0.)em*=.15+.85*glstep(.0,3.,4.-w);}
float imArc(float2 p,float t,float id,float sc){float a=1.-abs(2.*n2(p*sc+float2(t*7.,id*3.1+t*2.))-1.);float b=1.-abs(2.*n2(p*sc*2.1+float2(id*1.7-t*9.,t*5.))-1.);
 return glpow(a,14.)+glpow(b,18.)*.6*glstep(.45,.75,n2(p*.25+float2(t*3.,id)));}
float2 imBolt(float2 p,float2 A,float2 B,float sd2){float2 ab=B-A;float L=max(length(ab),1.);float2 t=ab/L,nn=float2(-t.y,t.x);float u=dot(p-A,t);float v=dot(p-A,nn);float uc=clamp(u,0.,L);
 float env=sin(PI*uc/L);float off=(n2(float2(uc*.11,sd2))-.5)*L*.28*env+(n2(float2(uc*.45,sd2*3.1))-.5)*3.2*env;
 float d=length(float2(u-uc,v-off));
 float bu=L*(.35+.3*h21(float2(sd2,2.)));float bl=L*.35;float2 bd=normalize(t+nn*(h21(float2(sd2,5.))>.5?1.:-1.)*.9);float2 P0=A+t*bu+nn*((n2(float2(bu*.11,sd2))-.5)*L*.28*sin(PI*bu/L)+(n2(float2(bu*.45,sd2*3.1))-.5)*3.2*sin(PI*bu/L));
 float bu2=clamp(dot(p-P0,bd),0.,bl);float bo=(n2(float2(bu2*.4,sd2*7.))-.5)*2.5*(bu2/bl);float d2=length(p-P0-bd*bu2-float2(-bd.y,bd.x)*bo)+bu2/bl*1.2;
 d=min(d,d2);return float2(exp(-d/.6),exp(-d/3.));}
void imHolo(float2 q,float hl,float e,float at,float H,thread float3& col,thread float3& em){
 float2 g=abs(glmod(q+float2(5.,3.),float2(10.,6.))-float2(5.,3.));float fr=1.-glstep(.12,.55,min(g.x,g.y));float dg=1.-glstep(.1,.45,abs(glmod(q.x-q.y*1.6,14.)-7.));
 float sl=glpow(.5+.5*sin(q.y*1.4-at*14.),6.);float edge=exp(-e/.9);
 col=mix(col,float3(.008,.025,.05)+col*.15,hl*.8);
 em+=imE(.3)*hl*(.14+.6*fr+.25*dg+.9*edge)*(1.-.85*imLb)+imE(.55)*hl*sl*.3*H*(1.-.9*imLb);}
float3 imMis(float2 P,float2 c,float2 hs,float yb,float bH,float at,float sd,float4 H4,float4 G4){float3 e=float3(0.);float n=floor(H4.x+.5);float v=(hs.x*2.-10.)/.336*(.6+.4*G4.y);
 float xs=sd>0.?c.x-hs.x+5.:c.x+hs.x-5.;
 for(int k=0;k<6;k++){float fk=float(k);if(fk>=n)break;float t=at-fk*.055-.01;if(t<0.||t>.4)continue;float up=glmod(fk,2.)>.5?-1.:1.;float yc=c.y+up*(yb+bH*.5);
  float hx=xs+sd*v*min(t,.336);float al=(hx-P.x)*sd;float fade=t<.336?1.:1.-(t-.336)/.064;float tr=glstep(-1.,1.,al)*exp(-max(al,0.)/14.)*step(al,v*min(t,.336)+1.);
  float dy=P.y-yc;e+=imE(.35)*(tr*exp(-dy*dy/5.)*.55+exp(-length(float2(al,dy))/3.5)*.8)*fade*min(G4.x,1.6);}
 return e;}
void imFace(float2 p,float2 c,float2 hi,float inner,float bz,float best,float2 ip,float id,IMF f,float4 E,float4 G4,float4 H4,bool plate,thread float3& col,thread float3& em){
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;if(at<0.)return;float St=min(G4.x,1.6),Rc=G4.y;
 float2 u=(p-c)/hi;float seamL=exp(-abs(best)/.55);float bev=best<0.?clamp(1.+best/1.6,0.,1.):0.;
 if(abs(act-56.)<.5){float tS=.35*H4.x;float ph=at/tS;float dim=glstep(0.,.06,at)*(1.-glstep(2.,2.6,ph));col*=1.-.45*dim;em*=1.-.5*dim;
  for(int j=0;j<2;j++){float fj=float(j);float dir=j==0?sd:-sd;float fr=ph-fj;if(fr<0.)continue;float xs=c.x+dir*(-1.1+2.2*min(fr,1.))*(hi.x+1.5);float d=(p.x-xs)*dir;
   float spd=2.2*(hi.x+1.5)/tS;float live=step(fr,1.);float core=exp(-glpow(d/.7,2.))*live;float trail=step(d,0.)*exp(d/7.)*live;
   float fp=((p.x-c.x)*dir/(hi.x+1.5)+1.1)/2.2;float age=(fr-fp)*tS;float fade=step(0.,age)*exp(-age/.16);float cont=clamp(seamL*1.2+bev*.35+glstep(.3,.5,imLum(col))*1.2,0.,1.);
   imFE+=(imE(.66)*core*2.6*(1.-.75*imLb)+imE(.45)*trail*.5*(1.-.4*imLb)+imE(.48)*cont*fade*1.1*(.3+.7*H4.y))*St;}}
 else if(abs(act-60.)<.5&&f.vent>0.){float ns=H4.x>=4.?5.:3.;float o=f.vent;o=o*o*(3.-2.*o);float sh=2.*hi.y/ns;float yy=p.y-(c.y-hi.y);float i=clamp(floor(yy/sh),0.,ns-1.);
  float v=yy/sh-i-.5;v+=.008*sin(p.x*.3+tm*9.+i*2.)*o*H4.y;float th=o*.8;float hv=.5*cos(th)-.035;float m=glstep(0.,.06,o);
  float onS=glstep(.04,-.04,abs(v)-hv);float vs=clamp((v+hv)/(2.*hv),0.,1.);
  float3 sl=mix(col*.55,imGun(.6),.55)*(1.25-.9*vs)+float3(.85,.87,.9)*exp(-vs*2.*hv*sh/.7)*(.35+.65*sin(th))*.9*o1.w;sl*=1.-.6*glstep(.7,1.,vs)*sin(th);
  float gp=clamp((abs(v)-hv)/max(.5-hv,.02),0.,1.);float dep=sin(gp*PI*.5+PI*.5*step(0.,v));float flick=.85+.15*sin(tm*7.+i*2.3+p.x*.08);
  float3 gc=imGun(.05);float3 ge=imE(.29+.08*H4.y)*(.35+.9*(1.-gp))*(.8+.6*H4.y)*flick*o*St;
  col=mix(col,mix(gc,sl,onS),m);em=mix(em,float3(0.),m);imFE+=ge*(1.-onS)*m*(1.-.3*imLb)+imE(.3)*onS*exp(-vs*2.*hv*sh/1.2)*o*.35*St;}
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;
  if(t2<0.){float q=at/tb;float fl=.7+.3*sin(at*83.+id)*sin(at*41.);imFE+=imE(.36+.3*q)*seamL*q*q*1.9*fl*St+imE(.3)*bev*q*q*.25*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-glpow((t2-.1)/.03,2.))*.8;float2 A=float2(c.x-sd*(hi.x+1.),c.y+hi.y*.25),B=float2(c.x+sd*(hi.x+1.),c.y-hi.y*.2);
   float2 bo=imBolt(p,A,B,id+floor(t2*12.)*0.);float2 Bm=mix(A,B,.45);float2 b2=imBolt(p,Bm,float2(Bm.x+sd*hi.x*.4,c.y+hi.y*.95),id+17.);float2 b3=imBolt(p,mix(A,B,.7),float2(c.x+sd*hi.x*.6,c.y-hi.y*.95),id+29.);
   bo=max(bo,max(b2*.8,b3*.7));float3 hot=mix(imE(.95),imE(.5),imLb);
   imFE+=(hot*bo.x*2.4+imE(.45)*bo.y*.9)*dk*St+imE(.38)*seamL*(exp(-t2/.45)*1.3+dk*.6)*St+imE(.3)*bev*exp(-t2/.3)*.3*St;col*=1.+.25*exp(-t2/.1);}}
 else if(abs(act-62.)<.5){float bw=.3*H4.x;float gx=(u.x*sd*hi.x/(hi.x+14.)+u.y*hi.y/(hi.x+14.)*.45);float gpos=-1.4+2.8*glstep(0.,.55,at);
  float band=exp(-glpow((gx-gpos)/bw,2.))*(1.-glstep(.75,.92,at))*St;float sharp=exp(-glpow((gx-gpos)/(bw*.16),2.))*(1.-glstep(.75,.92,at))*St;
  float2 fh=h22(floor(p*1.4)+id*5.);float fk=grain(p*1.4)*step(.9,fh.x)*(.6+.4*sin(tm*12.+fh.y*30.));
  imFE+=col*band*2.6+mix(float3(.95),imE(.5),imLb)*sharp*.9+float3(1.,.97,.92)*fk*band*1.6*H4.y*(1.-.6*imLb);}
 else if(abs(act-54.)<.5&&f.heat>0.){imFE+=float3(1.,.42,.12)*f.heat*.55*exp(-max(c.y+hi.y-p.y,0.)/(hi.y*.45))*(1.-.6*imLb);}
}
void imPlate(float2 P0,float2 c,float2 hs,float rad,float bz,float bH,float nT,float nC,float id,float hov,IMF f,float4 E,float4 G4,float4 H4,float2 ip,bool plate,bool metal,
  thread float3& col,thread float3& em,thread float& cov,thread float& inner){
 col=float3(0.);em=float3(0.);float2 p=P0;
 float d=sdRR(p,c,hs,rad);cov=clamp(.5-d*ka,0.,1.);inner=-d;if(d>1.)return;
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;float St=min(G4.x,1.6);
 float2 hi=hs-float2(bz);float ri=max(rad-bz,1.);float yb=hi.y-bH;float gw=.32;float sl=.32;float W=hi.x*2.;float x0=c.x-hi.x;
 float Il=f.I*(1.+f.lk*exp(-dot(p-f.lp,p-f.lp)/(22.*22.)));float open=glstep(0.,3.,max(f.g,f.gB));
 if(inner<bz){
  float tb=clamp(1.-inner/max(bz,.1),0.,1.);float2 gr=imGr(p,c,hs,rad);float3 N=normalize(float3(gr*(.3+1.4*tb*tb),1.));
  float al=abs(gr.y)>abs(gr.x)?p.x:p.y;col=metal?imMetal(N,f.gb*.5):imGold(N,al,inner,f.gb*.6);
  col=mix(col,float3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(p*1.3+id,tb)*.85*(metal?0.:1.));
  float lip=glstep(bz-.8,bz,inner);col*=1.-.55*lip;float It=Il/(1.+.35*Il);if(f.sh>0.)em+=imE(.36)*f.sh*glstep(.2,bz,inner)*.9*imLat;float gy=yb+min(f.g,bH*.55)*.5;
  float near=exp(-abs(abs(p.y-c.y)-gy)/4.)*step(.5,bH)*open;em=imE(.3)*It*(lip*.6+.35*(.3+.7*N.z))*near*(.4+.6*imLum(col)*3.)+imE(.3)*It*lip*.05;
  if(f.heat>0.){float hy=c.y+yb+f.gB*.5;em+=float3(1.,.42,.12)*f.heat*.55*exp(-abs(p.y-hy)/5.)*exp(-abs(p.x-(sd>0.?c.x-hs.x:c.x+hs.x))/(hs.x*.9));}
  return;}
 float best=1e4,second=1e4,bseg=0.,brow=0.,blift=0.,bfl=0.;float2 bn=float2(0.),bq=p;
 float asT=abs(act-51.)<.5?-1.:f.asmT;
 for(int rr=0;rr<3;rr++){float row=float(rr);if(row>.5&&bH<.5)break;float n=row<.5?nC:nT;
  for(int k=0;k<6;k++){float fk=float(k);if(fk>n)break;
   float l0=k==0?-1e4:imCut(fk,n,x0,W,id+row*7.);float l1=fk+1.>n?1e4:imCut(fk+1.,n,x0,W,id+row*7.);
   float xm=clamp((max(l0,x0)+min(l1,x0+W))*.5,x0,x0+W);float2 sh=float2(0.);float lf=0.;
   if(row<.5)sh=f.cd;else{float gg=min(f.g,bH*.55);sh.y=row<1.5?-gg:gg+min(f.gB,bH*.75);sh.x=sign(xm-ip.x)*f.sp*(.4+.6*abs(xm-ip.x)/max(W*.5,1.));}
   float sfl=0.;if(asT>=0.){float un=(xm-x0)/W;un=sd>0.?un:1.-un;float tl=.12+(row<.5?.62*(.5+H4.x*.1):un*.45*H4.x*.2)/H4.y;float a=clamp((asT-tl+.18)/.18,0.,1.);float ar=1.-a;
    if(row<.5){sh+=float2(0.,-ar*(plate?1.2:2.6)*glstep(0.,.06,asT));lf=ar*.6;}else{sh+=float2(-sd*ar*ar*W*(plate?.35:.7),(row<1.5?-1.:1.)*ar*2.);lf=ar*step(.001,a)+step(a,.001)*2.;}sfl=asT>tl?exp(-(asT-tl)/.07):0.;}
   if(lf>1.5)continue;
   float2 n2v;float s=imSegD(p-sh,c,hi,ri,yb,gw,sl,row,l0,l1,n2v);
   if(s<best){second=best;best=s;bn=n2v;bq=p-sh;bseg=fk;brow=row;blift=lf;bfl=sfl;}else second=min(second,s);}}
 second=min(second,max(inner-bz,0.));
 float aw=.55;float3 cC=float3(0.),eC=float3(0.);
 if(best>-aw){imCav(p,max(best,0.),max(second,0.),Il,f,id,cC,eC);
  if(brow>.5){float swd=min(min(f.g,bH*.55)*.5,2.4);float face=bn.y*(brow<1.5?1.:-1.);if(face>.6&&swd>.2&&best<swd){float u=max(best,0.)/swd;
   cC=mix(cC,o1.rgb*o1.rgb*(.12+.25*(1.-u))+float3(.04),1.-glstep(swd-.4,swd+.1,best));eC=mix(eC,imE(.29)*(Il/(1.+.35*Il))*(.15+.6*u),1.-glstep(swd-.4,swd+.1,best));}}}
 if(best<aw){
  float2 q=bq;float ux=clamp((q.x-c.x)/hi.x,-1.,1.),vy=clamp((q.y-c.y)/hi.y,-1.,1.);
  float3 em2=float3(0.);float3 Nf=float3(.2*ux*abs(ux),.46*vy,1.);if(brow>.5)Nf.y+=(brow<1.5?-.55:.55)*glstep(0.,4.,f.g);
  if(f.liq>0.){float2 u0=clamp((P0-c)/hi,-1.,1.);Nf=mix(Nf,float3(.15*u0.x*abs(u0.x),.3*u0.y,1.),min(f.liq*1.5,1.));}
  if(abs(act-52.)<.5&&f.rr>0.){float dI=length((P0-c)*float2(1.,hs.x/max(hs.y,1.)*.6+.4));float bp=(dI-f.rr)/(f.ra>0.?6.:3.5);float cr=exp(-bp*bp);
   if(f.ra>0.){Nf.xy+=(P0-c)/max(length(P0-c),1.)*(-2.*bp*cr)*f.ra*1.8;em2+=imE(.45)*exp(-glpow((dI-f.rr)/2.2,2.))*f.ra*1.3+imE(.3)*cr*f.ra*.25;col*=1.-.4*exp(-glpow((dI-f.rr+6.)/4.,2.))*min(f.ra,1.);}else em2+=imE(.33+.25*-f.ra)*cr*(-f.ra)*3.4;}
  if(f.liq>0.){float dI=length(P0-ip);float rp=sin((dI-f.rr)*.16*(.6+.4*f.ra)+tm*1.5)*exp(-max(f.rr-dI,0.)/40.);Nf.xy+=(P0-ip)/max(dI,1.)*rp*.28*f.liq;}
  if(f.sh>0.){float dI=length(P0-f.lp);for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float tj=f.rr-float(j)*14.;float bp=(dI-tj)/3.;Nf.xy+=(P0-f.lp)/max(dI,1.)*(-2.*bp*exp(-bp*bp))*.35*f.sh;}}
  float BW=plate?1.5:1.05;imRim=inner-bz;
  imSeg(q,P0,Nf,bn*(1.-f.liq),-best,BW,id+bseg*3.+brow*11.,f,Il,glstep(.25,2.8,second+best),blift,metal,col,em);em+=em2*(1.-.9*imLb);
  if(bfl>0.)em+=imE(.42+.3*bfl)*bfl*(exp(-(-best)/.9)*1.6+.12)*min(G4.x,1.6)*(1.-.85*imLb);
  if(f.gl2>0.)em+=(col*1.6+float3(.9,.92,.95)*.22*(.3+.7*exp(-(-best)/1.2)))*f.gl2*(1.-.85*imLb);
  if(brow<.5)col*=1.+.14*f.ch;
  {float gg=min(f.g,bH*.55);float dg=max(abs(abs(P0.y-c.y)-(yb+gg*.5+(P0.y>c.y?f.gB*.5:0.)))-gg*.5-(P0.y>c.y?f.gB*.5:0.),0.);float oG=glstep(.3,3.,gg+(P0.y>c.y?f.gB:0.))*step(.5,bH);
   float It=Il/(1.+.35*Il);float spl=It*oG*(exp(-dg/7.)*.36+exp(-dg/2.)*.32)*(1.-f.liq);em+=imE(.27)*spl;col=mix(col,col*float3(.6,.72,1.),clamp(spl,0.,1.)*.35);
   if(f.vent>0.&&brow<.5)em+=float3(1.,.42,.12)*f.heat*1.4*exp(-max(yb-(P0.y-c.y),0.)/(1.5+3.*H4.y))*(.7+.3*sin(P0.x*.5-tm*6.))*(1.-.85*imLb);
   if(abs(act-57.)<.5&&at>=0.&&bH>.5)em+=imMis(P0,c,hs,yb,bH,at,sd,H4,G4)*(1.-.85*imLb);}
  if(blift>0.){float sf=exp(-(-best)/.8)*max(dot(bn,float2(sd,0.)),0.);col=mix(col,imGold(float3(sd*.6,-.2,.77),q.y,q.x,0.)*1.2,sf*blift);em+=imE(.4)*Il*sf*blift*.5;}
  if(plate&&brow>.5&&bH>=6.&&o4.x>.2&&f.liq<.5){float yc=c.y+(brow<1.5?-1.:1.)*(yb+bH*.5);float ys=q.y-yc;
   float n=nT;float l0=bseg<.5?x0+4.:imCut(bseg,n,x0,W,id+brow*7.);float l1=bseg+1.>n?x0+W-4.:imCut(bseg+1.,n,x0,W,id+brow*7.);
   for(int s=0;s<1;s++){if(l1-l0<16.)break;float xs=(glmod(bseg+brow,2.)<.5?l0+3.4:l1-3.4)+(yc-c.y)*sl;float2 dq=float2(q.x-xs,ys);float r=length(dq);float m=1.-glstep(.75,1.1,r);float rec=1.-glstep(1.05,1.5,r);
    col=mix(col,col*.3,rec*(1.-m));float hh=h21(float2(bseg+float(s),id));float2 s2=float2(cos(hh*3.),sin(hh*3.));float3 hd=float3(.34,.35,.37)*(.6-.5*dq.y)+float3(.5)*glpow(max(0.,1.-length(dq-float2(-.3,-.35))*1.4),3.)*o1.w;
    hd*=1.-.75*(1.-glstep(.1,.28,abs(dot(dq,float2(-s2.y,s2.x)))))*step(r,.7);col=mix(col,hd,m);}}
  if(f.vent>0.&&brow>1.5&&false){float nv=floor(H4.x+.5)+2.;float span=min(W-8.,nv*13.);float gw2=span/nv;float x1=c.x-span*.5;float kk=floor((q.x-x1)/gw2);
   if(kk>=0.&&kk<nv&&-best>.6){float gx=q.x-x1-(kk+.5)*gw2;float inG=1.-glstep(gw2*.5-1.6,gw2*.5-.9,abs(gx));
    float o=clamp(f.vent*1.3-.12*abs(kk-(nv-1.)*.5)/max(nv,1.)*2.,0.,1.);o=o*o*(3.-2.*o);
    float y0b=c.y+yb+.9,h=max(bH-1.8,2.);float ns=max(2.,floor(h/2.4));float v=clamp((q.y-y0b)/h,0.,.999)*ns;float fr=fract(v);float gap=.62*o;
    float inS=step(fr,1.-gap);float top=exp(-fr/.12);float und=glstep(1.-gap-.25,1.-gap,fr)*inS;
    float3 sc=imMetal(normalize(float3(0.,-.7*(1.-o)+.5*o,.6)),0.)*1.6+float3(.25)*top*o1.w*(.4+.6*o);sc*=1.-.7*und;
    float dep=(1.-inS)*sin(clamp((fr-(1.-gap))/max(gap,.01),0.,1.)*PI);float flick=.85+.15*sin(tm*7.+kk*2.3+floor(v)*1.7);
    float3 ge=imE(.3+.1*H4.y)*dep*(1.2+1.2*H4.y)*St*o*flick;
    float m=inG*step(.0,q.y-y0b+.3)*step(q.y-y0b,h+.3);
    col=mix(col,mix(imGun(.05),sc,inS),m);em=mix(em,ge+imE(.3)*top*inS*o*.25*St,m);
    col=mix(col,imGun(.02),(1.-inG)*step(abs(gx),gw2*.5)*m*0.);}}
 }else{
  col=cC;em=eC;}
 if(best>-aw&&best<aw){float a=glstep(-aw,aw,-best);col=mix(cC,col,a);em=mix(eC,em,a);}
 if(f.rk>-5.){
  float ux=(p.x-c.x)/hs.x;float sv=(ux-f.rk)*f.run;float L=exp(-glpow(sv/.2,2.))+exp(min(sv,0.)/.3)*step(sv,0.)*.35*glstep(-1.6,-.2,sv);
  float b=best<0.?clamp(1.-(-best)/1.6,0.,1.):0.;float k=St*(.04+.96*H4.y)*(plate?1.:1.5)*(1.-.85*imLb);
  if(best<0.)em+=(col*2.4+float3(.5,.56,.66)*(.05+.4*b))*L*k;else em+=imE(.3)*L*k*.06;}
 if(f.hl>0.)imHolo(p-c,f.hl,max(-best,0.),at,H4.y,col,em);
 imFace(p,c,hi,inner,bz,best,ip,id,f,E,G4,H4,plate,col,em);
}
void imVentR(float2 q,float r,float ang,float r0,float r1,IMF f,float4 H4,float4 G4,thread float3& col,thread float3& em){if(f.vent<=0.)return;
 float nv=floor(H4.x+.5)+2.;float a=ang-PI*.5;if(abs(a)>1.35)return;float pitch=2.7/nv;float rm2=(r0+r1)*.5;float as=a;float k=floor((as+1.35)/pitch);float ac=-1.35+(k+.5)*pitch;
 float tk=clamp(f.vent*1.25-.08*abs(k-(nv-1.)*.5),0.,1.);float w=pitch*.62*tk*rm2;float dx=(as-ac)*rm2;float inR=glstep(r0,r0+.6,r)*glstep(r1,r1-.6,r);
 float m=(1.-glstep(w*.5-.3,w*.5+.2,abs(dx)))*inR;float dep=clamp(1.-abs(dx)/(w*.5+.01),0.,1.);
 col=mix(col,imGun(.08),m);em=mix(em,imE(.3+.12*H4.y)*dep*(1.4+1.6*H4.y)*min(G4.x,1.6)*tk,m);
 float lip=exp(-glpow((dx-w*.5-.45)/.4,2.))*tk*inR;col=mix(col,float3(.42,.44,.47)*o1.w+float3(.05),lip*.85);col*=1.-.6*exp(-glpow((dx+w*.5+.35)/.4,2.))*tk*inR;}
void imFaceR(float2 q,float r,float ang,float best,float id,IMF f,float4 E,float4 G4,float4 H4,thread float3& col,thread float3& em){
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;if(at<0.)return;float St=min(G4.x,1.6),Rc=G4.y;float zone=r<14.6?0.:r<18.6?1.:2.;
 float seamL=zone>.5&&zone<1.5?exp(-abs(best)/.55):0.;float bev=zone>.5&&zone<1.5&&best<0.?clamp(1.+best/1.6,0.,1.):0.;
 if(abs(act-56.)<.5){float tS=.7*H4.x;float ph=at/tS;float dim=glstep(0.,.06,at)*(1.-glstep(1.,1.4,ph));col*=1.-.45*dim;em*=1.-.5*dim;
  float as=-PI*.5+sd*TAU*min(ph,1.);float dA=glmod((as-ang)*sd,TAU);float dl=min(dA,TAU-dA)*max(r,2.);float live=step(ph,1.);
  float core=exp(-glpow(dl/.8,2.))*live;float trail=exp(-dA/.55)*live;float age=dA/TAU*tS;float fade=exp(-age/.16)*step(0.,ph);
  float cont=clamp(seamL*1.2+bev*.35+glstep(.3,.5,imLum(col))*1.2+(zone>1.5?.5:0.),0.,1.);
  imFE+=(imE(.66)*core*2.4*(1.-.7*imLb)+imE(.42)*trail*(zone<.5?.55:.25)*(1.-.5*imLb)+imE(.48)*cont*fade*(1.-step(ph,0.))*1.1*(.3+.7*H4.y)*step(.5,zone))*St;}
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;
  if(t2<0.){float u=at/tb;float fl=.7+.3*sin(at*83.+id)*sin(at*41.);imFE+=imE(.36+.3*u)*seamL*u*u*1.9*fl*St+imE(.3)*exp(-abs(r-14.6)/.8)*u*u*.8*fl*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-glpow((t2-.1)/.03,2.))*.8;float a1=-PI*.15;float2 A=float2(cos(a1),sin(a1))*-17.*sd,B=-A;float2 bo=imBolt(q,A,B,id+3.);
   float2 b2=imBolt(q,mix(A,B,.5),float2(cos(1.9),sin(1.9))*16.5,id+17.);bo=max(bo,b2*.8);float3 hot=mix(imE(.95),imE(.5),imLb);
   imFE+=(hot*bo.x*2.4+imE(.45)*bo.y*.9)*dk*St+imE(.38)*(seamL+exp(-abs(r-14.6)/.8)*.6)*(exp(-t2/.45)*1.3+dk*.6)*St;}}
 else if(abs(act-60.)<.5&&f.vent>0.){imFE+=imE(.3+.08*H4.y)*f.vent*(exp(-max(14.6-r,0.)/1.2)*step(r,14.6)*.7)*(.8+.6*H4.y)*St;}
 else if(abs(act-62.)<.5){float ga=-PI*.85+sd*TAU*.95*glstep(0.,.6,at);float dA=abs(glmod(ang-ga+PI,TAU)-PI);float dl=dA*max(r,3.);float k=(1.-glstep(.75,.92,at))*St;
  float band=exp(-glpow(dl/(5.*H4.x),2.))*k;float sharp=exp(-glpow(dl/1.,2.))*k;
  float2 fh=h22(floor(q*1.3)+id*5.);float fk=grain(q*1.3)*step(.9,fh.x)*(.6+.4*sin(tm*12.+fh.y*30.));
  if(zone>.5)imFE+=col*band*2.8+float3(.75,.78,.82)*band*.3+float3(.95)*sharp*(zone>1.5?1.2:.8)+float3(1.,.97,.92)*fk*band*1.4*H4.y;
  else imFE+=float3(.55,.62,.75)*exp(-glpow(dl/(3.5*H4.x),2.))*k*.35*glstep(4.,13.,r)+imE(.45)*sharp*.3*glstep(4.,13.,r);}
}
void imRing(float2 q,float2 px,float id,float hov,IMF f,float4 E,float4 G4,float4 H4,thread float3& col,thread float3& em,thread float& cov,thread float& inner){
 col=float3(0.);em=float3(0.);float r=length(q);float ang=glatan(q.y,q.x);float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;
 float bd=r-19.5;cov=clamp(.5-bd*ka,0.,1.);inner=-bd;if(bd>1.)return;
 float Il=f.I*.65*(1.+f.lk*.3);float2 nr=q/max(r,1.);float open=glstep(0.,2.4,f.g*.6);
 if(r>18.6){float tb=clamp((r-18.6)/.9,0.,1.);float3 N=normalize(float3(nr*(.25+tb*tb*1.3),1.));col=imGold(N,ang*19.,r,f.gb*.6);
  col=mix(col,float3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(q*1.4+id,tb)*.85);float lip=glstep(18.95,18.6,r);col*=1.-.5*lip;em=imE(.4)*(Il/(1.+.5*Il))*lip*.08+imE(.36)*f.sh*glstep(19.4,18.7,r)*.9*imLat;
  if(f.heat>0.)em+=float3(1.,.42,.12)*f.heat*.5*glstep(.2,1.,q.y/19.5);imFaceR(q,r,ang,-1.,id,f,E,G4,H4,col,em);return;}
 float sg=TAU/6.;float best=1e4,second=1e4,bk=0.,blift=0.,bfl=0.;float2 bn=float2(0.),bq=q;
 for(int k=0;k<6;k++){float fk=float(k);float ac=-PI+(fk+.5)*sg;float2 bi=float2(cos(ac),sin(ac));float sh=min(f.g*.85,1.8)+f.vent*(.5+.3*H4.y);float lf=0.;float qrot=0.;float sfl=0.;
  if(f.asmT>=0.){float un=fract(fk/6.+(sd>0.?0.:.5));float tl=.12+un*.5*H4.x*.2/H4.y;float a=clamp((f.asmT-tl+.18)/.18,0.,1.);float ar=1.-a;if(a<.001)continue;sh+=ar*ar*9.;lf=ar;qrot=ar*ar*.9*sd;sfl=f.asmT>tl?exp(-(f.asmT-tl)/.07):0.;}
  float2 qs=q-bi*sh;if(qrot!=0.){float cr=cos(qrot),sr=sin(qrot);qs=float2x2(float2(cr,sr),float2(-sr,cr))*qs;}if(f.vent>0.){float tl=f.vent*.55*sd;float cr=cos(tl),sr=sin(tl);float2 pc=bi*16.9;qs=float2x2(float2(cr,sr),float2(-sr,cr))*(qs-pc)+pc;}float rs=length(qs);float da=glmod(glatan(qs.y,qs.x)-ac+PI*3.,TAU)-PI;
  float dA=(abs(da)-sg*.5)*rs+.34;float dR=max(15.3+.34-rs,rs-18.45);float s=max(dA,dR);
  float2 n;if(dA>dR){float2 t=float2(-sin(ac+sign(da)*sg*.5),cos(ac+sign(da)*sg*.5));n=t*sign(da);}else n=rs>16.9?qs/rs:-qs/rs;
  if(s<best){second=best;best=s;bn=n;bq=qs;bk=fk;blift=lf;bfl=sfl;}else second=min(second,s);}
 second=min(second,min(max(18.6-r,0.),max(r-14.6,0.)));
 if(r<14.6){
  col=float3(.01,.015,.022)+float3(.6,.65,.7)*glpow(max(0.,1.-length(q-float2(-4.5,-6.5))/5.),2.)*.1*o1.w;em=imE(.3)*(Il/(1.+.5*Il))*exp(-(14.6-r)/1.1)*.18+float3(.8,.85,.92)*f.gl2*.3*(1.-.85*imLb);
  if(f.liq>0.){float3 Ng=normalize(float3(q/14.6*.7+nr*sin(r*.4-tm*1.5)*.25,1.));col=mix(col,imChrome(imRef(Ng),Ng,px),f.liq*.9);}
  if(f.sh>0.){float rp=0.;for(int j=0;j<4;j++){if(float(j)>=f.ra)break;rp+=exp(-glpow((r-(f.rr*.5-float(j)*7.))/1.4,2.));}em+=(imE(.3)*exp(-(14.6-r)/1.6)*.5+imE(.4)*rp*.5+imE(.27)*.06)*f.sh*(1.-.85*imLb);}
 }else if(best<.45){
  float t=clamp((length(bq)-16.9)/1.6,-1.,1.);float3 Nf=float3(bq/max(length(bq),1.)*t*.6+float2(0.,-.04),1.);
  if(f.liq>0.){float dI=length(q);Nf.xy+=nr*sin(dI*.35-tm*1.5)*.3*f.liq;}
  float3 em2=float3(0.);if(abs(act-52.)<.5&&f.rr>0.){float bp=f.ra>0.?(r-f.rr*.55)/3.:(r-(18.6-3.5*(-f.ra)))/1.2;float cr=exp(-bp*bp);
   if(f.ra>0.){Nf.xy+=nr*(-2.*bp*cr)*f.ra*1.4;em2+=imE(.45)*exp(-glpow((r-f.rr*.55)/1.3,2.))*f.ra*1.4+imE(.3)*cr*f.ra*.3;}else em2+=imE(.33+.25*-f.ra)*cr*(-f.ra)*3.4;}
  if(f.sh>0.){for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float bp=(r-(f.rr*.5-float(j)*7.))/2.;Nf.xy+=nr*(-2.*bp*exp(-bp*bp))*.4*f.sh;}}
  imRim=(18.6-r)*1.6;imSeg(bq*1.3,px,Nf,bn,-best,1.1,id+bk,f,Il,glstep(.25,2.8,second+best),blift,false,col,em);em+=em2;
  if(bfl>0.){em+=imE(.42+.3*bfl)*bfl*(exp(-(-best)/.7)*1.6+.12)*min(G4.x,1.6);imFE+=imE(.6)*bfl*exp(-abs(best)/.6)*2.4*min(G4.x,1.6);col+=imGold(float3(nr*.6,.77),r,ang,0.)*bfl*exp(-(18.45-length(bq))/.7)*1.2;}
  if(f.gl2>0.)em+=(col*1.8+float3(.9,.92,.95)*.3*(.3+.7*exp(-(-best)/.8)))*f.gl2;
  {float It=Il/(1.+.35*Il);float oR=glstep(.3,2.5,f.g*.85);float spl=It*oR*(exp(-(-best)/3.)*.2+exp(-(-best)/1.2)*.22);em+=imE(.27)*spl;col=mix(col,col*float3(.6,.72,1.),clamp(spl,0.,1.)*.35);}
  col*=1.+.1*hov;
  if(glmod(bk,2.)<.5){float2 sp=float2(cos(-PI+(bk+.5)*sg),sin(-PI+(bk+.5)*sg))*16.9;float2 dq=bq-sp;float rr=length(dq);float m=1.-glstep(.65,1.,rr);col=mix(col,col*.35,(1.-glstep(.95,1.35,rr))*(1.-m));col=mix(col,float3(.36,.37,.39)*(.75-.4*dq.y),m);}
  if(blift>0.){float sf=exp(-(-best)/.8);col=mix(col,imGold(float3(nr*.6,.77),r,ang,0.),sf*blift);}
  if(best>-.45){float3 cC,eC;imCav(q*1.2,max(best,0.),max(second,0.),Il,f,id,cC,eC);float a=glstep(-.45,.45,-best);col=mix(cC,col,a);em=mix(eC,em,a);}
 }else{imCav(q*1.2,best,second,Il,f,id,col,em);
}
  if(f.jet>0.){float a0=PI*.5;float da=glmod((ang-a0)*sd+TAU,TAU);float L=TAU*.85*(.25+.6*H4.y)*(1.-exp(-at/.1));float u=min(da/max(L,.001),1.);float nd=floor(H4.x+.5)+1.;float on2=step(da,L)*glstep(0.,.15,da);
   float w=.7+1.1*sqrt(u)*(1.-.6*glstep(.6,1.,u));float band=exp(-glpow((r-15.)/w,2.));float dia=glpow(abs(cos(u*PI*nd*1.5)),12.)*(1.-.6*u);
   float core=exp(-glpow((r-15.)/(w*.35),2.))*glpow(1.-u,1.4);float halo=exp(-abs(r-15.)/2.4)*(1.-u);
   em+=(imE(.3+.08*(1.-u))*band*1.6+imE(.78+.2*(1.-u))*core*1.6+imE(.85)*dia*band*1.3+imE(.28)*halo*.35)*f.jet*on2*(1.-.85*imLb);
   float nz=exp(-length(q-float2(0.,15.))/1.6)*glstep(0.,.1,f.jet);em+=imE(.85)*nz*1.2*f.jet;}
 if(f.hl>0.){imHolo(q*.8,f.hl,r<14.6?3.:max(-best,0.),at,H4.y,col,em);if(r<14.6)em+=imE(.3)*f.hl*exp(-glpow((r-14.)/1.,2.))*.8;}
 imFaceR(q,r,ang,r<14.6?1.:best,id,f,E,G4,H4,col,em);
}
float3 imDiscFx(float2 q,float r,float ang,float act,float at,float sd,float St,float4 H4,IMF f,float id,thread float3& col){
 float3 a=float3(0.);float cs=TAU/10.;float kk=floor((ang+PI)/cs);float am=ang+PI-(kk+.5)*cs;float gapD=(cs*.5-abs(am))*max(r,1.);
 float cb=glstep(26.2,27.,r)*(1.-glstep(33.,33.8,r));float lens=1.-glstep(20.,21.,r);float gold=glstep(36.3,36.8,r)*(1.-glstep(37.7,38.2,r));float hz=glstep(33.2,33.8,r)*(1.-glstep(36.4,36.9,r));
 if(abs(act-54.)<.5){
  float e=glstep(0.,.06,at)*(1.-glstep(.72,.98,at));float H=PI*.5+sd*TAU*(.1+1.1*glstep(0.,.92,at));
  float bh=glmod((H-ang)*sd+TAU*4.,TAU);float Lp=TAU*(.06+.58*H4.y)*(1.-exp(-at/.1));float u=bh/max(Lp,.01);float on2=step(u,1.);
  float w=(.8+2.*sqrt(min(u,1.)))*(1.-.45*glstep(.6,1.,u))*(.55+.15*H4.x)*(.6+.4*H4.y);float dr=r-30.;
  float body=exp(-glpow(dr/w,2.))*glpow(max(1.-u,0.),.7);float core=exp(-glpow(dr/(w*.32),2.))*glpow(max(1.-u,0.),1.5);float nd=floor(H4.x+.5)+2.;
  float dia=glpow(abs(cos(u*PI*nd)),14.)*exp(-glpow(dr/(w*.55),2.))*(1.-.6*u)*step(.05,u);
  float vent=exp(-glpow(gapD/.9,2.))*exp(-glpow(dr/2.6,2.))*(1.-u);float head=exp(-bh*bh/.012)*exp(-glpow(dr/2.,2.));
  float heat=exp(-bh/max(Lp*1.2,.2))*glstep(0.,.15,at)*(1.-glstep(.85,1.4,at));
  a+=(imE(.3+.08*(1.-u))*body*1.5+imE(.74+.2*(1.-u))*core*1.9+imE(.85)*dia*2.4+imE(.62)*vent*1.4)*on2*e*St+imE(.9)*head*2.2*e*St+float3(1.,.42,.12)*heat*cb*.45*St;}
 else if(abs(act-62.)<.5){
  float ga=-PI*.85+sd*TAU*.95*glstep(0.,.6,at);float dA=abs(glmod(ang-ga+PI,TAU)-PI);float k=(1.-glstep(.75,.92,at))*St*glstep(0.,.04,at);
  float dl=dA*max(r,3.);float band=exp(-glpow(dl/(5.*glpow(H4.x,2.5)),2.));float sharp=exp(-glpow(dl/(1.3*H4.x),2.));
  float2 dg=float2(cos(ga),sin(ga));float st=exp(-glpow((dot(q,dg)-14.5)/(1.5*H4.x*H4.x),2.))*lens*glstep(9.,14.,r);
  col+=(float3(1.,.84,.58)*band*1.6*gold+float3(1.,.97,.9)*sharp*1.8*gold+float3(.7,.74,.8)*band*.9*hz+float3(.9,.93,1.)*sharp*.6*hz+float3(.78,.84,.92)*st*.3*(.4+.6*H4.y)+float3(1.,.95,.85)*step(.93,h21(floor(q*1.4)+id))*(.6+.4*sin(tm*12.+q.x))*band*(gold+hz)*1.3*H4.y)*k;}
 else if(abs(act-59.)<.5){
  float tb=.25*H4.x;float t2=at-tb;float ord=glmod((kk-7.)*sd+20.,10.);
  if(t2<0.){float u=at/tb;float lit=glstep(ord/10.,ord/10.+.06,u);float fl=.7+.3*sin(at*83.+kk*2.3)*sin(at*41.+kk);a+=imE(.3+.12*u)*cb*lit*(.55+.5*u)*fl*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-glpow((t2-.1)/.03,2.))*.8;float2 bo=float2(0.);
   for(int j=0;j<5;j++){float a0=-PI+(float(j)*2.+.5+glmod(id,2.))*cs;float2 A=float2(cos(a0),sin(a0))*30.,B=float2(cos(a0+cs),sin(a0+cs))*30.;bo=max(bo,imBolt(q,A,B,id+float(j)*7.));}
   a+=(imE(.95)*bo.x*2.2+imE(.45)*bo.y*.9)*dk*St*(.25+.75*H4.y)+imE(.32)*cb*(exp(-t2/.25)*.4+dk*.25)*St+imE(.33)*hz*exp(-t2/.3)*.2*St;}}
 else if(abs(act-53.)<.5){
  float env=glstep(0.,.05,at)*exp(-max(at-.3,0.)/.22)*St;float cb2=1.+1.8*exp(-glpow((at-.17)/.08,2.));
  float fl=exp(-glpow((r-18.)/2.4,2.))*lens*1.1+exp(-glpow((r-20.3)/.7,2.))*.9;
  float sx=abs(q.x);float sL=20.+16.*min(H4.y,1.);float strk=exp(-glpow(q.y/1.,2.))*(1.-glstep(sL-3.,sL,sx))*glstep(11.,17.,sx)*(.4+.6*H4.y);float halo=exp(-glpow(q.y/3.2,2.))*(1.-glstep(sL-6.,sL,sx))*glstep(10.,18.,sx);
  a+=(imE(.5)*fl*cb2+imE(.78)*strk*1.8*cb2+imE(.45)*halo*.45+imE(.36)*cb*.16*H4.x*(.7+.3*cb2))*env;}
 else if(abs(act-60.)<.5&&f.vent>0.){
  float o=f.vent;float n=16.+8.*floor(H4.x-2.5);float u=fract((ang+PI)/TAU*n);float hw=.5-.36*o;float x=(u-.5)/hw;float slat=1.-glstep(.9,1.05,abs(x));
  float tl=exp(-glpow((abs(x)-.92)/.12,2.))*step(0.,x*sd);float3 sc=imGun(.3)*(1.+1.4*clamp(x*sd,0.,1.))+float3(.5,.52,.56)*tl*.35*o1.w;
  float hb=glstep(33.6,34.2,r)*(1.-glstep(36.,36.5,r));col=mix(col,mix(imGun(.15),sc,slat),hb*glstep(0.,.15,o));
  float sh=1.+.35*H4.y*sin(r*2.3-tm*7.+ang*5.);a+=imE(.3+.08*H4.y)*(1.-slat)*hb*o*1.7*(.8+.6*H4.y)*sh*St+imE(.55)*tl*hb*o*.6*St+imE(.32)*cb*o*.25*St+float3(1.,.42,.12)*f.heat*cb*.3;}
 float lc=1.-glstep(13.,18.,r);float ll=dot(a,float3(.2126,.7152,.0722));a*=mix(1.,.08/(.08+ll),lc);
 return a;}
void imDisc(float2 q,float id,float hov,IMF f,float4 E,float4 G4,float4 H4,float surge,float chase,float outM,float sweep,thread float3& col,thread float3& em,thread float& cov,thread float& inner){
 col=float3(0.);em=float3(0.);float r=length(q);float ang=glatan(q.y,q.x);float bd=r-38.;cov=clamp(.5-bd*ka,0.,1.);inner=-bd;if(bd>1.)return;
 float out_=o3.x*(.22+.78*o5.z)*outM*(1.+.3*hov)+surge*.7;float hum=.92+.08*sin(tm*3.93);out_*=hum;float2 nr=q/max(r,1.);float I=f.I*.3;
 float sg=TAU/8.;float k=floor((ang+PI)/sg);float ac=-PI+(k+.5)*sg;float2 bi=float2(cos(ac),sin(ac));float sh=hov*.6;
 if(f.asmT>=0.){float un=fract(k/8.+(E.z>0.?0.:.5));float tl=.12+un*.5*H4.x*.2/H4.y;sh+=(1.-clamp((f.asmT-tl+.18)/.18,0.,1.))*2.;}
 float2 qs=q-bi*sh;float rs=length(qs);
 if(rs>33.4&&r>26.6){
  float ed=min(abs(qs.x*sin(ac-sg*.5)-qs.y*cos(ac-sg*.5)),abs(qs.x*sin(ac+sg*.5)-qs.y*cos(ac+sg*.5)));
  if(rs>36.6&&rs<38.){float tb=clamp((rs-36.6)/1.4,0.,1.);float3 N=normalize(float3(nr*(.2+tb*tb*1.2),1.));col=imGold(N,ang*38.,rs,f.gb*.5)*1.15;col=mix(col,float3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(q*1.2+id,tb)*.8);col*=1.-.4*glstep(36.9,36.6,rs);col*=1.+.25*hov;}
  else if(rs<=36.6){float t=clamp((rs-35.)/1.6,-1.,1.);float3 N=normalize(float3(nr*t*.8,1.));float mach=.86+.1*sin(rs*9.)+.06*n2(float2(ang*60.,rs));
   col=float3(.2,.21,.23)*mach*(.45+.7*clamp(dot(N,normalize(IML))*.85+.15,0.,1.))+float3(.6)*glpow(max(-N.y,0.),3.)*.25*o1.w;
   float2 fq=qs-bi*35.;float fr=length(fq);float m=1.-glstep(.8,1.15,fr);col=mix(col,col*.35,(1.-glstep(1.1,1.5,fr))*(1.-m));col=mix(col,float3(.46,.47,.5)*(.7-.35*fq.y),m);
   col*=1.+.15*hov;col=mix(col,float3(.05)+float3(.085,.09,.1)*.3+float3(1.)*glpow(max(0.,sin(q.y*.4+q.x*.1-tm*3.)),16.)*.4,f.liq*.8);imVentR(q,r,ang,33.8,36.3,f,H4,G4,col,em);}
  else col=imGun(.4);
  if(ed<.34){col=imGun(.3);em+=imGap(.04+I*.12);}
  if(sh>.05&&rs<=33.4){col=imGun(.3);em+=imGap(.08+I*.2)*.8;}
 }else if(r>33.4||(rs<=33.4&&r>32.8)){col=imGun(.3);em+=imGap(I+out_*.12);}
 else if(r>26.6){
  float cs=TAU/10.;float kk=floor((ang+PI)/cs);float am=ang+PI-(kk+.5)*cs;float gw=abs(am)*r;float half_=cs*.5*r;
  float blk=1.-glstep(half_-1.,half_-.45,gw);float t=clamp((r-29.7)/3.1,-1.,1.);float3 N=normalize(float3(nr*t*.7,1.));
  float3 cu=mix(o2.rgb,float3(.7,.36,.17),.55);float wind=.72+.28*glstep(-.4,.7,sin(am*r*7.5));
  float3 cc=cu*(.18+.55*clamp(dot(N,normalize(IML))*.85+.15,0.,1.))*wind+float3(.9,.7,.5)*glpow(max(-N.y,0.),3.)*.3*o1.w;
  float chd=glmod(kk*cs-chase+PI*3.,TAU)-PI;float ch=exp(-chd*chd/(.15+.7*imSpin))*(1.+2.2*imSpin);float lv=out_*(.55+.45*imBr(kk*.7))+ch*(.35+surge)*(.4+.6*o5.z)+I*.5+.3*imSpin;
  if(sweep>0.){float da=glmod(ang+PI*.5+TAU*2.,TAU);float hd=sweep-da;float tail=hd>0.?exp(-hd/1.4):0.;float head=exp(-hd*hd/.05);lv+=(tail*.9+head*2.2)*min(G4.x,1.6)*step(0.,sweep-da+.3);}
  if(sweep<-.001){float da=glmod(-(ang+PI*.5)+TAU*2.,TAU);lv*=mix(1.,.2,glstep(-.3,.3,-sweep-da));}
  col=mix(imGun(.25),cc,blk);em+=imE(.27+.12*min(lv,1.5))*(1.-blk)*lv*.6+imE(.32)*lv*exp(-(half_-gw)/.8)*blk*.35+imE(.4)*ch*blk*.18*o5.z;
 }else if(r>25.8){col=imGun(.35)*(1.+.5*clamp(-q.y/r,0.,1.));em+=imE(.35)*out_*.08;}
 else if(r>21.6){
  float b=1.-glpow(abs(r-23.7)/2.1,2.);float lv=out_*(.85+.15*n2(float2(ang*3.+tm*.3,1.)));col=float3(.05,.06,.075);
  em+=imE(.34+.3*min(lv,1.3)*b*b)*b*lv*1.05+imE(.3)*lv*.2;
 }else if(r>20.8){col=imGun(.3);em+=imE(.35)*out_*.15;}
 else{
  float3 N=normalize(float3(q/20.8*.55,1.));col=float3(.01,.016,.026)*(1.+.4*clamp(N.y,0.,1.));
  float ring=exp(-(20.8-r)/3.2);float core=exp(-r/6.5);float st=1.-glstep(.2,.5,abs(r-12.5));
  col+=float3(.06,.07,.08)*st*(.6+.4*clamp(-q.y/12.,-1.,1.));
  em+=imE(.38+.2*out_)*ring*out_*.6+imE(.33+.25*min(out_,1.3))*core*out_*.55+imE(.35)*st*out_*.12;
  col+=float3(.75,.8,.85)*glpow(max(0.,1.-length((q-float2(-6.5,-9.))*float2(1.,1.6))/7.),2.)*.16*o1.w;}
}
float4 paint(float2 px,float4 fr){
 imSK=o3.y<1.?o3.y:1.+(o3.y-1.)*3.;
 float sy=sk.y,x0=sk.x,x1=sk.x+sk.z,pX=sk.w;
 float light=0.,haze=0.,shadow=0.;float2 dspF=float2(0.);float3 mCol=float3(0.),mEm=float3(0.),addE=float3(0.);float mCov=0.,mIn=0.;float vapA=0.;
 float2 PX=px;
 for(int j=0;j<4;j++){float4 Q=cR[j];if(Q.z<=0.)continue;float2 hs=Q.zw*.5,c=Q.xy+hs;float2 ad=abs(px-c)-hs;if(ad.x>30.||ad.y>30.)continue;float d=sdRR(px,c,hs,cP[j].x);
  shadow=max(shadow,exp(-max(d,0.)/5.)*.4*step(0.,d));
  if(d<1.){IMF f=imNone();f.I=(.05+.07*imBr(float(j)))*imSK*cP[j].w+cP[j].z*.35;
   if(rm<.5){float gp=fract(tm/9.+float(j)*.37);float gx=(px.x-c.x)/(hs.x+30.)+(px.y-c.y)/(hs.x+30.)*3.;f.gb=exp(-glpow((gx+1.3-2.6*glstep(0.,.14,gp))/.08,2.))*step(gp,.15)*.35*o4.w*cP[j].w;}
   float3 col,em;float cov,inn;imPlate(px,c,hs,cP[j].x,1.6,0.,0.,min(floor(hs.x*2./190.*(.4+1.2*o4.x)),5.),float(j)*13.+5.,0.,f,float4(-1.,-1.,1.,0.),float4(1.),float4(1.),c,false,true,col,em,cov,inn);
   mCol=col;mEm=em;mCov=cov;mIn=inn;}}
 for(int i=0;i<16;i++){float4 R=bR[i];if(R.z<=0.)continue;float2 hs=R.zw*.5,c=R.xy+hs;float2 ad=abs(PX-c)-hs;if(ad.x>40.||ad.y>40.)continue;
  float4 A=bA[i],B=bB[i],C=bC[i],D=bD[i],E=bE[i];float kind=B.w;if(kind>3.5&&kind<4.5)continue;
  float4 G4=bG[i],H4=bH[i],I4=bI[i];float St=min(G4.x,1.6),Rc=G4.y,Gl=G4.z;float hf=A.y,lev=A.w;float act=E.x,at=E.y;bool on=at>=0.;float sd=E.z>=0.?1.:-1.;
  bool isI=kind>.5&&kind<1.5;bool isD=kind>1.5&&kind<2.5;bool circ=isI||isD;float rad=isI?hs.x-3.5:hs.x;
  float ds=circ?length(PX-c)-rad:sdRR(PX,c,hs,A.x);float2 ip=circ?c:R.xy+B.xy;if(!circ&&B.y<=0.)ip.y=c.y;
  float mg=kind<.5?11.:kind>2.5?4.5:7.;float cm=(1.-glstep(mg*.4,mg,ds))*(c.y<sy?1.:glstep(sy+5.,sy+11.,PX.y));
  float inF=1.-glstep(-1.,.5,ds);imLb=imLab(PX,bF[i]);imLbR=bF[i].z>bF[i].x+1.?imLab(float2(clamp(PX.x,bF[i].x,bF[i].z),PX.y),bF[i]):0.;
  float gsc=kind<.5?1.:kind>2.5?(R.w>50.?.8:.62):.62;
  imCi=circ?1.:0.;IMF f=imFx(PX,c,circ?float2(rad):hs,ip,E,G4,H4,hf,lev,float(i)*1.7+1.,gsc);f.I+=C.w*.25*imSK;
  if(!circ&&kind<.5)shadow=max(shadow,exp(-max(ds-1.-hf*1.5,0.)/(3.5+3.*hf))*(.32+.25*hf)*step(0.,ds));
  float3 col=float3(0.),em=float3(0.);float cov=0.,inner=0.;imFE=float3(0.);
  if(on&&(abs(act-56.)<.5||abs(act-55.)<.5||abs(act-57.)<.5))imLC=max(imLC,glstep(0.,.35,imLb)*inF);
  if(on&&(abs(act-53.)<.5||abs(act-54.)<.5||abs(act-59.)<.5||abs(act-60.)<.5||abs(act-62.)<.5)){float w=imLabW(PX,bF[i])*(1.-glstep(-3.,1.,ds));if(abs(act-54.)<.5&&kind>2.5&&R.w>50.)w*=1.-glstep(c.y+hs.y-10.,c.y+hs.y-8.,PX.y);if(w>imLS){imLS=w;imLH=abs(act-62.)<.5?float3(1.,.62,.58):fxCol(imE(.5),I4);}}
  float bH=kind<.5?max(5.,hs.y-2.2-11.):max(3.6,min(6.,hs.y-1.2-(R.w>50.?15.5:10.)));
  if(kind<.5){imPlate(PX,c,hs,A.x,2.2,bH,clamp(floor(hs.x*2./40.*(.45+1.1*o4.x)),1.,5.),0.,float(i)*7.3,hf,f,E,G4,H4,ip,true,false,col,em,cov,inner);
   if(cov>0.){mCol=col;mEm=fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4);mCov=cov;mIn=inner;}}
  else if(kind<1.5){float scl=19.5/max(hs.x-3.5,4.);float2 q=(PX-c)*scl;IMF f2=f;if(f2.jet>0.)f2.gB=min(f2.gB,.6);f2.g*=scl;f2.cd*=scl;imRing(q,PX,float(i)*3.1,hf,f2,E,G4,H4,col,em,cov,inner);inner/=scl;
   if(cov>0.){mCol=col;mEm=fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4);mCov=cov;mIn=inner;}}
  else if(kind<2.5){float scl=38./hs.x;float2 q=(PX-c)*scl;IMF f2=f;f2.g*=scl;
   float pl=o5.w;float sw=on?at*TAU*1.6*(pl>.5?1.:-1.):-1.;float surge=o6.x*min(St,1.6)*pl+(on?glstep(0.,.08,at)*exp(-at/.4)*.35*min(St,1.6)*pl:0.);
   bool dfx=on&&(abs(act-53.)<.5||abs(act-54.)<.5||abs(act-59.)<.5||abs(act-60.)<.5||abs(act-62.)<.5);if(dfx)f2.vent=0.;
   imSpin=A.z;imDisc(q,float(i),hf,f2,E,G4,H4,surge,C.y,C.z,on?(pl>.5?min(sw,TAU*1.3):-min(at*TAU*2.4,TAU*1.1)-.01):-1.,col,em,cov,inner);inner/=scl;
   if(dfx&&cov>0.){float dr=length(q);em+=imDiscFx(q,dr,glatan(q.y,q.x),act,at,sd,St,H4,f,float(i),col);}
   light+=o3.x*(.22+.78*o5.z)*C.z*.2*exp(-max(ds,0.)/24.)+surge*.25*exp(-max(ds,0.)/26.);
   if(cov>0.){mCol=col;mEm=fxCol(em,I4);mCov=cov;mIn=inner;}}
  else if(kind<3.5){
   float d=sdRR(PX,c,hs,A.x);if(d<1.&&mCov>.01){imPlate(PX,c,hs-float2(.5),max(A.x-.5,1.),.9,bH,R.z>110.?2.:R.z>60.?1.:1.,0.,float(i)*7.3,hf,f,E,G4,H4,ip,false,false,col,em,cov,inner);
    mCol=mix(mCol,col,cov);mEm=mix(mEm,fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4),cov);}}
  else{
   float L0=R.x+6.,L1=R.x+R.z-6.;float kx=mix(L0,L1,clamp(D.x,0.,1.));float dy=PX.y-c.y;float env=glstep(0.,.05,at)*exp(-at/.9)*1.5*min(1.,St*1.25)*step(0.,at);float dr=D.z;
   float d=sdRR(PX,float2((L0+L1)*.5,c.y),float2((L1-L0)*.5+1.,4.2),3.);float fillM=glstep(kx+1.,kx-1.,PX.x);float vv=clamp(dy/4.2,-1.,1.);
   float3 Nv=normalize(float3(0.,vv*.9,1.));float3 vc=imMetal(Nv,0.)*1.3;vc=mix(vc,o2.rgb*o2.rgb*.6+float3(.3)*glpow(max(-vv,0.),4.)*o1.w,glstep(3.4,4.,abs(dy)));
   float inC=1.-glstep(1.2,1.7,abs(dy));vc=mix(vc,float3(.008,.011,.016),inC);
   float Ev=fillM*(.28+.25*D.x+.2*hf+.35*dr)*(.85+.15*sin((PX.x-tm*30.*o3.z)/7.))*(lev>0.?1.:.4);float3 ve=float3(0.);
   if(abs(act-80.)<.5){float fr=mix(L0,kx,clamp(at/.3,0.,1.));Ev+=(fillM*env*St*.6+env*St*exp(-glpow((PX.x-fr)/5.,2.))*fillM*2.2)*Gl*Gl;
    float pw=fract((PX.x-L0)/9.-tm*1.6*o3.z);Ev*=1.+.5*glpow(pw,6.)*fillM;}
   ve=(imE(.38+.4*min(Ev,1.4))*exp(-dy*dy/.7)*1.2+imE(.34)*inC*.4)*Ev;
   if(abs(act-81.)<.5){
    float nc=8.;float cw=(L1-L0)/nc;float ci=floor((PX.x-L0)/cw);float cx2=L0+(ci+.5)*cw;float qx=PX.x-cx2;float cdd=sdRR(float2(qx,dy),float2(0.),float2(cw*.5-1.2,3.),1.2);
    float cm2=clamp(.5-cdd,0.,1.)*step(0.,ci)*step(ci,nc-1.);float lit=step(cx2,kx+.5)*(.45+(on?St*.8*Gl*Gl*exp(-max(at-ci*.04,0.)/.45)*step(ci*.04,at):0.));
    float cap=glstep(cw*.5-2.6,cw*.5-1.9,abs(qx));float3 cellC=mix(float3(.02,.025,.032),o2.rgb*o2.rgb*.8*(.6+.5*(-dy/3.)),cap);
    float gl2=exp(-glpow(dy/2.,2.))*(1.-cap)*(1.-glstep(cw*.5-3.,cw*.5-1.6,abs(qx)));
    vc=mix(vc,cellC,cm2);ve=mix(ve,imE(.36+.35*lit)*lit*gl2*1.5+imE(.3)*.03,cm2);}
   if(abs(act-82.)<.5&&rm<.5){
    float thr=H4.x;float mv=max(dr,env*.9);float al=kx-PX.x-4.5;float L=(30.+40.*thr)*min(mv*1.3,1.);float u=clamp(al/max(L,1.),0.,1.);float msk=glstep(-1.,1.,al)*(1.-glstep(L*.65,L,al))*glstep(L0-1.,L0+6.,PX.x);
    float w=1.3+4.*sqrt(u)*(1.-.35*glstep(.7,1.,u));float body=exp(-glpow(dy/w,2.))*msk;float core=exp(-glpow(dy/(.6+.7*u),2.))*msk*glpow(1.-u,1.1);
    float sp=7.+3.*u;float dph=fract(al/sp+.5)-.5;float dia=exp(-glpow(dph*sp/1.3,2.))*exp(-glpow(dy/(w*.45),2.))*msk*(1.-.55*u)*step(4.,al);
    addE+=(imE(.3+.1*(1.-u))*body*1.6*(1.-u*.6)+imE(.8+.15*(1.-u))*core*2.+imE(.92)*dia*2.4)*mv*St*max(Gl*Gl,.5);haze=max(haze,body*mv*.9);
    addE+=imE(.88)*exp(-length(float2(PX.x-kx+4.5,dy*.8))/2.4)*mv*2.*St;
    ve+=float3(1.,.42,.12)*exp(-max(al,0.)/(12.+20.*thr))*step(0.,al)*mv*.35*glstep(1.,3.,abs(dy));}
   float kr=5.;float kd=length(PX-float2(kx,c.y));float kc=clamp(kr+.5-kd,0.,1.);float ny=(PX.y-c.y)/kr;
   float3 kcol=mix(float3(.2,.21,.23)*(.5+.6*(-ny)),o2.rgb*(.5+.6*(-ny)),glstep(3.6,4.4,kd));float core=1.-glstep(1.6,2.4,kd);float rg=1.-glstep(.25,.6,abs(kd-3.1));
   float3 kem=imE(.5+.15*hf+.2*dr+.3*env)*core*1.3+imE(.4)*rg*(.3+.5*dr+.5*env);vc=mix(vc,kcol*(1.-core)+float3(.02)*core,kc);ve=mix(ve,kem,kc);
   addE+=imE(.45)*exp(-max(kd-kr,0.)/3.)*(1.-kc)*(.05+.25*dr+.35*env)*Gl;
   float cv=max(clamp(.5-d*ka,0.,1.),kc);ve=fxCol(ve,I4);if(mCov<.01){mCol=vc;mEm=ve;mCov=cv;mIn=-min(d,kd-kr);}else{mCol=mix(mCol,vc,cv);mEm=mix(mEm,ve,cv);mCov=max(mCov,cv);}
  }
  if(kind<3.5&&!isD)light+=f.I*.03*exp(-max(ds,0.)/10.)*Gl*cm;
  if(on&&kind<3.5){
   float3 eA=float3(0.);
   if(abs(act-52.)<.5){float tc=.28*H4.x;float t2=at-tc;if(t2>0.){float Rr=t2*240.*(.4+.6*Rc);float dI=circ?length(PX-c):max(ds,0.)+min(hs.x,hs.y);float ra=1.6*St*exp(-t2/.35)*H4.y;
     float bp=(dI-Rr*(circ?.55*rad/19.5:1.))/4.;float crest=exp(-bp*bp);float2 nd=normalize(PX-c+.001);dspF+=nd*(-2.*bp*crest)*ra*.8*cm*step(0.,ds);}}
   else if(abs(act-53.)<.5){
    float env=glstep(0.,.05,at)*exp(-max(at-.3,0.)/.22);float hy=circ?c.y-rad*.86:c.y-hs.y+(kind<.5?2.2:.9)+bH;float2 ec=float2(c.x,hy);float dI=length((PX-ec)*float2(1.,1.4));
    float Lh=(circ?rad:hs.x)*1.2*(.6+.4*H4.y);float big=clamp((circ?rad:hs.y)/20.,.55,1.2);float hw=circ?rad:hs.x;float ctn=(1.-glstep(-1.,3.,ds))*(1.-glstep(hw*.75,hw+3.,abs(PX.x-ec.x)));
    float cb=1.+1.8*exp(-glpow((at-.17)/.08,2.));eA+=(imE(.97)*exp(-dI/(1.6*H4.y*big))*2.4*cb*env*St+imE(.7)*exp(-dI/(4.5*H4.y*big))*.6*env*St)*(1.-glstep(-1.,3.,ds));
    eA+=(imE(.88)*exp(-glpow((PX.y-hy)/(.45+.25*big),2.))*exp(-abs(PX.x-ec.x)/Lh)*1.9*env*St+imE(.5)*exp(-glpow((PX.y-hy)/(1.8*big),2.))*exp(-abs(PX.x-ec.x)/(Lh*.7))*.45*env*St)*ctn;
    light+=env*.12*Gl*exp(-max(ds,0.)/6.)*cm;}
   else if(abs(act-54.)<.5){
    if(!circ){float env=f.jet;float gBc=min(f.gB,bH*.75);float hy=c.y+hs.y-(kind<.5?2.2:.9)-bH+gBc*.5-.32-bH*.22;float xs=sd>0.?R.x+(kind<.5?5.:3.):R.x+R.z-(kind<.5?5.:3.);float al=(PX.x-xs)*sd;float pp=PX.y-hy;
     float L=(R.z-(kind<.5?14.:9.))*min(.1+.75*H4.y,1.)*(1.-exp(-at/.08));float u=clamp(al/max(L,1.),0.,1.);float nd=floor(H4.x+.5)+1.;
     float w=max(gBc*.5,.5)*(.45+.75*sqrt(u))*(1.-.55*glstep(.65,1.,u))*(.85+.3*H4.y)*2.3;
     bool pc=kind>2.5&&R.w>50.;if(pc){hy=c.y+hs.y-5.6;pp=PX.y-hy;L=(R.z-8.)*min(.3+.65*H4.y,1.)*(1.-exp(-at/.08));u=clamp(al/max(L,1.),0.,1.);w=1.9*(.4+.8*sqrt(u))*(1.-.55*glstep(.65,1.,u))*(.85+.3*H4.y);}
     float mask=glstep(-.5,1.5,al)*(1.-glstep(L*.8,L,al));float body=exp(-glpow(pp/w,2.))*mask;float core=exp(-glpow(pp/(w*.32),2.))*mask*glpow(1.-u,1.6);
     float dia=glpow(abs(cos(u*PI*nd+.4)),14.)*exp(-glpow(pp/(w*.55),2.))*mask*(1.-.6*u)*step(.06,u);
     eA+=(imE(.3+.08*(1.-u))*body*1.5*(1.-.5*u)+imE(.72+.25*(1.-u))*core*1.7+imE(.85)*dia*2.6)*env*St*(.5+.5*H4.y)*(pc?1.6:1.);haze=max(haze,body*env*.5);
     if(pc)eA+=imE(.9)*exp(-dot(float2(al-1.,pp),float2(al-1.,pp))/2.2)*env*St*1.8+imE(.4)*exp(-abs(pp)/2.5)*mask*(1.-u)*env*St*.25;
     float2 nq=float2(al-1.2,pp);float nb=sdRR(nq,float2(0.),float2(1.8,max(gBc*.5,.6)+.5-nq.x*.12),.6);float ncov=clamp(.5-nb*ka,0.,1.)*step(.3,env)*glstep(.3,.6,env);
     float rim=exp(-abs(nb)/.35);mCol=mix(mCol,imMetal(normalize(float3(0.,-nq.y*.5,1.)),0.)*1.4+float3(.25)*rim*o1.w,ncov);mEm=mix(mEm,imE(.62)*exp(-glpow(pp/(max(gBc*.5,.6)*.6),2.))*glstep(1.,3.,al)*env*1.1,ncov);}}
   else if(abs(act-55.)<.5){
    float fly=clamp(at/.32,0.,1.);float e2=1.-glpow(1.-fly,3.);float lk=at-.32;float bite=lk>0.?-.7*exp(-lk/.05)*sin(min(lk/.05,3.14)):0.;
    float np=floor(H4.y+.5);float vis=glstep(0.,.06,at)*(1.-glstep(1.05+.2*np,1.35+.2*np,at));
    float flash=0.;for(int j=0;j<3;j++){if(float(j)>=np)break;float lj=lk-float(j)*.22;if(lj>0.)flash+=exp(-lj/.09);}float wh=lk>0.?exp(-lk/.035)+exp(-max(lk-.1,0.)/.035)*step(.1,lk):0.;
    float th=(kind<.5?2.6:1.9)*(.55+.45*H4.x);float off=(1.-e2)*(kind<.5?7.:4.)+bite;float d;float2 gn;float al;
    if(!circ){float2 q=PX-c;float bzw=kind<.5?2.2:.9;float ins=bzw+.5;float2 hi=hs-float2(ins);float ri=max(A.x-ins,1.);
     float2 sq2=sign(q);float2 qq=q-sq2*off*.7;float dO=sdRR(qq,float2(0.),hi,ri);float band=abs(dO+th*.5)-th*.5;
     float La=min(min(hs.x,hs.y)*.6,ri+5.)*(.35+.65*H4.x);float2 aq=abs(qq);float corner=max(hi.x-La-aq.x,hi.y-La-aq.y);
     d=max(band,corner);gn=-imGr(qq,float2(0.),hi,ri);al=aq.x+aq.y;
     float ed=-(dO+th); d-=.0;
     float ccv=clamp(.5-d*ka,0.,1.)*vis;float inner=exp(-max(-(dO+th),0.)/.45)*step(-(dO+th),1.5);
     float3 Nc=normalize(float3(-gn*clamp((dO+th*.5)/(th*.5),-1.,1.)*.9,1.));float3 ccol=imGold(Nc,al*3.,dO*2.,0.)*2.1+imE(.5)*.06;
     mCol=mix(mCol,ccol,ccv);mEm=mix(mEm,fxCol(imE(.38+.4*min(flash,1.))*(exp(-max(-(dO+th),0.)/.5)*(.35+2.2*flash))*St,I4)+imE(.97)*wh*1.6*St,ccv*glstep(-.4,.3,-(dO+th*.5)));mCov=max(mCov,ccv);
     {float2 tp=hi-float2(ri*.3+3.);float tk=exp(-length(abs(q)-tp)/.7)*step(0.,lk)*glstep(0.,.04,lk)*vis;mEm+=fxCol(imE(.6)*tk*2.2*St,I4)*(1.-ccv);}
     mCol*=1.-.45*exp(-max(d,0.)/1.)*vis*(1.-ccv)*step(dO,0.);
     mEm+=fxCol(imE(.4)*exp(-max(-(dO+th),0.)/2.2)*step(dO+th,0.)*step(corner,2.)*flash*.9*St,I4)*(1.-.85*imLb)*(1.-ccv);}
    else{float2 q=PX-c;float r=length(q);float an=glatan(q.y,q.x)+(1.-e2)*.7;float ak=glmod(an+PI*.25,PI*.5)-PI*.25;float La=min(rad*.6,10.)*(.35+.65*H4.x);
     float rr=mix(rad+2.+th*.5+(1.-e2)*5.,rad*.94-th*.5,lk>0.?glstep(0.,.05,lk):0.)+bite*.5;float band=abs(r-rr)-th*.5;d=max(band,abs(ak)*r-La*.5);
     float ccv=clamp(.5-d*ka,0.,1.)*vis;float3 Nc=normalize(float3(q/max(r,1.)*clamp((r-rr)/(th*.5),-1.,1.)*.9,1.));float3 ccol=imGold(Nc,an*20.,r,0.)*2.1+imE(.5)*.06;
     float ie=exp(-max(r-(rr-th*.5),0.)/.5);
     mCol=mix(mCol,ccol,ccv);mEm=mix(mEm,fxCol(imE(.38+.4*min(flash,1.))*ie*(.35+2.2*flash)*St,I4)+imE(.97)*wh*1.6*St,ccv);mCov=max(mCov,ccv);
     mCol*=1.-.45*exp(-max(d,0.)/1.)*vis*(1.-ccv)*step(r,rad);
     mEm+=fxCol(imE(.4)*exp(-max(rr-th*.5-r,0.)/2.)*step(r,rr)*step(abs(ak)*r,La*.6)*flash*.9*St,I4)*(1.-.85*imLb)*(1.-ccv);}}
   else if(abs(act-60.)<.5&&!circ){
    float v=glstep(0.,.25,at)*(1.-glstep(1.,1.5,at));float above=c.y+hs.y*.3-PX.y;float wv=exp(-max(ds,0.)/5.)*step(-hs.y*.6,above)*(1.-glstep(0.,mg,ds));
    haze=max(haze,v*wv*.8*H4.y*(.3+.7*min(G4.w,2.))*(1.-imLb));}
   if(abs(act-54.)<.5){float jl=dot(eA,float3(.2126,.7152,.0722));eA*=1./(1.+jl*.35);}
   addE+=fxCol(eA*cm*(.25+.75*Gl)*(1.-(abs(act-54.)<.5?.3:.9)*imLb),I4);
  }
 }
 float3 sCol=float3(0.),sEm=float3(0.);float sCov=0.;
 float dI=abs(ptr.z),dDir=ptr.z>=0.?1.:-1.;
 if(abs(px.y-sy)<40.&&px.x>x0-30.&&px.x<x1+30.){
  float dy=px.y-sy;float hx=tr.x+(tr.y-tr.x)*(1.-glpow(1.-clamp(tr.z/.5,0.,1.),3.));float act=tr.w*(1.-glstep(.35,.75,tr.z));float fx=o6.w;float spd=clamp(abs(kn.y)/220.,0.,1.);float drg=max(dI,spd*.8);
  float inside=step(x0-2.,px.x)*step(px.x,x1+2.);float RH=8.4;float railD=sdRR(px,float2((x0+x1)*.5,sy),float2(sk.z*.5+2.,RH),3.5);sCov=clamp(.5-railD*ka,0.,1.);
  float pl=glstep(pX+1.5,pX-1.5,px.x);float chg=o5.y<.5?pl:pl*exp(-max(pX-px.x,0.)/140.);
  float pulse=glpow(.5+.5*sin((px.x-tm*36.*o3.z)/11.),8.);
  float top=step(dy,0.);float P=22.;float off=top>.5?0.:P*.5;float pi=floor((px.x-x0+off)/P);float pxl=glmod(px.x-x0+off,P);float pc=x0-off+(pi+.5)*P;
  float lift=0.,part=0.;
  if(abs(fx-73.)<.5){float wv=dI*exp(-glpow((pc-pX)/(20.+14.*sq.w*2.),2.));float lw=sq.y>=0.?exp(-glpow((pc-pX-(sq.y*160.)*sign(pc-pX))/18.,2.))*glstep(0.,.05,sq.y)*(1.-glstep(.3,.55,sq.y)):0.;float wt=dI*step(pc,pX)*exp(-(pX-pc)/220.)*glpow(.5+.5*sin((pc-pX)*.09+tm*9.),3.)*.7;lift=max(max(wv,lw),wt)*(.6+.4*sq.w*2.)*min(sq.z,1.5);}
  if(abs(fx-71.)<.5){float al=(pX-pc)*dDir;part=dI*glstep(-6.,6.,al)*exp(-max(al,0.)/(60.+120.*spd))*min(sq.z,1.5);
   if(sq.y>=0.)part=max(part,exp(-glpow((abs(pc-pX)-sq.y*170.)/16.,2.))*(1.-glstep(.15,.5,sq.y))*glstep(0.,.04,sq.y)*min(sq.z,1.5));}
  float ady=abs(dy)-part*1.3;float ex=min(pxl,P-pxl)-.45-part*.8;float th73=min(lift,1.3);float ey=lift>0.?(RH-3.)*.5*cos(th73)-abs(ady-(2.2+RH)*.5)-.15:min(ady-2.6,RH-.4-ady);float e=min(ex,ey);
  float plt=step(0.,e);float cw=2.5;float inC=1.-glstep(cw-.3,cw+.3,abs(dy));
  float b=clamp(1.-e/1.1,0.,1.);b*=b;float2 bn=ex<ey?float2(pxl<P*.5?-1.:1.,0.):float2(0.,(ady-2.6<RH-.4-ady)?-sign(dy):sign(dy));
  float vb=dy/RH;float3 N=normalize(float3(bn*b*1.6+float2(0.,vb*.5),1.));
  float3 lq=imLacq(float2(px.x+pi*31.,px.y),px,N,pi+top*40.,0.,0.,0.);lq*=.35+.65*glstep(pX+6.,pX-40.,px.x);
  lq=mix(lq,float3(.6,.58,.54)*(.6+.4*(dy<0.?1.:.3)),imWear(px*1.3+pi,b*.9)*.6);lq+=float3(1.)*.13*exp(-e/.28)*max(dot(bn,normalize(IML.xy)),0.)*o1.w;
  float outer=glstep(RH-1.4,RH-.8,abs(dy));float3 gd=imGold(normalize(float3(0.,sign(dy)*.8,1.)),px.x,abs(dy),0.);
  if(lift>0.){float sn=sin(th73);lq*=1.+1.5*sn;lq+=float3(1.,.6,.55)*glpow(sn,3.)*.3*o1.w;}float3 cav=imGun(.3)*(1.-.6*min(lift,1.));float3 rc=mix(cav,lq,plt);rc=mix(rc,gd,outer);
  float lip=(1.-glstep(0.,.5,abs(abs(dy)-cw-.2)))*(1.-inC);rc=mix(rc,float3(.01,.014,.022),inC);rc+=float3(.14,.15,.17)*lip*(dy<0.?1.:.4)*o1.w;
  float E=chg*(.45+.3*pulse+.2*exp(-(pX-px.x)/80.))*(o4.y>0.?1.:.6)*(.5+.5*o3.x);
  float sg=trHeat(px.x)*sq.z;float pk=exp(-glpow((px.x-hx)/(14.+18.*sq.w*2.),2.))*act*sq.z*(abs(fx-70.)<.5?1.6:.7);
  E=max(E,max(sg*1.3,pk*2.4));E+=(1.-chg)*.035;
  if(abs(fx-70.)<.5){float al=(px.x-pX)*dDir;E+=dI*(exp(-max(al,0.)/(10.+30.*spd))*step(-2.,al)*1.6+chg*(.5+.9*glpow(.5+.5*sin((px.x*dDir-tm*260.)/10.),6.)))*min(sq.z,1.5)*(.6+.4*sq.w*2.);}
  float rowM=glstep(2.4,2.9,ady)*(1.-glstep((2.2+RH)*.5-.5,(2.2+RH)*.5,ady))*glstep(-.2,.3,ex);float seamI=(chg*(.22+.3*pulse)*imSK+(1.-chg)*.02)*(o4.y>0.?1.:.5)+lift*1.6*rowM+part*1.3;
  float3 seamE=imE(.27+.04*min(seamI,2.))*(seamI/(1.+.35*seamI))*1.5*(1.-plt)*(1.-inC)*(1.-outer)+imE(.35+.2*seamI)*seamI*b*plt*.5;
  float core=exp(-dy*dy/.8);sEm=seamE+(imE(.38+.4*min(E,1.4))*core*1.3+imE(.34)*inC*.45)*E*inside;
  sCol=rc;
  float hr=abs(fx-70.)<.5?2.+5.*sq.w*2.:5.;addE+=imE(.5)*exp(-length(px-float2(hx,sy))/hr)*act*.9*(abs(fx-70.)<.5?1.4:.5)*(.5+.5*sq2.x)+imE(.3)*exp(-length((px-float2(hx,sy))*float2(.5,1.))/(4.+9.*sq2.x))*(act+dI*.6)*.5*sq2.x*sq.z;
  light+=(sg*.2+pk*.3)*exp(-abs(dy)/12.)*(.3+.7*sq2.x)+chg*.03*exp(-abs(dy)/12.);
  if(abs(fx-71.)<.5&&rm<.5){float al=(pX-px.x)*dDir;float L=(30.+120.*max(spd,dI*.4))*(.6+.8*sq.w*2.);float u=clamp(al/L,0.,1.);float wk=dI*exp(-glpow(dy/(.9+1.8*u),2.))*glstep(-2.,4.,al)*(1.-glstep(L*.6,L,al));
   addE+=imE(.88-.35*u)*wk*1.4*(1.-u)*min(sq.z,1.6);haze=max(haze,wk*.7);}
  float2 q=px-float2(kn.x,sy);float r=length(q);float R0=8.5+2.*kn.z;float kc=clamp(R0+.5-r,0.,1.);
  float kI=.72+.1*sin(tm*1.7)+.55*drg+.3*kn.z+.4*act;float3 kcol,kem=float3(0.);float ny=q.y/R0;float3 Nk=normalize(float3(q/R0*.8*glstep(R0-2.5,R0,r),1.));
  if(o5.x<.5){float rimG=glstep(R0-1.6,R0-1.,r);kcol=mix(float3(.17,.18,.2)*(.5+.6*(-ny)),imGold(Nk,glatan(q.y,q.x)*R0,r,0.),rimG);
   float rings=0.;for(int j=0;j<3;j++){float rj=2.4+float(j)*1.7;rings+=1.-glstep(.18,.45,abs(r-rj));}kcol=mix(kcol,float3(.02,.025,.035),rings*.8*(1.-rimG));
   float cr=exp(-r/1.7);kem=imE(.4+.35*min(kI,1.3))*rings*(1.-rimG)*kI*.7+imE(.55+.35*min(kI,1.3))*cr*kI*1.4;}
  else{float rimG=glstep(R0-1.4,R0-.8,r);kcol=mix(float3(.16,.17,.19)*(.5+.6*(-ny)),imGold(Nk,glatan(q.y,q.x)*R0,r,0.),rimG);float a=glatan(q.y,q.x)-tm*.6*o3.z-kn.w*.2;float cs=TAU/8.;float am=glmod(a,cs)-cs*.5;
   float coil=(1.-glstep(.5,.9,abs(r-5.2)-0.))*(1.-glstep(cs*.36*5.2,cs*.42*5.2,abs(am)*r));kcol=mix(kcol,mix(o2.rgb,float3(.7,.36,.17),.5)*.45,coil);float gap=(1.-glstep(.5,.9,abs(r-5.2)))*(1.-coil);
   kem=imE(.4+.3*kI)*gap*kI*1.2+imE(.5+.3*min(kI,1.2))*exp(-r/1.9)*kI*1.1+imE(.45)*(1.-glstep(.2,.5,abs(r-3.4)))*kI*.6;}
  kcol+=float3(.7)*glpow(max(0.,1.-length(q-float2(-2.5,-3.))/2.6),3.)*.25*o1.w;
  sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
  if(abs(fx-72.)<.5&&rm<.5){float land=sq.y>=0.?1.-glstep(.45,.75,sq.y):0.;float vis=max(dI,land)*min(sq.z,1.5);
   float cl=sq.y>=0.?glstep(0.,.16,sq.y):dI*.35;float rad=R0+2.+4.5*(1.-cl)*(.6+.4*sq.w*2.);float fl=sq.y>=0.?exp(-max(sq.y-.16,0.)/.09)*glstep(.1,.16,sq.y):0.;
   float a=glatan(q.y,q.x)+(1.-cl)*.5;float am=glmod(a,PI*.5)-PI*.25;float arc=(1.-glstep(.35,.85,abs(r-rad)))*(1.-glstep(.36,.46,abs(am)));
   float tip=(1.-glstep(.3,.7,abs(abs(am)-.41)*r))*(1.-glstep(0.,1.6,rad-r))*step(r,rad+.5);
   float tk=0.;for(int k=0;k<3;k++){float xo=R0+5.+float(k)*5.5;float dx=abs(abs(px.x-pX)-xo);tk+=(1.-glstep(.3,.65,dx))*step(3.,abs(dy))*step(abs(dy),6.5-float(k))*(1.-.25*float(k));}
   addE+=(imE(.6+.3*fl)*(arc+tip*.8)*(1.1+2.*fl)+imE(.7)*tk*1.2*(.5+.5*cl))*vis;}
  addE+=imE(.5+.2*drg)*exp(-max(r-R0,0.)/(3.+4.*drg))*(1.-kc)*(.1+.45*drg+.4*act)*o3.x*(1.-step(12.,abs(dy)));
  light+=drg*.15*exp(-r/24.);
  if(sq.y>=0.&&rm<.5){float at=sq.y;
   if(abs(sq.x-70.)<.5){float run=at*320.;addE+=imE(.9)*exp(-r/4.)*exp(-at/.12)*1.4*sq.z;sEm+=imE(.75)*exp(-glpow((abs(q.x)-run)/6.,2.))*exp(-at/.3)*core*2.2*sq.z*inside;}
   if(abs(sq.x-71.)<.5){
    float bl=exp(-length(q*float2(1.,2.2))/(7.+14.*sq.w*2.))*(exp(-at/.1)*1.8+exp(-at/.4)*.5)*sq.z;addE+=imE(.85)*bl*(1.-step(12.,abs(dy)));
    sEm+=imGap(exp(-at/.3)*1.6*sq.z)*exp(-abs(q.x)/24.)*(1.-plt)*(1.-inC)*(1.-outer);}
   if(abs(sq.x-73.)<.5)sEm+=imE(.7)*exp(-glpow(dy/2.,2.))*exp(-abs(q.x)/30.)*exp(-max(at-.3,0.)/.12)*step(.28,at)*1.2*sq.z;}
 }
 /* the film is not here: col is light already multiplied by its cover A */
 float3 col=LC.rgb*light*.065;float A=clamp(shadow*.55,0.,1.);
 if(mCov>0.){float3 bc=mCol*(1.+LC.rgb*light*.25)+mEm;col=mix(col,bc,mCov);A=mix(A,1.,mCov);}
 if(sCov>0.){col=mix(col,sCol,sCov);A=mix(A,1.,sCov);}col+=sEm*sCov+addE;
 if(imLC>.001){float3 lc=max(col,0.);float Lr=dot(lc*lc,float3(.2126,.7152,.0722));float cap=.14;if(Lr>cap)col=mix(col,lc*sqrt(cap/Lr),imLC);}
 if(imLS>.001){float3 W=float3(.2126,.7152,.0722);float3 lc=max(col,0.);float Lr=dot(lc*lc,W);float k0=.05,cp=.16;if(Lr>k0){float Ln=k0+(Lr-k0)*(cp-k0)/((cp-k0)+(Lr-k0));float sc=sqrt(Ln/Lr);float3 cc=lc*sc;
  float mx=max(cc.r,max(cc.g,cc.b)),mn=min(cc.r,min(cc.g,cc.b));float sat=(mx-mn)/max(mx,1e-4);float hL=max(dot(imLH*imLH,W),1e-5);float3 hc=imLH*sqrt(Ln/hL);
  cc=mix(cc,hc,(1.-glstep(.35,.85,sat))*glstep(0.,.25,1.-sc));col=mix(col,cc,imLS);}}
 col+=(h21(px+fract(tm*7.))-.5)/180.*min(1.,A+dot(col,float3(1.)));
 col=clamp(col,0.,1.);
 col=col*(1.-fr.a)+fr.rgb;A=A*(1.-fr.a)+fr.a;
 return float4(clamp(col,0.,1.),clamp(A,0.,1.));
}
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
"""#
}
