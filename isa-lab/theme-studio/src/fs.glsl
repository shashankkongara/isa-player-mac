precision highp float;
uniform vec2 res;uniform float k;uniform float tm;uniform float gm;uniform float rm;
uniform sampler2D film;uniform sampler2D filmB;
uniform vec4 bR[16];uniform vec4 bA[16];uniform vec4 bB[16];uniform vec4 bC[16];uniform vec4 bD[16];
uniform vec4 sk;uniform vec4 kn;uniform vec4 tr;uniform vec4 ptr;uniform vec4 bE[16];uniform vec4 bF[16];uniform vec4 bG[16];uniform vec4 bH[16];uniform vec4 bI[16];
uniform vec4 o1;uniform vec4 o2;uniform vec4 o3;uniform vec4 o4;uniform vec4 o5;uniform vec4 o6;
uniform vec4 cR[4];uniform vec4 cP[4];uniform vec4 pe;uniform vec4 pw;uniform vec4 LC;uniform mat3 GM;
uniform vec4 sq;uniform vec4 sq2;uniform vec4 vq;uniform vec4 vq2;
const float PI=3.14159265;const float TAU=6.2831853;
float h21(vec2 p){vec3 p3=fract(vec3(p.xyx)*.1031);p3+=dot(p3,p3.yzx+33.33);return fract((p3.x+p3.y)*p3.z);}
vec2 h22(vec2 p){vec3 p3=fract(vec3(p.xyx)*vec3(.1031,.1030,.0973));p3+=dot(p3,p3.yzx+33.33);return fract((p3.xx+p3.yz)*p3.zy);}
float n2(vec2 p){vec2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);return mix(mix(h21(i),h21(i+vec2(1,0)),f.x),mix(h21(i+vec2(0,1)),h21(i+vec2(1,1)),f.x),f.y);}
const mat2 RT=mat2(.8,.6,-.6,.8);
float fbm(vec2 p){float v=0.,a=.5;for(int i=0;i<5;i++){v+=a*n2(p);p=RT*p*2.02+vec2(1.7,9.2);a*=.5;}return v/.97;}
float fbm3(vec2 p){float v=0.,a=.5;for(int i=0;i<3;i++){v+=a*n2(p);p=RT*p*2.03+vec2(3.1,1.7);a*=.5;}return v/.875;}
vec2 vor(vec2 p){vec2 i=floor(p),f=fract(p);float d1=8.,d2=8.;for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){vec2 g=vec2(float(x),float(y));vec2 o=h22(i+g);float d=length(g+o-f);if(d<d1){d2=d1;d1=d;}else if(d<d2)d2=d;}return vec2(d1,d2);}
float sdRR(vec2 p,vec2 c,vec2 hs,float r){vec2 q=abs(p-c)-hs+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
float sdSeg(vec2 p,vec2 a,vec2 b){vec2 pa=p-a,ba=b-a;float h=clamp(dot(pa,ba)/dot(ba,ba),0.,1.);return length(pa-ba*h);}
/* emission ramp: per-channel radiance tone-mapped with 1-exp(-E): red saturates first, then green, then blue (blackbody walk) */
vec3 bbP(float T,vec3 e,vec3 w,float s){T=max(T,0.);return 1.-exp(-s*w*pow(vec3(T)+1e-6,e));}
vec3 bbF(float T){return bbP(T,pe.xyz,pw.xyz,pe.w);}
/* per-control colour: re-tone an effect's emission to the control's own colour, keeping its brightness */
vec3 fxCol(vec3 de,vec4 I){if(I.w<.5)return de;float L=max(max(de.r,de.g),de.b);if(L<=1e-4)return de;float T=sqrt(-log(1.-min(L,.985))/7.);return bbP(T,I.xyz,vec3(1.),7.)*max(1.,L/.985);}
/* arc ignition with no wrap seam: an arc centred on a point that travels from a0 in direction dir, half-width growing with sw, edges feathered ~25 deg */
float arcCov(float th,float a0,float sw,float dir){if(sw>.995)return 1.;float cen=a0+dir*sw*PI;float hw=sw*PI;float ad=abs(mod(th-cen+PI,TAU)-PI);return smoothstep(hw+.42,hw-.08,ad);}
float perim(vec2 p,vec2 c,vec2 hs){vec2 q=p-c;float W=hs.x*2.,H=hs.y*2.;float dt=abs(q.y+hs.y),db=abs(q.y-hs.y),dl=abs(q.x+hs.x),dr=abs(q.x-hs.x);float m=min(min(dt,db),min(dl,dr));
 if(m==dt)return clamp(q.x+hs.x,0.,W);if(m==dr)return W+clamp(q.y+hs.y,0.,H);if(m==db)return W+H+clamp(hs.x-q.x,0.,W);return 2.*W+H+clamp(hs.y-q.y,0.,H);}
float fuelRect(vec2 p,vec2 c,vec2 hs,float r,float Ls,float Lu,float d){float dx=abs(p.x-c.x),top=c.y-hs.y,yt,o=0.;
 if(dx<hs.x-r)yt=top;else if(dx<hs.x){float e=dx-(hs.x-r);yt=top+r-sqrt(max(r*r-e*e,0.));}else{o=dx-hs.x;yt=top+r;}
 float h=yt-p.y;if(h>0.)return clamp(1.-o/Ls,0.,1.)*(1.-pow(clamp(h/Lu,0.,1.),1.5));
 if(d>0.)return clamp(1.-d/Ls,0.,1.)*smoothstep(c.y+hs.y*.3,c.y-hs.y*.5,p.y);
 return smoothstep(-5.,0.,d)*smoothstep(c.y,c.y-hs.y*.7,p.y);}
float fuelCirc(vec2 p,vec2 c,float R,float Ls,float Lu,float inner,out float ang){vec2 q=p-c;float d=length(q)-R;float f;
 if(abs(q.x)<R){float yt=-sqrt(R*R-q.x*q.x);float h=yt-q.y;if(h>0.){f=1.-pow(clamp(h/Lu,0.,1.),1.5);ang=atan(yt,q.x);}else{f=d>0.?clamp(1.-d/Ls,0.,1.):smoothstep(-inner,0.,d);ang=atan(q.y,q.x);}}
 else{float o=abs(q.x)-R;f=clamp(1.-o/Ls,0.,1.)*(q.y<0.?1.-pow(clamp(-q.y/Lu,0.,1.),1.5):clamp(1.-d/Ls,0.,1.));ang=atan(q.y,q.x);}
 return f*mix(.3,1.,smoothstep(R*.5,-R*.3,q.y));}
float fz(float a){return smoothstep(0.,.14,a);}
/* procedural rune glyph in a ~4x6 px cell, strokes picked from a hash */
float runeD(vec2 p,float id){float d=9.;float h=h21(vec2(id,7.1)),g=h21(vec2(id,3.3)),e=h21(vec2(id,9.7));
 if(h>.25)d=min(d,sdSeg(p,vec2(0.,-2.6),vec2(0.,2.6)));else d=min(d,min(sdSeg(p,vec2(0.,-2.6),vec2(1.5,0.)),sdSeg(p,vec2(1.5,0.),vec2(0.,2.6))));
 if(g<.33)d=min(d,sdSeg(p,vec2(0.,-1.),vec2(1.6,-2.6)));else if(g<.66)d=min(d,sdSeg(p,vec2(0.,-.4),vec2(-1.6,-2.2)));else d=min(d,sdSeg(p,vec2(-1.5,-1.),vec2(1.5,-1.)));
 if(e<.4)d=min(d,sdSeg(p,vec2(0.,.8),vec2(1.6,2.4)));else if(e<.75)d=min(d,sdSeg(p,vec2(0.,1.2),vec2(-1.5,2.6)));
 return d;}
/* trail: time the travelling head passes x (head eases out over .5 s); returns cooling heat 0..1 */
float trHeat(float x){if(tr.w<.5)return 0.;float L=tr.y-tr.x;if(abs(L)<1.)return 0.;float u=(x-tr.x)/L;if(u<-.01||u>1.01)return 0.;u=clamp(u,0.,1.);
 float tp=.5*(1.-pow(1.-u,1./3.));float since=tr.z-tp;if(since<0.)return 0.;float tau=.42+.3*h21(vec2(floor(x/12.),5.));return smoothstep(0.,.04,since)*exp(-since/tau)*(.38+.62*pow(u,.8))*smoothstep(0.,.12,u);}
vec3 soulF(float T){T=max(T,0.);return 1.-exp(-6.5*vec3(pow(T,3.4)*.85,pow(T,2.3),pow(T,1.5)*1.1));}
vec3 grE(float T){return (o1.x>1.5&&o1.x<2.5)?soulF(T*.95):bbF(T);}
float eo3(float x){x=clamp(x,0.,1.);return 1.-pow(1.-x,3.);}
/* Ghost Rider press actions other than Ignite, applied to any control surface.
   wd/wp: distance to and pass fraction along the lash welt; bm/bpz: skid band mask and pass fraction; rimD: distance to the brand rim;
   inm: inner face mask; dist/md: distance from the press origin and its max; sd2: depth inside the surface; sid: coordinate along the surface */
void grAct(float act,float at,vec2 p,float wd,float wp,float bm,float bpz,float rimD,float inm,float dist,float md,float sd2,float sid,float seed,vec4 P,inout vec3 col,inout vec3 em,inout float cov){
 if(at<0.)return;
 if(act<1.5){float since=at-wp*.13/P.y;float ht=since>0.?smoothstep(0.,.02,since)*exp(-since/.7)*P.x:0.;
  float lk=floor(sid/6.5);float lx=sid-(lk+.5)*6.5;float ld=mod(lk,2.)<.5?abs(length(vec2(lx/3.3,wd/1.9))-1.)*1.9-.55:max(abs(lx)-3.6,abs(wd)-.55);
  float imp=(1.-smoothstep(-.2,.6,ld))*.16;float wn=.75+.5*n2(vec2(sid/5.,seed));float band=exp(-pow(wd/(2.+.8*wn),2.))*wn;
  float on=step(0.,since);col*=1.-(.45*band+.2*imp)*on*exp(-max(at-1.,0.)/3.);
  em+=bbF(.42+.32*ht)*(band*.9+imp)*ht*1.6+bbF(.34)*band*on*.45*exp(-at/1.6);}
 else if(act<2.5){float ring=exp(-pow((dist-md*P.z*eo3(at/.5))/3.2,2.))*exp(-at/.36);float spot=exp(-dist/6.)*(exp(-at/.15)*.7+.3*exp(-at/.5));
  float sc=exp(-dist/(md*.2*P.z))*min(at*10.,1.)*P.x;col*=1.-.45*sc*exp(-at/3.);
  float cr=1.-smoothstep(.02,.08,vor(p/3.6+seed).y-vor(p/3.6+seed).x);
  em+=bbF(.5)*ring*.7*exp(-dist/(md*.5))+bbF(.95)*spot*1.6+bbF(.44)*sc*sc*cr*exp(-at/1.2)*1.4+bbF(.38)*sc*exp(-at/.9)*.3;}
 else if(act<3.5){float Tb=at<.06?at/.06:exp(-(at-.06)/1.25);float irr=.55+.6*fbm3(p/4.+seed);float rim=exp(-pow(rimD/(.7+.5*irr),2.))*irr;
  col*=1.-.38*inm*min(at*8.,1.)*exp(-at/6.);col*=1.-.3*exp(-pow(rimD/1.6,2.))*min(at*8.,1.)*exp(-at/6.);
  em+=bbF(.28+.5*Tb*irr)*rim*Tb*1.5+bbF(.3)*exp(-rimD/2.4)*Tb*.3;}
 else if(act<4.5){float s=clamp(bpz,0.,1.);float ok=step(0.,bpz)*step(bpz,1.);
  /* tyre-skid: a feathered rubber smear scorched into the face, thick at the head and thin at the tail, led by a small soft hot oval */
  float hT=.38/P.y;float hp=at<hT?1.-pow(1.-at/hT,2.):1.;float ds=s-hp;float tap=clamp(1.+ds/.85,0.,1.);
  float eN=n2(vec2(sid/6.,seed))-.5,eF=fbm3(vec2(sid/2.6,seed+3.))-.5;
  float smc=P.w>1.?(P.w>100.?1.6:clamp(80./P.w,1.,1.7)):1.;float wdN=wd+eN*2.6+eF*1.6;float th=(.9+2.5*tap*tap)*P.x*smc;
  float m=1.-smoothstep(th*.45,th+1.2,abs(wdN-.6*eN));
  m*=.55+.45*smoothstep(.25,.62,fbm3(vec2(sid/4.5,wd/1.6)+seed));if(P.w>100.)m*=.72+.28*smoothstep(.3,.6,abs(fract(sid/3.4+wd*.22)-.5)*2.);
  float lead=1.-smoothstep(-.04,.012,ds+eF*.03);m*=lead*ok*smoothstep(0.,.12,s+eF*.05);
  float laid=m*(1.-smoothstep(1.8,2.8,at));
  col=mix(col,vec3(.008,.006,.006),laid*.88);
  float since=max(-ds,0.)*.42+max(at-hT,0.)*step(.999,hp);float ht=exp(-since/(.38*smc*smc));
  float W=max(md*1.25,30.);float ov=exp(-(pow(ds*W/(3.8*smc),2.)+pow((wd+eN)/(2.2*smc),2.)))*step(at,.5)*smoothstep(0.,.02,at);float cf=smoothstep(0.,8.,rimD+3.)*smoothstep(0.,8.,min(s,1.-s)*W+2.);ov*=cf;
  col=mix(col,vec3(.03,.028,.027),m*(1.-laid)*.6*step(1.2,smc));em+=bbF(.26+.42*ht)*m*ht*(1.2+.5*(smc-1.))+bbF(.88)*ov*1.15+bbF(.5)*exp(-(pow(ds*W/9.,2.)+pow(wd/4.5,2.)))*step(at,.5)*.25*cf+bbF(.3)*m*(1.-smoothstep(.6,1.,m))*.18*exp(-max(at-1.,0.)/1.2);}
 else if(act<5.5){float env=smoothstep(0.,.15,at)*exp(-max(at-.7,0.)/.7);em+=bbF(.42+.2*env)*exp(-sd2/1.8)*env*.8+bbF(.3)*inm*env*.12;}
 else{float a2=at<1.2?at:1.2+(at-1.2)*P.y;float f=a2<.8?smoothstep(.02,.65,a2):a2<1.2?1.:1.-smoothstep(1.2,2.05,a2);float asc=P.w>1.?clamp(P.w/90.,.5,1.):1.;
  float cz=smoothstep(4.*asc,13.*asc,sd2)*inm;float nA=.44*fbm3(p/(5.5*asc)+seed)+.2*fbm3(p/(1.7*asc)+seed*2.)+.36*(1.-clamp(dist/(md*P.z),0.,1.))*(1.-cz);float thr=.97-f*.8+.42*cz;
  float gone=smoothstep(thr,thr+.02,nA);float ash=smoothstep(thr-.17,thr,nA)*(1.-gone);float e=exp(-pow((nA-thr)/(.014/asc),2.))*smoothstep(0.,.06,f);
  col=mix(col,vec3(.26,.25,.235)*(.55+.5*n2(p*.9/asc)),ash*.92);em*=1.-gone;em+=(bbF(at<1.2?.52:.58)*e*(1.8+.8*(1.-asc))+bbF(.34)*smoothstep(thr-.08,thr,nA)*(1.-gone)*.5)*(1.-.75*cz);cov*=1.-gone;}
}
float trHeadX(){return tr.x+(tr.y-tr.x)*(1.-pow(1.-clamp(tr.z/.5,0.,1.),3.));}
void main(){
 vec2 px=vec2(gl_FragCoord.x/k,res.y-gl_FragCoord.y/k);bool G=gm<.5;
 vec2 uv0=px/res;
 if(gm>1.5){imMain(px);return;}
 float scr=smoothstep(res.y-360.,res.y-20.,px.y);scr=scr*scr*(3.-2.*scr);float shade=1.-.84*scr;
 vec3 lightCol=LC.rgb;
 float sy=sk.y,x0=sk.x,x1=sk.x+sk.z,pX=sk.w;
 float clipY=smoothstep(sy+6.,sy+16.,px.y);
 float fuel=0.,bfuel=0.,light=0.,haze=0.,fS=1.;vec4 fI=vec4(0.);vec2 shk=vec2(0.);vec3 cTn=vec3(1.);vec3 fc2=vec3(0.);float fd2=0.;vec3 mCol=vec3(0.),mEm=vec3(0.),addE=vec3(0.);float mCov=0.,mIn=0.;float engA=0.;vec3 engE=vec3(0.);
 /* ambient smoke sources: soft columns rising off every control (and the rail, below) */
 float amt=G?o2.w:o4.x;bool smk=amt>.001&&rm<.5;float Hs=G?15.+9.*o2.w:o6.x+6.*o4.x;float srcS=0.,srcH=0.;
 /* heat shockwave: a refraction ripple that runs across the face of the control it was fired on; it bends the control's own surface (grain, edge, rim), nothing is drawn */
 vec2 dsp=vec2(0.);
 if(rm<.5)for(int i=0;i<16;i++){vec4 E=bE[i];if(abs(E.x-12.)>.5||E.y<0.||E.y>1.6)continue;vec4 R=bR[i];vec2 hs=R.zw*.5,c=R.xy+hs;float kind=bB[i].w;bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;
  float ds=circ?length(px-c)-rad:sdRR(px,c,hs,bA[i].x);if(ds>10.)continue;
  vec2 ip=circ?c:R.xy+vec2(bB[i].x,hs.y);float dI=length(px-ip);vec2 nq=(px-ip)/max(dI,1.);float St=bG[i].x,Rc=bG[i].y;float mR=(circ?rad*2.:max(R.z,R.w*1.6))*(.6+.5*Rc);float nr=floor(bH[i].x+.5);
  for(int j=0;j<3;j++){if(float(j)>=nr)break;float tj=E.y-float(j)*.17;if(tj<0.)continue;float Rj=mR*(1.-pow(1.-clamp(tj/.8,0.,1.),2.2));float fade=(1.-smoothstep(.3,.9,tj))*smoothstep(0.,.05,tj);float wv=dI-Rj;float wl=4.+2.*Rc;float prof=wv*exp(-pow(wv/wl,2.))/wl;
   dsp+=nq*prof*5.*min(St,1.6)*fade*(1.-.22*float(j))*(1.-smoothstep(1.,9.,ds));}
  float inS=1.-smoothstep(-1.,4.,ds);float swp=clamp((E.y-.04)/.5,0.,1.);float xs=circ?c.x+rad*(2.*swp-1.):R.x+R.z*swp;float ln=exp(-pow((px.x-xs+3.*sin(px.y*.2+E.y*14.))/5.,2.))*smoothstep(0.,.05,E.y-.04)*(1.-smoothstep(.45,.6,E.y));
  dsp.x+=(px.x-xs)/5.*exp(-pow((px.x-xs)/5.,2.))*4.5*min(St,1.6)*smoothstep(0.,.05,E.y-.04)*(1.-smoothstep(.45,.6,E.y))*inS;
  float wb=smoothstep(.05,.18,E.y)*exp(-max(E.y-.35,0.)/(.25+.4*bH[i].y))*min(St,1.6)*inS;dsp+=vec2(sin(px.y*1.1+E.y*34.+sin(px.x*.21)*2.)*1.7,sin(px.x*.33-E.y*26.)*1.)*wb*(.6+.4*bH[i].y);
  float af2=smoothstep(.03,.2,E.y)*exp(-max(E.y-.45,0.)/.5);dsp+=(vec2(fbm3(px/3.5+vec2(E.y*9.,0.)),fbm3(px/3.5+vec2(4.,E.y*9.)))-.5)*3.4*af2*min(St,1.6)*(1.-smoothstep(-1.,4.,ds));}
 vec2 px0=px;px=px0+dsp;
 vec2 PX=px;
 /* containers (slim pill, labelled panel, capsules): one surface of the theme's material that the controls sit in */
 for(int j=0;j<4;j++){vec4 Q=cR[j];if(Q.z<=0.)continue;vec2 hs=Q.zw*.5,c=Q.xy+hs;vec2 ad=abs(px-c)-hs;if(ad.x>30.||ad.y>40.)continue;float d=sdRR(px,c,hs,cP[j].x);
  light+=(G?.05:.03)*cP[j].z*exp(-max(d,0.)/30.);
  if(smk){float above=max(Q.y-px.y,0.);float cl=exp(-above/Hs)*smoothstep(c.y,Q.y,px.y)*smoothstep(-6.,10.,hs.x-abs(px.x-c.x))*.55*cP[j].w;srcS=max(srcS,cl);srcH=max(srcH,cl*exp(-above/7.));}
  if(d<1.){float cov=clamp(.5-d,0.,1.);float inner=-d;vec3 back=texture2D(filmB,uv0).rgb*shade;vec3 col;vec3 em=vec3(0.);
   float topn=smoothstep(c.y+hs.y,c.y-hs.y,px.y);
   if(G){
    /* blackened biker leather over steel: grain, a pressed welt inside the edge, a hot seam along the lower lip */
    float grain=n2(px*.7)*.5+n2(px*2.1+3.)*.35+n2(px*.18)*.15;
    col=mix(back*.4,vec3(.058,.043,.037),.82)*(.82+.36*grain);col*=.84+.32*topn;
    float edge=1.-smoothstep(0.,1.8,inner);col+=vec3(.16,.12,.1)*edge*topn*topn;col*=1.-.5*edge*(1.-topn);
    float welt=1.-smoothstep(.3,.9,abs(inner-3.4));col+=vec3(.035,.027,.022)*welt*topn;col*=1.-.2*(1.-smoothstep(.3,.9,abs(inner-4.3)));
    float seam=(1.-smoothstep(0.,1.4,abs(inner-1.1)))*smoothstep(c.y,c.y+hs.y-1.,px.y);float sI=(.11*(.75+.25*sin(tm*.6+float(j)*1.7))+.25*cP[j].z)*o5.w;
    em+=bbF(.3+.32*sI)*seam*sI*1.4;
    col=mix(col,vec3(.22,.175,.15)*(.55+.6*topn),(1.-smoothstep(0.,1.,inner))*.5);
   }else{
    /* forged Latverian iron with an engraved channel set in around the border; it glows when a control inside is used */
    vec2 vr=vor(px/6.+float(j)*5.);float dim=vr.x*vr.x;
    col=mix(back*.32,vec3(.112,.126,.122),.84)*(.86+.26*dim)*(.95+.08*n2(vec2(px.x*.04,px.y*2.3)));col*=.84+.3*topn;
    float edge=1.-smoothstep(0.,2.3,inner);col+=vec3(.26,.29,.28)*edge*pow(topn,2.);col*=1.-.55*edge*(1.-topn);
    float gd=d+5.;float gl=1.-smoothstep(.45,1.,abs(gd));float glo=(1.-smoothstep(.3,.8,abs(gd-1.3)))*(1.-gl);float gw=(1.-smoothstep(.3,.8,abs(gd+1.3)))*(1.-gl);
    col=mix(col,vec3(.006,.009,.008),gl*.95);col+=vec3(.09,.1,.095)*glo*(.4+.6*(1.-topn));col*=1.-.35*gw;
    float vary=.45+.55*fbm3(vec2(px.x/38.+px.y/30.,tm*.15+float(j)));float cI=(cP[j].z*.8+o4.w*.2)*vary*(.4+.6*cP[j].w);
    em+=bbF(.3+.22*cI)*gl*cI*1.1;
    float lumI=dot(col,vec3(.33));em+=vec3(.08,.75,.38)*lumI*(.5+1.6*dim)*step(gd,0.)*exp(-max(-gd,0.)/3.)*cI*1.6;
    col=mix(col,vec3(.3,.33,.32)*(.5+.6*topn),(1.-smoothstep(0.,.9,inner))*.4);
   }
   mCol=col;mEm=em;mCov=cov;mIn=inner;}}
 for(int i=0;i<16;i++){vec4 R=bR[i];if(R.z<=0.)continue;vec2 hs=R.zw*.5,c=R.xy+hs;vec2 ad=abs(PX-c)-hs;if(ad.x>60.||ad.y>100.)continue;
  vec4 A=bA[i],B=bB[i],C=bC[i],D=bD[i],E=bE[i];float kind=B.w,hf=A.y,ff=A.z;if(kind>3.5&&kind<4.5)continue;
  vec4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,idl=H4.w;
  float at=E.y,act=E.x;bool on=at>=0.&&act<9.5;bool isI=kind>.5&&kind<1.5;
  vec2 px=PX;
  /* rings and the play disc are drawn in a canonical size and scaled to the layout's button */
  float scl=isI?19.5/max(hs.x-3.5,4.):(kind>1.5&&kind<2.5)?38./hs.x:1.;if(scl!=1.)px=c+(PX-c)*scl;
  /* heat-shimmer melt: the control itself wobbles and sags in the heat */
  float mlt=0.;
  if(G&&on&&abs(act-5.)<.5){mlt=smoothstep(0.,.15,at)*exp(-max(at-.7,0.)/.7);if(mlt>.003){vec2 wq=PX/vec2(5.,7.)+vec2(0.,tm*2.4);px=PX+(vec2(n2(wq),n2(wq+7.3))-.5)*mlt*3.4-vec2(0.,mlt*1.6*smoothstep(c.y-hs.y,c.y+hs.y,PX.y));
   haze=max(haze,mlt*.9*exp(-max(max(ad.x,ad.y),0.)/9.));
   float bot=isI?c.y+19.5:R.y+R.w;for(int j=0;j<4;j++){float fj=float(j);if(isI&&j>1)break;float xj=isI?c.x+(fj-.5)*9.:R.x+R.z*(kind>1.5?.36+.28*fj/3.:.16+.23*fj);if(kind>1.5)bot=c.y+sqrt(max(hs.x*hs.x-(xj-c.x)*(xj-c.x),0.));
    float hj=h21(vec2(fj,float(i)+3.));if(hj<.3)continue;xj+=(h21(vec2(fj,float(i)))-.5)*14.;float L=(3.+9.*hj*hj)*eo3((at-.05-.22*h21(vec2(fj+7.,float(i))))/1.)*smoothstep(1.9,1.2,at);float yy=clamp((PX.y-bot)/max(L,.1),0.,1.);float dd=sdSeg(PX,vec2(xj,bot-2.),vec2(xj,bot+L))-(.7+.4*yy+.9*smoothstep(.75,1.,yy));
    float Tt=.62-.22*yy;addE+=(bbF(Tt)*(1.-smoothstep(-.5,.7,dd))*.85+bbF(.4)*exp(-max(dd,0.)/2.5)*.3)*mlt;}}}
  float sg=at>=0.?smoothstep(0.,.08,at)*exp(-at/1.4)*o3.w*(G?.45:1.)*G4.w:0.;
  /* Doom smoke engulf: a dark volume rolls in from both ends and swallows the edges, a green filament flares inside, then it clears from the centre out */
  if(!G&&on&&abs(act-4.)<.5&&at<1.25&&rm<.5){float rx=isI?hs.x-1.:hs.x,ry=isI?hs.x-1.:hs.y;vec2 q=PX-c;float sp=(kind>.5&&kind<2.5?3.:kind>2.5?4.:12.)*Rc;
   float n=fbm3(vec2(PX.x/28.-clamp(q.x/(rx+sp),-1.,1.)*at*1.2,PX.y/17.-at*.4)+float(i)*3.1);
   float u=(kind>2.5?length(q*vec2(1.,(rx+sp)/(ry+sp)))*.92:abs(q.x))/(rx+sp)+(n-.5)*.32;
   float inF=1.-pow(1.-clamp(at*H4.x/.3,0.,1.),2.);float outT=smoothstep(.42,.95,at);
   float cIn=smoothstep(1.02-inF*1.12,1.14-inF*1.12,u);float cOut=smoothstep(outT*1.3-.12,outT*1.3+.06,u);
   float nE=fbm3(PX/4.3+vec2(at*1.5,float(i)));float bd=(kind>.5&&kind<2.5?length(q)-rx-2.*Rc:kind>2.5?(length(q/vec2(rx+4.,ry+4.))-1.)*min(rx,ry)+(nE-.5)*9.:length(max(abs(q)-vec2(rx+3.*Rc,ry+2.*Rc),0.)))+(n-.5)*(kind>2.5?9.:8.);float vm=1.-smoothstep(kind>2.5?-5.:0.,min((kind>2.5?3.:7.)*Rc,kind>2.5?3.:7.),bd);
   float body=smoothstep(.18,.5,n);float dns=cIn*cOut*vm*body*(1.-smoothstep(1.,1.25,at))*(kind<.5?(1.-smoothstep(rx+7.,rx+11.,abs(q.x)))*(1.-smoothstep(ry+7.,ry+11.,abs(q.y))):1.);
   float rim=dns*(1.-smoothstep(.25,.5,n));
   float flare=smoothstep(.14,.26,at)*exp(-max(at-.4,0.)/.35);float f2=fbm3(vec2(PX.x/22.,PX.y/9.)+vec2(at*.7,float(i)));float fil=pow(max(0.,1.-abs(2.*f2-1.)),20.)*smoothstep(.55,.8,n);
   float eD=isI?abs(length(q)-rx):abs(sdRR(PX,c,hs,A.x));float edg=exp(-eD/1.4)*smoothstep(.12,.3,at)*exp(-max(at-.55,0.)/.4);
   engA=max(engA,dns*.9*min(1.,.45+.55*St)*min(1.,.4+.6*G4.w));engE+=fxCol(vec3(.06,.85,.42)*((fil*flare*2.8*H4.y*Gl+smoothstep(.45,.85,n)*(.3+flare*1.*Gl)+rim*.75)*dns+edg*(kind>2.5?.12:.75)*Gl*(1.-.6*dns))*St,I4);}
  if(smk){float top=isI?c.y-hs.x+3.5:R.y;float above=max(top-PX.y,0.);float hxd=max(abs(PX.x-c.x)-(isI?12.:kind>1.5?hs.x*.6:hs.x-8.),0.);
   float cl=exp(-above/(Hs*(1.+.8*sg)))*exp(-hxd/(8.+6.*sg))*smoothstep(c.y+hs.y*.3,top,PX.y);cl*=idl;srcS=max(srcS,cl*(1.+1.6*sg));srcH=max(srcH,cl*exp(-above/7.)*(1.+sg));}
  if(kind<.5){
   float d=sdRR(px,c,hs,A.x);vec2 ip=R.xy+B.xy;float W2=R.z;
   /* flame source: strongest above the ignition point, spreading along the edge as the surface burns, tapering past the corners */
   float a=0.;
   if(ff>.003){float ex=clamp(px.x,R.x,R.x+R.z);float dxI=abs(ex-ip.x)/W2;
    float wd=.1+.26*B.z;float reach=exp(-pow(dxI/wd,2.));
    float taper=1.;
    float endT=smoothstep(2.,34.,min(px.x-R.x,R.x+R.z-px.x));
    float patchy=.5+.7*fbm3(vec2(px.x/(G?19.:26.)+float(i)*4.,tm*(G?.2:.13)));
    a=G?ff*reach*taper*patchy*endT:0.;}
   if(a>.003){a*=.45+.8*smoothstep(.3,.72,fbm3(vec2(px.x/6.5+float(i)*2.,tm*.9)));float Lu=min((4.+30.*a*a+6.*a)*H4.x,13.);float s=fuelRect(px,c,hs,A.x,2.5+3.*a,Lu,d)*clipY*min(1.,a*1.7)*(1.-smoothstep(7.,12.,d));if(s>fuel){fuel=s;fI=I4;fS=.72;}haze=max(haze,a*fuelRect(px,c,hs,A.x,8.,Lu*1.4,d)*clipY*(1.-smoothstep(8.,12.,d)));}
   light+=(G?max(max(hf*.25,ff*.7*Gl),a*.55*Gl):max(ff*.12,E.w*.1*Gl))*exp(-max(d,0.)/24.);
   /* chain lash: the red-hot chain whips through behind the plate; its ends show past the edges and light the rim */
   if(G&&on&&abs(act-1.)<.5&&d>-1.&&at<.6){float u=E.z>0.?(px.x-R.x+34.)/(R.z+68.):(R.x+R.z+34.-px.x)/(R.z+68.);float yw=R.y+R.w-9.5+(px.x<R.x?(R.x-px.x)*.35:px.x>R.x+R.z?(px.x-R.x-R.z)*-.35:0.);
    float since=at-u*.17;float ht=since>0.&&u>0.&&u<1.?smoothstep(0.,.015,since)*exp(-since/.09):0.;float lx=mod(px.x,6.5)-3.25;
    addE+=(bbF(.5)*exp(-pow((px.y-yw)/2.4,2.))*.55+bbF(.4)*exp(-d/6.)*.3)*ht*step(0.,d)*(1.-smoothstep(6.,12.,d));light+=ht*.25*exp(-max(d,0.)/20.);}
   /* Doom: low green light spilling under the plate */
   if(!G){float lv=max(max(A.w*.9,D.x*.45),hf*.3);float under=exp(-max(px.y-(R.y+R.w),0.)/5.)*step(R.y+R.w-1.,px.y)*smoothstep(hs.x+4.,hs.x-10.,abs(px.x-c.x));addE+=vec3(.05,.5,.22)*under*lv*.55*step(0.,d);}
   if(d<1.){float cov=clamp(.5-d,0.,1.);float inner=-d;vec3 back=texture2D(filmB,uv0).rgb*shade;vec3 col;vec3 em=vec3(0.);float topn=smoothstep(c.y+hs.y,c.y-hs.y,px.y);float press=C.x;
    float labZ=1.-.5*(1.-smoothstep(7.,12.,abs(px.y-c.y)));
    if(G){
     float grain=n2(px*.7)*.5+n2(px*2.1+3.)*.35+n2(px*.18)*.15;
     col=mix(back*.4,vec3(.062,.046,.039),.8)*(.82+.36*grain);
     col*=.84+.32*topn-.12*press;
     float edge=1.-smoothstep(0.,1.8,inner);
     col+=vec3(.16,.12,.1)*edge*topn*topn*(1.-fz(a));col*=1.-.5*edge*(1.-topn);
     float welt=1.-smoothstep(.3,.9,abs(inner-3.2));col+=vec3(.035,.027,.022)*welt*topn;col*=1.-.18*(1.-smoothstep(.3,.9,abs(inner-4.1)));
     float nb=fbm3(px/7.+float(i)*3.1);
     vec2 vw=px+8.*(vec2(n2(px/11.),n2(px/11.+5.))-.5);vec2 vr=vor(vw/10.+float(i)*7.);float crack=1.-smoothstep(.015,.07,vr.y-vr.x);
     vec2 vr2=vor(vw/4.+float(i)*3.);float crack2=1.-smoothstep(.02,.06,vr2.y-vr2.x);
     float pz=smoothstep(.38,.68,fbm3(px/13.+float(i)*1.7));
     float cr=max(crack*pz,crack2*.5*pz*smoothstep(.5,.7,nb));
     /* the surface burns: a char front spreads across the face from the click point, its cracks glow and cool */
     float br=B.z*length(R.zw)*.9;
     float bv=br>.5?length((px-ip)*vec2(1.,1.35))/br+(nb-.5)*.6:9.;
     float burnt=(1.-smoothstep(.82,1.,bv))*C.w;
     float front=exp(-pow((bv-1.)/.09,2.))*smoothstep(0.,.2,ff)*(1.-smoothstep(.75,.98,B.z));
     col*=1.-.55*burnt;
     float Tc=A.w*(.3+.48*nb)*burnt*labZ;
     em+=bbF(Tc*.95)*cr*burnt;
     em+=bbF(.6)*cr*1.2*front*labZ;
     float root=(1.-smoothstep(0.,6.,inner))*step(px.y,c.y)*a;em+=bbF(.4+.35*a)*root*max(cr,crack*.8)*1.4;
     /* edge heat: bottom and sides run hottest */
     float rimH=(1.-smoothstep(0.,4.5,inner))*(.45+.55*smoothstep(c.y-hs.y*.4,c.y+hs.y,px.y));
     float eL=max(A.w,D.x*.75);float eT=(A.w*.48+D.x*.12)*(.55+.8*nb);
     float nearI=exp(-pow((px.x-ip.x)/(R.z*.3),2.));em+=bbF(eT*(.6+.4*nearI))*rimH*eL*max(cr,crack*.5)*(.25+.75*nearI);
     /* hover: heat builds under the pointer */
     float spot=hf*exp(-dot(px-ptr.xy,px-ptr.xy)/(36.*36.))*ptr.w;
     em+=(bbF(.18+.26*spot)*cr*1.1+bbF(.28)*.1)*spot*labZ;
     /* Fill screen on: a smouldering plate */
     float smP=smoothstep(.42,.78,fbm3(px/15.+vec2(float(i)*2.,tm*.05)));
     float smB=smP*(.35+.65*smoothstep(c.y-hs.y*.2,c.y+hs.y,px.y));float botM=smoothstep(c.y+hs.y*.35,c.y+hs.y-3.,px.y);float botE=(1.-smoothstep(0.,5.,inner))*smoothstep(c.y+hs.y-9.,c.y+hs.y-1.,px.y)*smoothstep(hs.x+2.,hs.x-16.,abs(px.x-c.x));float spots=exp(-pow((px.x-R.x-R.z*.31)/9.,2.))+exp(-pow((px.x-R.x-R.z*.7)/7.,2.))*.8;em+=(bbF(.3+.02*sin(tm*.5))*botE*.55+bbF(.36)*crack*spots*botM*.6)*D.x;
     float seam=(1.-smoothstep(0.,1.4,abs(inner-1.1)))*smoothstep(c.y+hs.y-8.,c.y+hs.y-1.,px.y)*smoothstep(hs.x+2.,hs.x-14.,abs(px.x-c.x));
     float sI=.12*(.75+.25*sin(tm*.6+float(i)*1.7))+.3*hf;
     em+=bbF(.3+.32*sI)*seam*sI*1.4;
     col=mix(col,vec3(.22,.175,.15)*(.55+.6*topn),(1.-smoothstep(0.,1.,inner))*.5);
     if(on&&act>.5){float dr=E.z;float wp=dr>0.?(px.x-R.x)/R.z:(R.x+R.z-px.x)/R.z;float yc=c.y+(hs.y-13.)*sin(wp*PI*1.5+.6);
      vec3 e0=em,c0=col;grAct(act,at,px,act<1.5?px.y-(R.y+R.w-9.5+1.2*sin(wp*PI*2.)):abs(act-4.)<.5?px.y-(R.y+R.w-9.5):abs(px.y-yc)*.85,wp,smoothstep(4.,2.8,abs(px.y-(R.y+R.w-11.))),(dr>0.?px.x-R.x-6.:R.x+R.z-6.-px.x)/(R.z-12.),abs(inner-3.5),smoothstep(5.,10.,inner),length(px-vec2(ip.x,c.y)),R.z*.8,inner,px.x,float(i)*3.7,vec4(H4.xy,Rc,R.z),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
      vec2 vr=vor(px/6.+float(i)*5.);float dim=vr.x*vr.x;
      col=mix(back*.32,vec3(.118,.132,.128),.84)*(.86+.26*dim)*(.95+.08*n2(vec2(px.x*.04,px.y*2.3)));
      col*=.84+.3*topn-.1*press;
      float edge=1.-smoothstep(0.,2.3,inner);
      col+=vec3(.26,.29,.28)*edge*pow(topn,2.);col*=1.-.55*edge*(1.-topn);
      /* engraved channel set in around the border; light runs both ways from the press point */
      vec2 ih=hs-6.;float P=4.*(ih.x+ih.y);float vel=P*.5/.35*H4.x;
      float gd=d+6.;float gl=1.-smoothstep(.45,1.,abs(gd));float gwall=(1.-smoothstep(.3,.8,abs(gd+1.3)))*(1.-gl);float glo=(1.-smoothstep(.3,.8,abs(gd-1.3)))*(1.-gl);
      col=mix(col,vec3(.006,.009,.008),gl*.95);col+=vec3(.09,.1,.095)*glo*(.4+.6*(1.-topn));col*=1.-.35*gwall;
      float sp=perim(px,c,ih);float s0=perim(ip,c,ih);float ds=abs(sp-s0);ds=min(ds,P-ds);
      float sinceC=C.z>=0.?C.z-ds/vel:-1.;
      float cool=(.8+.9*fbm3(vec2(sp/14.+float(i)*5.,2.3)))*H4.y;float litC=sinceC>-.04?smoothstep(-.03,.03,sinceC)*exp(-max(sinceC-.06,0.)/cool):0.;float headC=sinceC>-.04?(exp(-pow(sinceC/.045,2.))+.35*exp(-max(sinceC,0.)/.12))*smoothstep(-.035,0.,sinceC):0.;float s2C=C.z>=0.?C.z-(P*.5/vel)-(P*.5-ds)/vel:-1.;headC=max(headC,s2C>-.05?.7*exp(-pow(s2C/.05,2.))*smoothstep(-.05,0.,s2C)*exp(-max(C.z-.35,0.)/.6):0.);litC=max(litC,s2C>-.03?.6*smoothstep(-.03,.03,s2C)*exp(-max(s2C,0.)/.35):0.);
      float mt=C.z>=0.?C.z-.35/H4.x:-1.;float meet=mt>0.?smoothstep(0.,.03,mt)*exp(-mt/.32)*St*1.2:0.;float far=exp(-(P*.5-ds)/(P*.12));litC*=St*(.3+.7*Gl);headC*=St*(.3+.7*Gl);meet*=(.3+.7*Gl);vec2 qA=(px-c)/ih;vec2 qA0=(ip-c)/ih;float dA=abs(mod(atan(qA.y,qA.x)-atan(qA0.y,qA0.x)+PI,TAU)-PI)/PI*P*.5;float sA=C.z>=0.?C.z-dA/vel:-1.;float litA=sA>-.15?smoothstep(-.15,.08,sA)*exp(-max(sA-.06,0.)/cool):0.;float headA=sA>-.04?(exp(-pow(sA/.045,2.))+.35*exp(-max(sA,0.)/.12))*smoothstep(-.035,0.,sA):0.;float farA=exp(-(P*.5-dA)/(P*.12));litA*=St*(.3+.7*Gl);headA*=St*(.3+.7*Gl);
      float pp=perim(clamp(ptr.xy,R.xy,R.xy+R.zw),c,ih);float dp=abs(sp-pp);dp=min(dp,P-dp);
      float hovC=hf*ptr.w*exp(-pow(dp/26.,2.))*.4;
      float onC=D.x*.3*smoothstep(c.y+hs.y*.2,c.y+hs.y,px.y);
      float vary=.45+.55*fbm3(vec2(sp/9.+float(i)*3.,tm*.3));float pkt=C.z>=0.?(.65+.9*pow(n2(vec2(sp/7.-C.z*26.,float(i)*2.)),3.))*smoothstep(1.4,.3,C.z):1.;
      float cI=max(max(litC*vary*.95*pkt,E.w*vary*.85),max(hovC,onC*vary));
      float core=1.-smoothstep(0.,.6,abs(gd));
      float hw=1.-smoothstep(.0,2.4,abs(gd));
      float hd=max(headC,meet*far);
      em+=bbF(.3+.22*cI)*(.35+.65*core)*gl*cI*1.1;
      if(C.z>=0.){float inw2=max(-gd,0.);float eF2=smoothstep(0.,.1,C.z)*exp(-max(C.z-.35,0.)/.5);em+=vec3(.06,.72,.36)*step(gd,0.)*(exp(-inw2/.9)*max(litC*pkt,hd)*.4+exp(-inw2/3.)*max(litA,headA)*.35*smoothstep(.3,2.5,inw2)+exp(-inw2/9.)*(eF2*.3+meet*.3))*Gl;}
      float hdD=mix(hd,max(headA,meet*farA),smoothstep(.3,2.5,max(-gd,0.)));em+=(bbF(.8)*core*1.6+bbF(.58)*hw*1.2)*hd+bbF(.5)*exp(-abs(gd)/3.5)*.55*hdD;
      /* green sheen falling across the dark iron from the lit channel: modulated by the plate texture */
      float lumI=dot(col,vec3(.33));float inw=max(-gd,0.);
      float envF=C.z>=0.?smoothstep(0.,.12,C.z)*exp(-max(C.z-.3,0.)/.7):0.;float wA=smoothstep(.3,2.5,inw);float cIA=mix(cI,max(litA*.95,cI*(1.-litC/max(cI,1e-3))),wA);float hdA=hdD;float sh=step(gd,0.)*(exp(-inw/2.5)*max(cIA*.6,hdA*1.2)+exp(-inw/7.)*(envF*.5+meet*.6+hf*ptr.w*exp(-length(px-ptr.xy)/40.)*.3));
      em+=vec3(.08,.75,.38)*lumI*(.5+1.6*dim)*sh*2.4;
      /* hand blast: green energy floods across the iron from one side */
      if(on&&abs(act-2.)<.5){float bx=E.z>0.?px.x-R.x:R.x+R.z-px.x;float env=smoothstep(0.,.04,at)*exp(-at/.5);float reach=R.z*(1.-pow(1.-clamp(at/.22,0.,1.),2.));
       em+=vec3(.1,.85,.42)*(lumI*(.6+1.8*dim)*2.6+.03)*exp(-bx/(34.*Rc))*smoothstep(reach+12.,reach-12.,bx)*env*1.6*St*smoothstep(c.y+2.,c.y+hs.y*.6,px.y);}
      /* rivets flare when the light reaches them */
      for(int r=0;r<2;r++){vec2 rp=vec2(r==0?R.x+10.5:R.x+R.z-10.5,c.y);vec2 rq=px-rp;float rd=length(rq);float m=1.-smoothstep(1.7,2.5,rd);vec2 nn=rq/2.5;
       float dr=abs(perim(vec2(r==0?R.x+6.:R.x+R.z-6.,c.y),c,ih)-s0);dr=min(dr,P-dr);float sr=C.z>=0.?C.z-dr/vel:-1.;
       float fl=sr>0.?smoothstep(0.,.03,sr)*(.35+.65*exp(-sr/.2))*exp(-max(sr-.4,0.)/.8):0.;fl=max(max(fl,meet*1.3),E.w*.8);fl=max(fl,max(D.x*.45,hf*ptr.w*exp(-pow((ptr.x-rp.x)/40.,2.))*.4));
       col=mix(col,vec3(.012),(1.-smoothstep(2.3,3.2,rd))*(1.-m)*.7);col=mix(col,vec3(.22,.24,.235)*(.45+.6*(-nn.y)-.15*nn.x),m);col+=vec3(.25)*m*pow(max(0.,1.-length(nn+vec2(.35,.45))*1.6),3.);
       em+=bbF(.4+.25*fl)*m*pow(max(0.,1.-length(nn-vec2(0.,.4))*1.2),1.5)*fl*1.2+vec3(.03,.3,.14)*exp(-rd/3.)*(1.-m)*fl*.3;}
      /* a few deep runes cut into the lower frame, glowing from inside when the channel light passes */
      float by=R.y+R.w-10.5;float cw=24.;float n0=floor((R.z-36.)/cw);float x0r=c.x-n0*cw*.5;float cx=floor((px.x-x0r)/cw+.5);float ccx=x0r+cx*cw;
      float inBand=step(-.5,cx)*step(cx,n0+.5)*step(abs(px.y-by),4.)*step(abs(px.x-ccx),4.);
      float rid=cx+float(i)*71.;
      float rd2=runeD(vec2(px.x-ccx,px.y-by),rid);
      float rl=(1.-smoothstep(.45,1.,rd2))*inBand;float rhi=(1.-smoothstep(.3,.8,runeD(vec2(px.x-ccx,px.y-by-.9),rid)))*inBand*(1.-rl);float rsh=(1.-smoothstep(.3,.8,runeD(vec2(px.x-ccx,px.y-by+.8),rid)))*inBand*(1.-rl);
      col=mix(col,vec3(.005,.008,.007),rl*.7);col+=vec3(.07,.08,.075)*rhi*.5;col*=1.-.3*rsh;
      float dq=abs(perim(vec2(ccx,R.y+R.w-6.),c,ih)-s0);dq=min(dq,P-dq);float sq=C.z>=0.?C.z-dq/vel-.04:-1.;
      float gq=sq>0.?smoothstep(0.,.08,sq)*exp(-max(sq-.35,0.)/1.):0.;gq=max(max(gq*.8,max(meet*1.1,hf*ptr.w*exp(-pow((ccx-ptr.x)/30.,2.))*.35)),max(E.w*.9,o4.w*(.42+.08*sin(tm*.7+ccx*.05))));
      float rcore=1.-smoothstep(0.,.55,rd2);
      em+=bbF(.34+.2*gq)*rl*gq*(.5+.5*rcore)*1.1+vec3(.02,.2,.1)*exp(-rd2/1.4)*inBand*(1.-rl)*gq*.25;
      col=mix(col,vec3(.3,.33,.32)*(.5+.6*topn),(1.-smoothstep(0.,.9,inner))*.4);
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=inner;}
  }else if(kind<1.5){
   vec2 q=px-c;float rr=length(q);float ang=atan(q.y,q.x);float ny=q.y/max(rr,1.);
   float cv=arcCov(ang,D.y,D.z,D.w)*step(.001,D.z);
   light+=ff*.35*exp(-abs(rr-17.)/14.);
   float dw=D.w!=0.?D.w:1.;
   float bd=max(14.5-rr,rr-19.5);
   if(bd<1.){float cov=clamp(.5-bd,0.,1.);vec3 back=texture2D(filmB,uv0).rgb*shade;vec3 col;vec3 em=vec3(0.);
    float t=clamp((rr-17.)/2.5,-1.,1.);float bev=sqrt(max(0.,1.-t*t));
    float eo=1.-smoothstep(0.,1.,19.5-rr),ei=1.-smoothstep(0.,1.,rr-14.5);
    if(G){
     float mach=.88+.07*sin(rr*5.1)+.1*(n2(vec2(ang*40.,rr*.6))-.5);
     vec3 st=mix(back*.3,vec3(.15,.145,.14),.88)*mach*(.62+.5*(-ny)*bev+.18);
     float an=pow(abs(cos(ang+.95)),24.)+.6*pow(abs(cos(ang-.95)),24.);st+=vec3(.26,.25,.24)*an*.35*bev;
     st+=vec3(.2,.19,.18)*eo*max(0.,-ny)*.8;st*=1.-.5*ei*max(0.,-ny)-.35*eo*max(0.,ny);
     float hd0=D.y+D.w*D.z*TAU;float bh=D.w!=0.?mod(D.w*(hd0-ang),TAU)/TAU:abs(mod(ang-D.y+PI,TAU)-PI)/PI;float Tb=A.w*cv*(.05+.29*pow(1.-bh,1.6))*(.9+.2*fbm3(vec2(ang*2.,rr*.2+float(i))));
     float hp=A.w*exp(-pow((D.w!=0.?min(bh,1.-bh):bh*.5)*TAU*17./3.2,2.))*step(.001,D.z);
     float t1=smoothstep(.02,.1,Tb),t2=smoothstep(.1,.2,Tb),t3=smoothstep(.22,.32,Tb);
     st*=mix(vec3(1.),mix(vec3(1.5,1.,.38),vec3(.42,.55,1.5),t2),t1*(1.-t3));
     col=st;em+=bbF(Tb)*smoothstep(.2,.4,Tb)*(.7+.3*bev)+bbF(.62)*hp*.8*bev;
     float sp=hf*exp(-pow(length(px-ptr.xy)/22.,2.))*ptr.w;em+=bbF(.3)*sp*.25*bev;
     if(on&&act>.5){vec3 e0=em,c0=col;grAct(act,at,px,rr-17.,mod(dw*(ang-D.y),TAU)/TAU,exp(-pow((rr-17.)/1.5,2.)),mod(dw*(ang-D.y),TAU)/TAU,min(abs(rr-15.3),abs(rr-18.7)),0.,rr,24.,min(rr-14.5,19.5-rr),ang*17.,float(i)*3.7,vec4(H4.xy,Rc,0.),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
     vec2 vr=vor(px/4.5+float(i)*3.);vec3 iron=mix(back*.3,vec3(.12,.134,.13),.86)*(.86+.26*vr.x*vr.x);
     col=iron*(.6+.55*(-ny)*bev+.2);col+=vec3(.24,.27,.26)*eo*max(0.,-ny)*.9;col*=1.-.55*ei*max(0.,-ny)-.4*eo*max(0.,ny);
     float seg=TAU/10.;float idx=mod(floor((ang+PI*.5)/seg+.5),10.);float ca=-PI*.5+idx*seg;
     vec2 tg=vec2(-sin(ca),cos(ca)),rd=vec2(cos(ca),sin(ca));vec2 lp=vec2(dot(q,tg),17.-dot(q,rd));
     float gd=runeD(lp/.72,idx*3.+float(i)*11.)*.72;
     float rl=1.-smoothstep(.28,.7,gd);float rh=(1.-smoothstep(.25,.65,runeD((lp-vec2(0.,.6))/.72,idx*3.+float(i)*11.)*.72))*(1.-rl);
     col=mix(col,vec3(.006,.01,.008),rl*.85);col+=vec3(.09,.1,.095)*rh*.45;
     float k=D.w>0.?idx:(D.w<0.?mod(10.-idx,10.):min(idx,10.-idx)*2.);
     float since=C.z>=0.?C.z-k*.045/H4.x:-1.;float L=since>0.?smoothstep(0.,.07,since)*exp(-max(since-.3,0.)/(.9*H4.y))*St:0.;float hot=since>0.?exp(-since/.16):0.;
     float hov=hf*.45;float gI=max(max(L,hov),max(E.w,o4.w*.42*(.85+.15*sin(tm*.7+idx))));
     em+=bbF(.34+.18*gI+.2*hot)*rl*gI*1.3+bbF(.3)*exp(-gd/1.)*gI*.15;
     em+=vec3(.05,.42,.2)*(eo+ei)*.35*max(L*.6,hov*.3);
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=-bd;}
  }else if(kind<2.5){
   vec2 q=px-c;float Rr=38.;float r=length(q);float d=r-Rr;float ang0;
   float f=fuelCirc(px,c,Rr,5.,30.,6.,ang0);float cv=arcCov(ang0,D.y,D.z,D.w)*(.45+.75*fbm3(vec2(ang0*2.6,tm*.22)));float a=G?ff*cv*.42:0.;
   if(a>.003){f=fuelCirc(px,c,Rr,4.,min(G?(4.+20.*a)*H4.x:5.+24.*a,9.*scl),5.,ang0)*clipY*min(1.,a*1.8)*(1.-smoothstep(5.*scl,8.*scl,d));if(f>fuel){fuel=f;fI=I4;fS=.8;}float a2;haze=max(haze,max(a,A.w*.5)*fuelCirc(px,c,Rr,10.,14.+40.*ff,6.,a2)*clipY);}
   light+=max(ff*cv,A.w*.7)*exp(-max(d,0.)/30.)*.7;
   if(d<1.){float cov=clamp(.5-d,0.,1.);vec3 back=texture2D(filmB,uv0).rgb*shade;vec3 col;vec3 em=vec3(0.);float ny=q.y/max(r,1.);float ang=atan(q.y,q.x);
    if(G){
     float sa=ang-C.y;float holes=0.;
     for(int j=0;j<3;j++){float rr=25.+float(j)*4.6;float seg=TAU/12.;float aa=sa+float(j)*.19;float am=mod(aa+seg*.5,seg)-seg*.5;vec2 hp=vec2(am*rr,r-rr);holes=max(holes,1.-smoothstep(1.15,1.85,length(hp)));}
     float disc=smoothstep(20.3,21.3,r);
     float mach=.9+.06*sin(r*3.4)+.08*(n2(vec2(sa*26.,r*.5))-.5);
     vec3 steel=vec3(.16,.155,.15)*mach*(1.-.25*ny);
     float an=pow(abs(cos(ang+.95)),28.)+.7*pow(abs(cos(ang-.95)),28.);
     steel+=vec3(.3,.29,.28)*an*.55;
     /* heat builds in the friction ring and spreads outward; steel takes temper colours (straw > blue) before it glows */
     float w=2.2+5.5*A.w;float rad=exp(-pow((r-29.8)/w,2.));
     float Tr=min(A.w*.44,.4)*rad*(.75+.5*fbm3(vec2(sa*1.6,r*.12)));float w0=w;
     float t1=smoothstep(.015,.08,Tr),t2=smoothstep(.08,.17,Tr),t3=smoothstep(.2,.3,Tr);
     vec3 tint=mix(vec3(1.),mix(vec3(1.25,.95,.5),vec3(.55,.62,1.25),t2),t1*(1.-t3));
     steel*=tint;
     vec3 hub=mix(back*.35,vec3(.05,.038,.032),.85)*(1.-.35*ny);
     col=mix(hub,steel,disc);
     col+=vec3(.14,.13,.12)*(1.-smoothstep(.3,1.,abs(r-20.8)))*(.5-.5*ny);
     float ge=smoothstep(.2,.4,Tr);
     col=mix(col,vec3(.008),holes*disc);
     em+=bbF(Tr)*disc*ge*(1.-holes)*.95;
     float hrim=0.;for(int j=0;j<3;j++){float rr=25.+float(j)*4.6;float seg=TAU/12.;float aa=sa+float(j)*.19;float am=mod(aa+seg*.5,seg)-seg*.5;float hd=length(vec2(am*rr,r-rr));hrim=max(hrim,(1.-smoothstep(.0,.9,abs(hd-1.55)))*smoothstep(.12,.3,min(A.w*.44,.4)*exp(-pow((rr-29.8)/w,2.))));}
     em+=bbF(min(Tr*1.3+.06,.48))*hrim*disc*1.1;
     float ed=1.-smoothstep(0.,1.6,-d);col+=vec3(.22,.2,.18)*ed*(.5-.5*ny);col*=1.-.4*ed*(.5+.5*ny);
     col*=1.-.12*C.x;
     if(on&&act>.5){float dw=D.w!=0.?D.w:1.;float wp=mod(dw*(ang-D.y),TAU)/TAU;vec3 e0=em,c0=col;grAct(act,at,px,r-33.5,wp,exp(-pow((r-29.8)/2.6,2.)),wp,abs(r-(Rr-2.5)),smoothstep(22.,12.,r),r,Rr+4.,-d,ang*30.,float(i)*3.7,vec4(H4.xy,Rc,0.),col,em,cov);em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
     vec2 vr=vor(px/5.5+11.);vec3 iron=mix(back*.3,vec3(.12,.134,.13),.86)*(.86+.26*vr.x*vr.x);
     float tor=clamp((r-34.)/3.6,-1.,1.);float bev=sqrt(max(0.,1.-tor*tor));
     vec3 ring=iron*(.75+.55*(-ny)*bev+.25*bev)+vec3(.18,.2,.19)*pow(max(0.,-ny*bev),6.)*.6;
     float lv=max(max(A.w,E.w),max(hf*.35,D.x*.4));
     float seg=TAU/8.;float am=mod(ang+PI/8.+seg*.5,seg)-seg*.5;vec2 rp=vec2(am*34.,r-34.);float rd=length(rp);float rv=1.-smoothstep(1.6,2.4,rd);vec2 rn=rp/2.4;
     ring=mix(ring,vec3(.01),(1.-smoothstep(2.2,3.1,rd))*(1.-rv)*.6);ring=mix(ring,vec3(.23,.25,.245)*(.45+.6*(-rn.y)),rv);
     float pulse=ff*ff;em+=vec3(.08,.6,.3)*rv*pow(max(0.,1.-length(rn-vec2(0.,.5))*1.3),2.)*max(lv*.8,pulse*1.4);
     float band=smoothstep(30.,30.8,r);
     vec3 field=iron*(.7+.3*ny)*.85;
     col=mix(field,ring,band);
     float gl=1.-smoothstep(.35,.9,abs(r-29.6));float gh=1.-smoothstep(.3,.8,abs(r-28.4));
     col=mix(col,vec3(.01,.014,.012),gl*.9);col+=vec3(.05,.06,.055)*gh*(.5+.5*ny);
     float ig=1.-smoothstep(.3,.8,abs(r-21.5));col=mix(col,vec3(.012),ig*.7);col+=vec3(.06)*(1.-smoothstep(.3,.8,abs(r-22.4)))*(.5-.5*ny);
     float sweep=arcCov(ang,D.y,D.z,D.w)*step(.001,D.z);
     float gI=max(max(sweep*A.w,E.w*.9),max(hf*.3,max(D.x*.35,o4.w*.3)));
     em+=bbF(.26+.26*gI)*gl*gI*.5+bbF(.45)*gl*pulse*.6+bbF(.4)*ig*pulse*.45;
     em+=vec3(.06,.4,.2)*pow(max(0.,ny),2.)*band*bev*lv*.7+vec3(.07,.72,.36)*(gl*1.1+rv*.6)*A.w*1.3;
     float ed=1.-smoothstep(0.,1.4,-d);col+=vec3(.22,.24,.23)*ed*(.5-.5*ny);
     col*=1.-.1*C.x;
    }
    mCol=col;mEm=fxCol(em*mix(1.,.45+.55*Gl,clamp(ff*2.+(at>=0.?.8:0.),0.,1.)),I4);mCov=cov;mIn=-d;}
  }else if(kind<3.5){
   /* a control set flush into a container: it has no plate of its own, so its heat and light play over the container's surface */
   float d=sdRR(PX,c,hs,A.x);vec2 ip=R.xy+B.xy;
   light+=(G?max(hf*.2,ff*.6*Gl):max(ff*.1,E.w*.1*Gl))*exp(-max(d,0.)/22.);
   if(G&&ff>.003){float patchy=.5+.7*fbm3(vec2(PX.x/19.+float(i)*4.,tm*.2));float a=ff*patchy*exp(-pow((PX.x-ip.x)/(R.z*(.3+.45*B.z)),2.));
    a*=.45+.8*smoothstep(.3,.72,fbm3(vec2(PX.x/5.+float(i)*2.,tm*.9)));if(a>.003){float Lu=min((3.+22.*a*a+5.*a)*H4.x,9.);float s=fuelRect(PX,c,hs,A.x,2.5+3.5*a,Lu,d)*clipY*min(1.,a*1.9)*(1.-smoothstep(5.,8.,d));if(s>fuel){fuel=s;fI=I4;fS=.6;}haze=max(haze,a*fuelRect(PX,c,hs,A.x,7.,Lu*1.4,d)*clipY*(1.-smoothstep(5.,8.,d)));}}
   if(d<1.&&mCov>.01){float inner=-d;float fm=smoothstep(-1.,7.,inner);vec3 col=mCol,em=vec3(0.);float cov=1.;
    if(G){
     vec2 vw=PX+8.*(vec2(n2(PX/11.),n2(PX/11.+5.))-.5);vec2 vr=vor(vw/9.+float(i)*7.);float crack=1.-smoothstep(.015,.07,vr.y-vr.x);float nb=fbm3(PX/7.+float(i)*3.1);
     float br=B.z*length(R.zw)*.9;float bv=br>.5?length((PX-ip)*vec2(1.,1.35))/br+(nb-.5)*.6:9.;float burnt=(1.-smoothstep(.82,1.,bv))*C.w;
     float front=exp(-pow((bv-1.)/.09,2.))*smoothstep(0.,.2,ff)*(1.-smoothstep(.75,.98,B.z));
     float labC=1.-.5*(1.-smoothstep(5.,10.,abs(PX.y-c.y)));
     col*=1.-.5*burnt*fm;em+=bbF(A.w*(.3+.48*nb)*.95*labC)*crack*burnt+bbF(.6)*crack*front*labC*1.1;
     float spot=hf*exp(-dot(PX-ptr.xy,PX-ptr.xy)/(30.*30.))*ptr.w;em+=bbF(.2+.24*spot)*(crack*.9+.12)*spot*labC;
     em+=bbF(.33)*D.x*crack*smoothstep(c.y,c.y+hs.y,PX.y)*.5;
     if(on&&act>.5){vec3 e0=em,c0=col;float dr=E.z;float wp=dr>0.?(PX.x-R.x)/R.z:(R.x+R.z-PX.x)/R.z;float yc=c.y+(hs.y-9.)*sin(wp*PI*1.5+.6);
      grAct(act,at,PX,act<1.5?PX.y-(R.y+R.w-6.5+1.*sin(wp*PI*2.)):abs(act-4.)<.5?PX.y-(R.z<70.?c.y+hs.y*.3:R.y+R.w-7.):abs(PX.y-yc)*.85,wp,smoothstep(4.,2.8,abs(PX.y-(R.y+R.w-8.))),(dr>0.?PX.x-R.x-4.:R.x+R.z-4.-PX.x)/(R.z-8.),abs(inner-2.5),smoothstep(3.,7.,inner),length(PX-vec2(ip.x,c.y)),R.z*.8,inner,PX.x,float(i)*3.7,vec4(H4.xy,Rc,R.z),col,em,cov);
      em=e0+(em-e0)*St*(.35+.65*Gl);col=mix(c0,col,min(St,1.25));}
    }else{
     /* a hidden groove inset in the cell: it only shows while energy runs round it */
     vec2 ih=hs-4.;float P=4.*(ih.x+ih.y);float vel=P*.5/.35*H4.x;float gd=d+4.;
     float sp=perim(PX,c,ih);float s0=perim(ip,c,ih);float ds=abs(sp-s0);ds=min(ds,P-ds);float sinceC=C.z>=0.?C.z-ds/vel:-1.;
     float cool=(.8+.9*fbm3(vec2(sp/14.+float(i)*5.,2.3)))*H4.y;float litC=sinceC>-.04?smoothstep(-.03,.03,sinceC)*exp(-max(sinceC-.06,0.)/cool):0.;float headC=sinceC>-.04?(exp(-pow(sinceC/.045,2.))+.35*exp(-max(sinceC,0.)/.12))*smoothstep(-.035,0.,sinceC):0.;float s2C=C.z>=0.?C.z-(P*.5/vel)-(P*.5-ds)/vel:-1.;headC=max(headC,s2C>-.05?.7*exp(-pow(s2C/.05,2.))*smoothstep(-.05,0.,s2C)*exp(-max(C.z-.35,0.)/.6):0.);litC=max(litC,s2C>-.03?.6*smoothstep(-.03,.03,s2C)*exp(-max(s2C,0.)/.35):0.);
     float mt=C.z>=0.?C.z-.35/H4.x:-1.;float meet=mt>0.?smoothstep(0.,.03,mt)*exp(-mt/.32)*1.2:0.;float far=exp(-(P*.5-ds)/(P*.12));
     vec2 qA=(PX-c)/ih;vec2 qA0=(ip-c)/ih;float dA=abs(mod(atan(qA.y,qA.x)-atan(qA0.y,qA0.x)+PI,TAU)-PI)/PI*P*.5;float sA=C.z>=0.?C.z-dA/vel:-1.;float litA=sA>-.15?smoothstep(-.15,.08,sA)*exp(-max(sA-.06,0.)/cool):0.;float headA=sA>-.04?(exp(-pow(sA/.045,2.))+.35*exp(-max(sA,0.)/.12))*smoothstep(-.035,0.,sA):0.;float farA=exp(-(P*.5-dA)/(P*.12));
     float pp=perim(clamp(ptr.xy,R.xy,R.xy+R.zw),c,ih);float dp=abs(sp-pp);dp=min(dp,P-dp);
     float cI=max(litC*.95*St,max(E.w*.85,max(hf*ptr.w*exp(-pow(dp/22.,2.))*.45,D.x*.3)));float hd=max(headC,meet*far)*St;
     float gl=1.-smoothstep(.4,1.,abs(gd));float core=1.-smoothstep(0.,.6,abs(gd));float vis=clamp(cI*2.5+hd,0.,1.);
     col=mix(col,vec3(.006,.009,.008),gl*.85*vis);
     em+=bbF(.3+.22*cI)*(.35+.65*core)*gl*cI*1.2+(bbF(.8)*core*1.6+bbF(.55)*(1.-smoothstep(0.,2.4,abs(gd)))*1.1)*hd;
     float lumI=dot(col,vec3(.33));float wA=smoothstep(.3,2.5,max(-gd,0.));float cIA=mix(cI,max(litA*.95*St,cI-litC*.95*St),wA);float hdA=mix(hd,max(headA,meet*farA)*St,wA);float sh=step(gd,0.)*exp(-max(-gd,0.)/3.)*max(cIA*.6,hdA*1.2)+hf*ptr.w*exp(-length(PX-ptr.xy)/34.)*.22;
     em+=vec3(.08,.75,.38)*lumI*sh*3.*Gl;
     if(abs(act)<.5&&C.z>=0.){float eF=smoothstep(0.,.1,C.z)*exp(-max(C.z-.35,0.)/.5);float inw2=max(-gd,0.);em+=vec3(.06,.72,.36)*(exp(-inw2/.9)*max(litC,hd)*.4+exp(-inw2/3.)*max(litA,headA)*.35*smoothstep(.3,2.5,inw2)+exp(-inw2/8.)*(eF*.3+meet*.3))*Gl*St*(.8+.4*n2(vec2(PX.x/5.-C.z*14.,PX.y/5.)));}
     if(on&&abs(act-2.)<.5){float bx=E.z>0.?PX.x-R.x:R.x+R.z-PX.x;float env=smoothstep(0.,.04,at)*exp(-at/.5);float reach=R.z*(1.-pow(1.-clamp(at/.22,0.,1.),2.));
      em+=vec3(.1,.85,.42)*(lumI*2.6+.03)*exp(-bx/(34.*Rc))*smoothstep(reach+12.,reach-12.,bx)*env*1.6*St*smoothstep(c.y+2.,c.y+hs.y*.6,PX.y);}
    }
    mCol=mix(mCol,col,fm);mEm+=fxCol(em,I4)*fm;mCov*=mix(1.,cov,fm);}
  }else{
   /* volume slider: Ghost Rider = a forged steel bar heated along its fill; Doom = an iron rail with a lit channel and a rune stud */
   float L0=R.x+5.,L1=R.x+R.z-5.;float kx=mix(L0,L1,clamp(D.x,0.,1.));float dy=PX.y-c.y;float vact=(on||act>39.5)&&at>=0.?1.:0.;
   float env=vact*smoothstep(0.,.05,at)*exp(-at/.9)*1.5*min(1.,St*1.25);float dr=D.z;
   float d=sdRR(PX,vec2((L0+L1)*.5,c.y),vec2((L1-L0)*.5,G?1.9:2.6),G?1.9:2.6);float fillM=smoothstep(kx+1.,kx-1.,PX.x);
   vec3 col,em=vec3(0.);float v=clamp(dy/(G?1.9:2.6),-1.,1.);float bev=sqrt(max(0.,1.-v*v));
   if(G){
    vec3 steel=vec3(.17,.16,.155)*(.45+.7*bev*(.6-.4*v));
    float T=fillM*(.19+.2*D.x+.1*hf+.12*dr)*(.85+.3*fbm3(vec2(PX.x/14.-tm*.2,1.)))*idl;
    if(abs(act-40.)<.5){T+=fillM*env*St*.42*(.45+.55*smoothstep(L0,kx,PX.x));addE+=bbF(.42)*exp(-max(d,0.)/4.)*step(0.,d)*fillM*env*min(St,2.)*.55*Gl;haze=max(haze,fillM*env*min(St,1.5)*.5*exp(-max(d,0.)/5.));}
    if(abs(act-42.)<.5&&rm<.5){float h=c.y-1.5-PX.y;float tg=.3+.95*smoothstep(.25,.75,fbm3(vec2(PX.x/5.5-tm*.4,tm*1.3)));float Lb=(4.+8.*H4.x)*min(St,1.6)*max(env*1.15,dr*.6+.3*env)*tg*smoothstep(L0,L0+14.,PX.x)*(.55+.45*smoothstep(kx-60.,kx,PX.x));Lb=min(Lb,14.);float pm=fillM*smoothstep(L0,L0+6.,PX.x);
     if(h>-3.&&h<Lb+2.&&Lb>.5){float u=max(h,0.)/Lb;float s=pm*(1.-pow(u,1.2))*smoothstep(-3.,0.,h)*(.75+.35*tg);if(s>fuel){fuel=s;fI=I4;fS=.5;}haze=max(haze,s*.6);}
     T+=fillM*.12*max(env,dr*.5)*tg;}
    float hot=smoothstep(.08,.26,T);col=mix(steel,steel*.15,hot);em=bbF(T*(.8+.3*bev))*hot;
    addE+=bbF(T*.8)*exp(-max(d,0.)/3.)*step(0.,d)*.2*hot*Gl;
   }else{
    col=vec3(.14,.155,.15)*(.5+.6*bev*(.6-.4*v));float inC=1.-smoothstep(.6,1.1,abs(dy));col=mix(col,vec3(.004,.007,.006),inC);
    float Ev=fillM*(.32+.25*D.x+.18*hf+.3*dr)*(.7+.3*fbm3(vec2(PX.x/12.-tm*.6,1.3)))*idl;
    if(abs(act-45.)<.5&&rm<.5){float xa=PX.x-kx;float lenS=(55.+25.*Rc);float along=clamp(-xa/lenS,0.,1.);float nS=fbm3(vec2(PX.x/9.+tm*.7,PX.y/5.-tm*.6));float hgt=(5.+10.*along)*(.3+.55*min(G4.w,2.))*(.8+.3*min(St,1.5))+(nS-.5)*6.;
     float mS=smoothstep(7.,-1.,xa)*smoothstep(-lenS-12.,-lenS*.4,xa)*(1.-smoothstep(hgt-3.,hgt+2.,abs(dy+along*4.)))*smoothstep(.15,.5,nS+.2);float eS2=max(env*.67,dr*.85)*min(1.,St*1.2)*min(1.,G4.w*1.5);
     float fS=fbm3(vec2(PX.x/7.-tm*.9,PX.y/3.5+tm*.4)+3.);float filS=pow(max(0.,1.-abs(2.*fS-1.)),9.);engA=max(engA,mS*.85*eS2*min(1.,.3+.7*G4.w));engE+=(vec3(.11,.16,.13)*(.5+.9*nS)+vec3(.06,.8,.4)*filS*1.4*Gl+vec3(.04,.5,.25)*exp(-abs(dy)/3.5)*.5*Gl)*mS*eS2;}
    if(abs(act-43.)<.5)Ev+=fillM*env*St*1.3*(.4+.6*exp(-abs(PX.x-kx)/(24.*Rc)))+env*St*exp(-pow((PX.x-mix(L0,kx,clamp(at/.25,0.,1.)))/5.,2.))*fillM*1.5;
    em=(bbF(.38+.4*min(Ev,1.4))*exp(-dy*dy/.8)*1.15+bbF(.36)*inC*.4)*Ev;
    if(abs(act-44.)<.5||D.w>.5){float n=7.;float tx=L0+floor((PX.x-L0)/((L1-L0)/n)+.5)*((L1-L0)/n);float tk=(1.-smoothstep(.4,.9+.5*St*step(.5,abs(act-44.)<.5?1.:0.),abs(PX.x-tx)))*(1.-smoothstep(1.,1.6,abs(abs(dy)-5.5)))*step(L0-.5,tx)*step(tx,L1+.5);
     float lit=step(tx,kx+.5)*(abs(act-44.)<.5?St*(.3+.7*exp(-max(at-abs(tx-L0)/((L1-L0)*2.5),0.)/.5))*step(abs(tx-L0)/((L1-L0)*2.5),at):.25);addE+=bbF(.45+.3*lit)*tk*lit*1.2*Gl+vec3(.02,.12,.06)*tk*.5+bbF(.4)*exp(-abs(PX.x-tx)/2.2)*exp(-pow((abs(dy)-5.5)/2.6,2.))*step(tx,kx+.5)*step(L0-.5,tx)*step(tx,L1+.5)*lit*(.45*lit+.35)*Gl;}
    addE+=vec3(.05,.5,.25)*exp(-max(d,0.)/4.)*step(0.,d)*.25*max(Ev*.4,env)*Gl;
   }
   float kr=G?4.6:5.2;float kd=length(PX-vec2(kx,c.y));float kc=clamp(kr+.5-kd,0.,1.);
   if(G){vec2 vr=vor((PX-vec2(kx,c.y))/2.2+7.);float ck=1.-smoothstep(.02,.13,vr.y-vr.x);float Tc=.42+.12*hf+.18*dr+.28*env*St;
    vec3 kc2=vec3(.05,.035,.03)*(1.-.4*(PX.y-c.y)/kr);vec3 ke=bbF(Tc)*ck*(.6+.4*(1.-kd/kr))+bbF(Tc*.85)*pow(1.-clamp(kd/kr,0.,1.),2.)*.5;col=mix(col,kc2,kc);em=mix(em,ke,kc);
    addE+=bbF(.5)*exp(-max(kd-kr,0.)/4.)*(1.-kc)*(.12+.3*dr+.4*env)*Gl;}
   else{float ny=(PX.y-c.y)/kr;vec3 kc2=vec3(.15,.165,.16)*(.55+.6*(-ny));float well=1.-smoothstep(1.8,2.6,kd);col=mix(col,mix(kc2,vec3(.006),well),kc);
    em=mix(em,bbF(.45+.12*hf+.2*dr+.3*env*St)*well,kc);addE+=vec3(.05,.55,.27)*exp(-max(kd-kr,0.)/4.)*(1.-kc)*(.1+.3*dr+.5*env)*Gl;}
   float cv=max(clamp(.5-d,0.,1.),kc);em=fxCol(em,I4);
   if(mCov<.01){mCol=col;mEm=em;mCov=cv;mIn=-min(d,kd-kr);}else{mCol=mix(mCol,col,cv);mEm=mix(mEm,em,cv);mCov=max(mCov,cv);}
  }
  }
 /* seek: Ghost Rider = steel chain, red-hot behind the wheel; Doom = engraved iron rail with an energy channel */
 vec2 dspS=vec2(0.);
 if(abs(sq.x-32.)<.5&&sq.y>=0.&&rm<.5){float dyS=px0.y-sy;if(abs(dyS)<16.){float dl=abs(px0.x-pX);float at=sq.y;
   for(int j=0;j<2;j++){float tj=at-float(j)*.16;if(tj<0.)continue;float Rj=(8.+110.*sq.w)*(1.-pow(1.-clamp(tj/.7,0.,1.),2.5));float fade=(1.-smoothstep(.25,.8,tj))*smoothstep(0.,.04,tj);float wv=dl-Rj;float prof=wv*exp(-pow(wv/6.,2.))/6.;
    dspS+=vec2(sign(px0.x-pX)*prof*3.2,prof*1.6*sign(dyS+.01))*sq.z*fade*exp(-pow(dyS/9.,2.));}}}
 float dI=abs(ptr.z),dDir=ptr.z>=0.?1.:-1.,dSp=clamp(abs(kn.y)/400.,0.,1.);
 if(G&&abs(o6.w-32.)<.5&&dI>.01&&rm<.5){vec2 lq=px0-vec2(pX,sy+2.);float w=exp(-dot(lq*vec2(1.,1.3),lq*vec2(1.,1.3))/(30.*30.));dspS+=(vec2(n2(px0/2.6+vec2(tm*10.,0.)),n2(px0/2.6+vec2(5.,-tm*12.)))-.5)*4.5*w*dI*min(sq.z,1.5);}
 px=px0+dspS;PX=px;
 vec3 sCol=vec3(0.);float sCov=0.;vec3 sEm=vec3(0.);
 if(abs(px.y-sy)<70.&&px.x>x0-40.&&px.x<x1+40.){
  float dy=px.y-sy;float hx=trHeadX();float act=tr.w*(1.-smoothstep(.35,.75,tr.z));
  if(G){
   float u=px.x-x0;float P=12.;float m=floor(u/P);
   vec2 oc=vec2(x0+(m+.5)*P,sy);vec2 eq=(px-oc)/vec2(5.5,3.1);float e=length(eq);float ringD=abs(e-1.)*3.-.95;
   float capD=min(sdSeg(px,vec2(x0+m*P-3.4,sy),vec2(x0+m*P+3.4,sy)),sdSeg(px,vec2(x0+(m+1.)*P-3.4,sy),vec2(x0+(m+1.)*P+3.4,sy)))-1.05;
   float chD=min(ringD,capD);float inside=step(x0,px.x)*step(px.x,x1);
   sCov=clamp(.6-chD,0.,1.)*inside;
   float shv;float lc;if(ringD<capD){float v=clamp((e-1.)*3./.95,-1.,1.);shv=sqrt(1.-v*v)*(.65+.35*clamp(-dy/3.1,-1.,1.));lc=oc.x;}else{float v=clamp(dy/1.05,-1.,1.);shv=sqrt(1.-v*v)*(.75-.25*v);lc=x0+floor((u+P*.5)/P)*P;}
   float pl=smoothstep(pX+2.,pX-2.,px.x);
   float T=pl*(.21+.52*exp(-(pX-px.x)/55.)+.07*(fbm3(vec2(px.x/36.-tm*.12,1.))-.5));
   /* skip: links ignite one by one as the head passes and cool behind it */
   float th=trHeat(lc)*(1.-.92*smoothstep(pX-1.,pX+6.,lc))*min(sq.z,1.4);T=max(T,th*(.88+.1*h21(vec2(lc,2.))));
   float lkI=0.;if(abs(o6.w)<.5&&dI>.01){float al=(pX-lc)*dDir;float pop=pow(.5+.5*sin(tm*14.-al*.09+h21(vec2(lc,3.))*2.),6.);lkI=dI*smoothstep(-8.,0.,al)*exp(-max(al,0.)/(55.+90.*dSp))*min(sq.z,1.4);T=max(T,lkI*(.7+.12*pop+.06*h21(vec2(lc,5.))));}
   /* link ignition landing: a white-hot flare runs outward along the links from the wheel both ways, then cools over about 0.7 s */
   if(abs(o6.w)<.5&&sq.y>=0.&&abs(sq.x)<.5&&rm<.5){float at=sq.y;float dx=abs(lc-pX);float fr=(26.+120.*min(sq.w*2.,1.6))*(1.-pow(1.-clamp(at/.4,0.,1.),2.));float wv=exp(-pow((dx-fr)/14.,2.))*(1.-smoothstep(.6,1.,at))+smoothstep(fr+8.,fr-10.,dx)*exp(-max(at-.15,0.)/.55)*.85;float lf=wv*smoothstep(0.,.03,at)*min(sq.z,1.4);lkI=max(lkI,lf);T=max(T,lf*(.78+.1*h21(vec2(lc,5.))));}
   /* the bar itself burns: where (played part / trail behind the wheel / whole bar), how hard, how tall, in which style */
   float st=o1.x;float rgn=o1.w;float lcx=clamp(lc,x0,x1);
   float bm2=rgn<.5?step(lcx,pX)*(.3+.7*exp(-(pX-lcx)/340.)):rgn<1.5?step(lcx,pX)*exp(-(pX-lcx)/120.):(lcx<pX?.55+.45*exp(-(pX-lcx)/340.):.42);
   float bI=o1.y*bm2*inside*sq2.z;
   if(st>2.5){float tw=pow(h21(vec2(lc,9.)),3.)*(.5+.5*sin(tm*1.1*o2.y+h21(vec2(lc,4.))*6.3));T=max(T,bI*(.38+.16*fbm3(vec2(lc/24.-tm*.08*o2.y,3.)))+tw*.5*bI);}
   else if(st>.5&&st<1.5)T=max(T,bI*(.32+.16*fbm3(vec2(lc/20.-tm*.06*o2.y,3.))));
   else T=max(T,bI*.27);
   vec3 cold=vec3(.19,.18,.18)*(.3+.9*shv)+vec3(.35)*pow(shv,10.)*.6;
   float hot=smoothstep(.08,.26,T);
   sCol=mix(cold*.7,cold*.12,hot);sEm=grE(T*(.72+.34*shv))*hot;
   float halo=exp(-max(chD,0.)/3.5)*(1.-sCov)*inside;
   addE+=grE(T*.8)*halo*(.22+.6*lkI)*hot;
   light+=trHeat(px.x)*exp(-abs(dy)/14.)*.35;
   /* continuous bar fire rooted in the links: every link glows at its base, tongues vary and merge; low burn, taller only near the wheel and while hovering/dragging */
   if(rm<.5){float pm=smoothstep(pX+1.5,pX-1.5,px.x)*smoothstep(x0,x0+12.,px.x);float m=(rgn<.5?pm*(.42+.58*exp(-(pX-px.x)/340.)):pm*exp(-(pX-px.x)/130.))*min(sq2.z,1.5);
    if(abs(o6.w)<.5&&dI>.01)m*=1.-.85*dI*smoothstep(-10.,4.,(pX-px.x)*dDir)*exp(-max((pX-px.x)*dDir,0.)/120.);if(m>.01){float h=sy-2.-px.y;float nearW=exp(-max(pX-px.x,0.)/48.);
     float Lb=o1.z*(.7+.55*fbm3(vec2(px.x/26.-tm*.09*o2.y,4.)))*(.55+.45*m)*(.8+.3*o1.y);
     Lb+=(3.5+3.*kn.z)*nearW+2.5*kn.z*m;if(st>.5&&st<1.5)Lb*=.5;if(st>1.5&&st<2.5)Lb*=1.15;Lb=min(Lb,14.);
     if(st<2.5&&h>-3.&&h<Lb+3.){float u=max(h,0.)/Lb;float lx=px.x+o5.x*max(h,0.)*.9-tm*o5.x*14.;
      vec2 q=vec2(lx/(st>1.5?4.5:6.),(px.y+tm*24.*o2.y)/7.);vec2 w=vec2(fbm3(q*.5+vec2(0.,tm*.2*o2.y)),fbm3(q*.5+vec2(3.7,1.1)))-.5;q+=w*1.7*o5.y;
      float n=fbm(q*vec2(1.,.6));float v=1.-u*1.05+(n-.5)*(.5+1.6*u);float dsty=smoothstep(0.,.45,v)*smoothstep(-3.,0.,h);
      float base=exp(-pow(max(h,0.)/2.2,2.));float T=(.24+.36*clamp(v,0.,1.)*(.75+.5*n))*(.78+.3*o1.y)*(st>.5&&st<1.5?.8:1.);
      fd2=dsty*m;fc2=grE(T)*dsty*min(1.,m*1.5)*(1.-.45*base);
      haze=max(haze,m*.5*clamp(1.-h/(Lb*2.2),0.,1.));light+=m*.16*exp(-abs(dy)/14.);}
     addE+=grE(.34+.1*o1.y)*exp(-max(h+1.5,0.)/2.)*step(-4.,h)*m*.4;}}
   /* short flame wake only at the travelling head */
   if(act>.01&&rm<.5){float dir=sign(tr.y-tr.x+.001);float lx=px.x+dir*max(sy-px.y,0.)*.5;float al=(hx-lx)*dir;
    float env=smoothstep(-3.,3.,al)*(1.-smoothstep(4.,abs(sq.x-30.)<.5?26.+50.*sq.z:26.,al));float fl=.45+.75*n2(vec2(lx/4.5,tm*2.6));float am=act*env*fl;
    float h=sy-3.-px.y;float Lu=(3.+11.*am)*(abs(sq.x-30.)<.5?(1.+1.8*sq.w)*min(sq.z,1.6):1.);float sv=h>0.?1.-pow(clamp(h/Lu,0.,1.),1.5):clamp(1.-(px.y-sy+3.)/4.,0.,1.);
    fuel=max(fuel,sv*am*.95);haze=max(haze,am*clamp(1.-h/(Lu*2.),0.,1.));}
  }else{
   float inside=step(x0-3.,px.x)*step(px.x,x1+3.);
   float railD=sdRR(px,vec2((x0+x1)*.5,sy),vec2(sk.z*.5+3.,6.),3.5);
   sCov=clamp(.5-railD,0.,1.);
   float v=clamp(dy/6.,-1.,1.);float bev=sqrt(max(0.,1.-v*v));
   vec2 vr=vor(px/4.+3.);
   vec3 rc=vec3(.15,.168,.162)*(.5+.7*(-v)*bev+.2)*(.86+.28*vr.x*vr.x)+vec3(.4)*pow(max(0.,-v),8.)*.4;
   rc*=1.-.5*(1.-smoothstep(0.,1.3,-railD));
   /* channel: cut 2 px half-width, lit from inside; the upper lip overhangs and catches a rim of light */
   float cw=2.5;float inC=1.-smoothstep(cw-.4,cw+.3,abs(dy));
   float lipT=1.-smoothstep(.0,.7,abs(dy+cw+.5));float lipB=1.-smoothstep(.0,.7,abs(dy-cw-.5));
   rc=mix(rc,vec3(.004,.007,.006),inC);rc+=vec3(.14,.15,.145)*lipT*.8;rc*=1.-.45*lipB;
   /* rivets on the rail every 40 px, above and below the channel */
   float rxp=x0+20.+floor((px.x-x0)/40.)*40.;float rvd=min(length(px-vec2(rxp,sy-4.4)),length(px-vec2(rxp,sy+4.4)));float rv=1.-smoothstep(.8,1.3,rvd);
   rc=mix(rc,vec3(.24,.26,.255)*(.6+.5*smoothstep(sy+4.,sy-4.,px.y)),rv*inside);
   float pl=smoothstep(pX+1.5,pX-1.5,px.x)*inside;
   float flow=.72+.28*fbm3(vec2(px.x/22.-tm*.6,1.3));
   float spdD=clamp(abs(kn.y)/220.,0.,1.);
   float E=pl*(.42+.3*exp(-(pX-px.x)/90.))*flow*sq2.z;
   float sg=trHeat(px.x)*sq.z;
   float pk=exp(-pow((px.x-hx)/22.,2.))*act*sq.z;
   float dal=(pX-px.x)*dDir;float dg=abs(o6.w)<.5?max(spdD,dI*.8)*exp(-max(dal,0.)/(90.+120.*spdD))*smoothstep(-3.,3.,dal)*(.35+.65*pow(.5+.5*sin(dal*.22-tm*30.),3.))*2.:spdD*exp(-max(pX-px.x,0.)/50.)*smoothstep(pX+3.,pX-3.,px.x)*.5;
   E=max(E,max(sg*1.2,max(pk*2.6,dg*2.)));
   float core=exp(-dy*dy/1.1);float side=exp(-abs(dy)/.9)*inC;float under=(1.-smoothstep(0.,1.2,abs(dy+cw-.3)))*inC;
   sCol=rc;sEm=(bbF(.38+.4*min(E,1.4))*core*1.15+bbF(.36)*side*.5+bbF(.4)*under*.35)*E;
   float rflash=max(trHeat(rxp)*1.2,spdD*exp(-max(pX-rxp,0.)/55.)*step(rxp,pX+3.)*1.6);
   sEm+=bbF(.5+.2*rflash)*rv*rflash*1.3*inside;addE+=bbF(.45)*exp(-rvd/2.)*rflash*.25*(1.-rv)*inside;
   float bl=max(pk*1.3,max(dg*.8,sg*.35));addE+=bbF(.45+.3*E)*exp(-abs(dy)/6.)*E*.07*(1.-sCov)*inside+bbF(.5)*exp(-abs(dy)/9.)*bl*.35*inside;
   light+=(sg*.4+pk*.6)*exp(-abs(dy)/12.);
   addE+=(bbF(.85)*exp(-length(px-vec2(hx,sy))/4.5)*.9+bbF(.55)*exp(-abs(px.x-hx)/26.)*exp(-abs(dy)/9.)*.5)*act;
  }
  /* knob */
  vec2 q=px-vec2(kn.x,sy);float r=length(q);float R0=(G?9.+2.5*kn.z:11.+3.*kn.z);float kc=clamp(R0+.5-r,0.,1.);
  float spd=clamp(abs(kn.y)/420.,0.,1.);
  if(G){
   float ka=max(spd*.55*(1.-act),kn.z*.0)*(o1.x>2.5?.6:1.);
   if(ka>.003&&rm<.5){vec2 lp=px;lp.x+=sign(kn.y)*max(sy-px.y,0.)*.55*spd;float a2;float f=fuelCirc(lp,vec2(kn.x,sy),R0-1.,3.5,4.+20.*ka,4.,a2);fuel=max(fuel,fz(ka)*f);haze=max(haze,ka*fuelCirc(lp,vec2(kn.x,sy),R0,8.,16.+40.*ka,4.,a2));light+=ka*exp(-max(r-R0,0.)/18.)*.7;}
   float Th=.5+.05*sin(tm*1.1)+.18*spd+.08*kn.z+.2*act;
   vec3 kcol,kem;
   if(o2.x<.5){
    float ang=atan(q.y,q.x)-kn.w;float sp=1.-smoothstep(.55,1.25,abs(mod(ang+.6283,1.2566)-.6283)*r);
    float tyre=smoothstep(R0-3.4,R0-2.4,r);float hub=1.-smoothstep(1.8,2.8,r);
    kcol=vec3(.06,.042,.035)*(1.-.4*q.y/R0);
    kem=grE(Th)*sp*(1.-tyre)*smoothstep(2.,3.5,r)+grE(Th+.15)*hub+grE(Th*.82)*(1.-smoothstep(.3,1.1,abs(r-(R0-1.))));
    kcol+=vec3(.2,.18,.17)*tyre*pow(max(0.,-q.y/R0),3.)*.6;
   }else if(o2.x<1.5){
    /* chain hook: forged, latched over the chain, glowing from the heat it carries */
    float s=1.22+.15*kn.z;vec2 hq=q/s;vec2 cq=hq-vec2(0.,1.9);float ha=atan(cq.y,cq.x);
    float gap=step(-1.5708,ha)*step(ha,-.25);float th=ha>-.25?mix(.45,1.55,smoothstep(-.25,.9,ha)):1.55;
    float dH=gap>.5?length(cq-4.3*vec2(cos(-.25),sin(-.25)))-.45:abs(length(cq)-4.3)-th;
    dH=min(dH,length(cq-vec2(0.,-4.3))-1.55);
    float dE=abs(length(hq-vec2(0.,-6.3))-2.3)-.85;float dS=sdSeg(hq,vec2(0.,-4.2),vec2(0.,-2.6))-1.05;
    float dk=min(dH,min(dE,dS))*s;kc=clamp(.5-dk,0.,1.);
    float ins=clamp(-dk/1.6,0.,1.);float lit=.55+.45*clamp(-cq.y/4.3,-1.,1.);
    kcol=vec3(.16,.15,.145)*(.4+.6*lit)*(1.-.5*ins);
    kem=grE(Th*(.85+.25*ins)+.04*n2(hq*2.+tm*.4))*(.5+.6*ins)*smoothstep(-8.,4.,hq.y);
    addE+=grE(.45)*exp(-max(dk,0.)/3.5)*(1.-kc)*.2;
   }else{
    /* plain ember: a single live coal, crust split by glowing cracks */
    float Rc=R0-1.2;kc=clamp(Rc+.5-r,0.,1.);vec2 vr=vor(q/3.1+vec2(kn.w*.05,0.)+7.);float ck=1.-smoothstep(.02,.13,vr.y-vr.x);
    float Tc=.44+.06*sin(tm*.8)+.16*spd+.2*act;float ny=q.y/max(Rc,1.);
    kcol=vec3(.05,.035,.03)*(1.-.45*ny)*(.7+.5*vr.x);
    kem=grE(Tc)*ck*(.6+.4*(1.-r/Rc))+grE(Tc*.8)*pow(1.-clamp(r/Rc,0.,1.),2.)*.55+grE(Tc*.9)*(1.-smoothstep(.3,1.2,abs(r-Rc+.6)))*.45;
   }
   sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
   addE+=bbF(.5)*exp(-max(r-R0,0.)/5.)*(1.-kc)*.18;
  }else{
   float ny=q.y/max(r,1.);float tor=clamp((r-(R0-2.4))/2.4,-1.,1.);float bev=sqrt(max(0.,1.-tor*tor));
   vec2 kv=vor(q/2.6+7.);vec3 kcol=vec3(.15,.165,.16)*(.86+.28*kv.x*kv.x)*(.55+.7*(-ny)*bev+.25)+vec3(.3)*pow(max(0.,-ny*bev),6.)*.5;
   float ang=atan(q.y,q.x)-kn.w*.35;float seg=TAU/6.;float id=floor((ang+seg*.5)/seg);float ca=id*seg;vec2 tg=vec2(-sin(ca),cos(ca)),rdv=vec2(cos(ca),sin(ca));vec2 lp=vec2(dot(q,tg),dot(q,rdv)-7.9);
   float mk=1.-smoothstep(.3,.75,runeD(lp/.78,id+3.)*.78);
   float act2=max(clamp(abs(kn.y)/220.,0.,1.),act)*.8+kn.z*.25;
   float well=1.-smoothstep(4.,5.,r);float core=1.-smoothstep(2.6,3.6,r);
   kcol=mix(kcol,vec3(.006),well*(1.-core));kcol=mix(kcol,vec3(.008),mk*.8);kcol+=vec3(.12)*(1.-smoothstep(.3,.8,abs(r-5.1)))*max(0.,ny);
   float cg=.48+.05*sin(tm*1.57)+.25*act2;
   vec3 kem=bbF(cg)*core+bbF(cg*.8)*well*(1.-core)*.35*(.5+.5*smoothstep(2.,4.5,r))+bbF(.36+.3*act2)*mk*(.12+act2*1.6+o4.w*.5);
   sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
   addE+=bbF(.5)*exp(-max(r-4.,0.)/4.)*(1.-kc)*.25*cg+bbF(.5)*exp(-max(r-R0,0.)/5.)*(1.-kc)*act2*.35;
  }
 }
 px=px0;PX=px0;shk+=dspS*2.5+dsp;
 /* ambient idle smoke: Doom = dark curling smoke shot through with green light; Ghost Rider = faint wisps lit from below */
 float smA=0.;vec3 smC=vec3(0.),smE=vec3(0.);
 if(smk&&px.y>sy-110.){
  float inb=smoothstep(x0-6.,x0+30.,px.x)*smoothstep(x1+6.,x1-30.,px.x);float abv=max(sy-px.y,0.);
  float S,core;
  if(G){
   /* Ghost Rider: a thin grey wisp off the hot end by the wheel, faint wisps off the burning chain and the controls */
   float ws=exp(-abs(px.x-(pX-5.+3.*sin(abv*.12-tm*.6)))/(4.5+abv*.12))*exp(-abv/30.)*smoothstep(sy+3.,sy-2.,px.y);
   float bs=exp(-abv/16.)*smoothstep(sy+6.,sy-1.,px.y)*smoothstep(pX+10.,pX-30.,px.x)*(o1.w<.5?.35+.4*exp(-max(pX-px.x,0.)/300.):.6*exp(-max(pX-px.x,0.)/130.))*sq2.z;ws*=sq2.z;
   S=max(srcS*.5,max(bs*.8,ws*1.6));core=0.;
   if(S>.004){
    vec2 q=vec2((px.x+o5.x*abv*.8-tm*o5.x*12.)/16.,(px.y+tm*10.*o2.y)/20.);vec2 w=vec2(fbm3(q*.6+vec2(0.,tm*.05)),fbm3(q*.6+vec2(5.2,1.3-tm*.05)));q+=(w-.5)*2.*o5.y;
    float n=fbm3(q);float cap=smoothstep(sy-80.,sy-30.,px.y);float dens=clamp(smoothstep(.3,.72,n)*S*amt*cap*1.4,0.,1.);
    smC=vec3(.36,.335,.31)*(.65+.55*n);smA=dens*.5*o3.x;smE=bbF(.28)*dens*exp(-abv/8.)*.12*o3.x;
    /* black smoke: heavier soot rolling off the fire, lit warm from underneath */
    if(o5.z>.01){float n3=fbm3(q*.55+vec2(7.1,-tm*.04));float d2=clamp(smoothstep(.38,.75,n3)*S*cap*1.9*o5.z,0.,1.);vec3 sc=vec3(.025,.02,.018)*(.6+.8*n3);
     smC=mix(smC,sc,d2/max(smA+d2,1e-3));smA=max(smA,d2*.85);smE+=bbF(.3)*d2*exp(-abv/7.)*.1;}
    /* faint warm haze above the bar */
    float wm=exp(-abv/14.)*smoothstep(sy+2.,sy-3.,px.y)*smoothstep(pX+20.,pX-40.,px.x)*(o1.w<.5?.5+.5*exp(-max(pX-px.x,0.)/260.):exp(-max(pX-px.x,0.)/130.));
    smE+=bbF(.38)*wm*amt*.16*o3.z;haze=max(haze,o3.z*amt*.55*wm);}
  }else{
   /* Doom: soft low-frequency charcoal volumes hugging the rail and controls, thin green filaments and inner glow inside */
   float bw=.5+.35*smoothstep(pX+10.,pX-10.,px.x)+.5*exp(-abs(px.x-pX)/60.);
   float bs=exp(-abv/(Hs*.9))*smoothstep(sy+9.,sy-1.,px.y)*inb*bw*sq2.z;S=max(srcS,bs);core=clamp(max(srcH,bs*exp(-abv/6.)),0.,1.);
   if(S>.004){
    float drift=o4.z;vec2 q=vec2((px.x+o5.x*abv*.9-tm*o5.x*10.)/58.,(px.y+tm*drift)/30.);
    vec2 w=vec2(fbm3(q*.7+vec2(0.,tm*.03)),fbm3(q*.7+vec2(5.2,1.3-tm*.03)));q+=(w-.5)*1.8*o5.y;
    float n=fbm3(q);float cap=smoothstep(sy-36.-2.*Hs,sy-10.-Hs,px.y);
    float body=smoothstep(.28,.62,n);float dens=clamp(body*S*amt*cap*2.,0.,1.);float inner=smoothstep(.58,.82,n);
    float rim=smoothstep(.24,.4,n)*(1.-smoothstep(.4,.62,n))*.6;
    float f2=fbm3(q*vec2(1.6,2.4)+vec2(3.1,-tm*.04));float fil=pow(max(0.,1.-abs(2.*f2-1.)),10.)*smoothstep(.5,.75,n)*.7*o6.y;
    float Sa=clamp(S*cap*1.6,0.,1.)*min(amt,.62)*1.3;vec3 gC=vec3(.05,.75,.36);smC=vec3(0.);
    if(o4.y<.5){smC=vec3(.03,.17,.095)*(.45+.9*n);smA=dens*.55;smE=gC*(inner*.6+fil*.8+rim*.25+core*.15)*Sa;}
    else if(o4.y<1.5){smC=vec3(.05,.066,.058)*(.45+.9*n);smA=dens*.72;smE=gC*(inner*.3+fil*.8+rim*.2)*Sa*.85;}
    else{smC=vec3(.006,.008,.007);smA=dens*.9;float rl=smoothstep(.22,.32,n)*(1.-smoothstep(.32,.46,n));smE=vec3(.04,.62,.3)*(rl*.9+fil*.35+core*inner*.35)*Sa;}
   }
  }
 }
 /* Doom hand blast: a turbulent beam of green energy is thrown across the face from one end, dark smoke rolling off it; it never leaves the control's margin */
 if(!G&&rm<.5){for(int i=0;i<16;i++){vec4 E=bE[i];if(abs(E.x-2.)>.5||E.y<0.)continue;vec4 R=bR[i];if(R.z<=0.)continue;vec4 G4=bG[i],H4=bH[i];float ta=E.y-.03;if(ta<0.||ta>1.)continue;
  float kind=bB[i].w;vec2 hs=R.zw*.5,c=R.xy+hs;bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;float ds=circ?length(PX-c)-rad:sdRR(PX,c,hs,bA[i].x);float mg=kind<.5?12.:8.;if(ds>mg)continue;
  float sd=E.z>=0.?1.:-1.;float W=circ?rad*2.:R.z;float hh=circ?rad:hs.y;bool smc=kind>2.5&&R.z<80.;bool pan=smc&&R.z>R.w*1.2;vec2 o=vec2(c.x-sd*(W*.5-(circ?3.:smc?4.:6.)),pan?c.y+2.:c.y+hh*(circ?.15:smc?.08:.6));vec2 dir=vec2(sd,0.);float RL=(W-(circ?6.:smc?8.:13.))*min(1.,.8+.2*G4.y);
  vec2 v=PX-o;float al=dot(v,dir);float pp=v.y;
  float L=RL*(1.-pow(1.-clamp(ta/.22,0.,1.),2.));float env=smoothstep(0.,.04,ta)*exp(-max(ta-.2,0.)/(smc?.7:.5));float u=clamp(al/RL,0.,1.);float sd2=float(i)*5.3;
  pp+=((fbm3(vec2(al/14.-ta*5.,sd2))-.5)*min(hh*.3,5.)*u+(n2(vec2(al/5.-ta*9.,sd2+2.))-.5)*1.5*u)*H4.x;
  float w=min(hh*mix(smc?.42:.3,smc?.24:.14,u),pan?3.4:circ||smc?99.:4.5)*H4.y;float n=fbm3(vec2(al/10.-ta*6.,pp/5.)+sd2);
  float body=smoothstep(.15,.65,n+.55-abs(pp)/(w*1.5))*smoothstep(L+10.,L-10.,al+(n-.5)*16.)*smoothstep(-6.,3.,al);
  float core=exp(-pow(pp/(w*(smc&&!pan?.6:.42)),2.))*smoothstep(L,L-(smc?10.:20.),al)*(.7+.6*n);
  float f2=fbm3(vec2(al/12.-ta*4.,pp/3.)+sd2+9.);float fil=pow(max(0.,1.-abs(2.*f2-1.)),14.)*body;
  float sm=smoothstep(.4,.72,fbm3(vec2(al/18.-ta*2.5,pp/9.-ta)+sd2+4.))*exp(-abs(pp)/(w*1.6+5.*u))*smoothstep(-4.,14.,al)*smoothstep(L+20.,L-8.,al);
  float ev=env*(1.-smoothstep(.7,1.,ta));float cm=(1.-smoothstep(-2.5,0.,ds))*smoothstep(sy+5.,sy+11.,PX.y)*(pan?smoothstep(c.y-5.,c.y-2.,PX.y)*(1.-smoothstep(c.y+5.,c.y+7.,PX.y)):circ||smc?1.:smoothstep(c.y+3.,c.y+7.5,PX.y))*smoothstep(-2.,4.,al)*(1.-smoothstep(RL-6.,RL+2.,al));
  float fl=exp(-length(PX-o-dir*3.)/(4.+hh*(smc?.45:.2)))*smoothstep(0.,.03,ta)*(exp(-ta/.12)+(smc?.35*exp(-ta/.4):0.));
  engA=max(engA,sm*.62*ev*min(G4.w,1.5)*cm);float bS=smc&&!pan?1.9:1.;engE+=fxCol((vec3(.06,.8,.4)*(body*.45*bS+fil*1.1*bS)+vec3(.55,1.,.72)*core*(smc?1.6:.9)*bS*G4.z)*ev*(1.-.5*sm)*min(G4.x,1.7)*cm+vec3(.6,1.,.75)*fl*1.2*G4.z*cm,bI[i]);}}
 /* the wider effect library: each control's effect is drawn around its own outline (plate, ring, disc or flush cell), so it adapts to every layout */
 for(int i=0;i<16;i++){vec4 E=bE[i];if(E.x<9.5||E.x>29.5||E.y<0.)continue;vec4 R=bR[i];if(R.z<=0.)continue;vec4 B=bB[i];float kind=B.w;
  vec2 hs=R.zw*.5,c=R.xy+hs;vec4 G4=bG[i],H4=bH[i],I4=bI[i];float St=G4.x,Rc=G4.y,Gl=G4.z,Sm=G4.w;float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;
  bool circ=kind>.5&&kind<2.5;float rad=kind>.5&&kind<1.5?hs.x-3.5:hs.x;
  vec2 q=PX-c;float ds=circ?length(q)-rad:sdRR(PX,c,hs,bA[i].x);
  if(ds>48.)continue;
  vec2 ip=circ?c:R.xy+vec2(B.x,hs.y);
  vec3 eA=vec3(0.),eS=vec3(0.);float cS=0.;vec3 tn=vec3(1.);float topY=circ?c.y-sqrt(max(rad*rad-q.x*q.x,0.)):R.y;
  float cl2=smoothstep(sy+3.,sy+12.,PX.y);
  /* containment: every effect stays on its own control plus a small margin (8 px on cells and rings, 12 px on plates) and never reaches the timeline */
  float mg=kind<.5?12.:8.;float cm=(1.-smoothstep(mg*.45,mg,ds))*smoothstep(sy+5.,sy+11.,PX.y);
  float fu0=fuel,hz0=haze,ea0=engA,li0=light;vec3 ee0=engE;vec2 sh0=shk;
  float mn=circ?rad:min(hs.x,hs.y);vec2 qn=circ?q/rad:q/hs;float th=atan(qn.y,qn.x);float inF=1.-smoothstep(-1.5,.5,ds);
  if(act<10.5){
   /* hellfire ring: flame catches at the press point and runs both ways round the outline, licking up off the edge, then dies back to a scorched rim */
   float a0=circ?-PI*.5:atan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(mod(th-a0+PI,TAU)-PI)/PI;
   float spd=H4.y;float trv=1.-pow(1.-clamp(at*spd/.34,0.,1.),2.);float lit=smoothstep(trv+.1,trv-.03,da);
   float env=lit*smoothstep(0.,.04,at)*(1.-smoothstep(.75,1.3,at*(.45+.55*spd)));float frt=exp(-pow((da-trv)/.045,2.))*(1.-smoothstep(.3,.5,at*spd))*smoothstep(0.,.03,at)*(1.-smoothstep(.7,.95,trv));
   float up=smoothstep(c.y+mn*.2,c.y-mn*.9,PX.y);float Lu=(1.5+(mg-.5)*clamp(H4.x,0.,2.)*.5)*(.15+.85*up)*min(St,1.3);
   float tong=.55+.7*fbm3(vec2(PX.x/4.+float(i)*3.,at*3.-PX.y/5.));
   float f=(ds>0.?1.-pow(clamp(ds/max(Lu,.5),0.,1.),1.1):smoothstep(-1.5,0.,ds))*max(env*tong*(.35+.65*up),frt*.9)*min(St,1.5);
   if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.7);
   vec2 vrh=vor(PX/3.2+float(i));float crh=1.-smoothstep(.02,.09,vrh.y-vrh.x);eS+=bbF(.34+.25*frt+.1*env*tong)*exp(-max(-ds,0.)/1.6)*(env*.55*tong+frt*1.2)*min(St,1.5)+bbF(.4)*crh*exp(-max(-ds,0.)/4.)*env*.6;
   cS+=.35*exp(-max(-ds,0.)/3.)*lit*smoothstep(.2,.6,at);
   eA+=bbF(.8)*frt*exp(-max(ds,0.)/2.5)*.6*Gl;light+=env*.45*Gl*exp(-max(ds,0.)/40.);
  }else if(act<11.5){
   /* exhaust backfire: flame barks out of the end of the control and blasts across its face, each pop with a muzzle flash and a spit of soot */
   float W=circ?rad*2.:R.z;vec2 o=circ?c-vec2(sd*rad*.92,-rad*.25):vec2(sd>0.?R.x+3.:R.x+R.z-3.,c.y+hs.y*.3);
   vec2 dir=normalize(vec2(sd,-.04-.05*H4.y));vec2 v=PX-o;float al0=dot(v,dir);float cu=H4.y*max(al0,0.)*max(al0,0.)/(W*7.);
   vec2 v2=v+vec2(0.,cu);float al=dot(v2,dir);float pp=dot(v2,vec2(-dir.y,dir.x));float np=floor(H4.x+.5);
   for(int j=0;j<4;j++){if(float(j)>=np)break;float tj=at-float(j)*.26;if(tj<0.)continue;
    float env=smoothstep(0.,.015,tj)*exp(-tj/.3);float Lj=W*(.6+.35*Rc)*(1.-exp(-tj/.045))*(1.-.12*float(j))*(.3+.6*min(St,1.6));float u=clamp(al/max(Lj,1.),0.,1.);float wj=(2.3+max(al,0.)*.24)*(.7+.3*clamp(mn/18.,0.,1.5));
    float nz=.7+.6*n2(vec2(al/4.-tj*30.,float(j)+float(i)));
    float f=exp(-pow(pp/wj,2.))*pow(1.-u,.7)*smoothstep(-2.,1.,al)*smoothstep(Lj,Lj-6.,al)*env*1.6*min(St,1.5)*nz;if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.7);
    float jet=exp(-pow(pp/(wj*.55),2.))*pow(1.-u,1.4)*smoothstep(-2.,1.5,al)*step(al,Lj)*env*nz;eA+=bbF(.5+.4*(1.-u))*jet*1.8*min(St,1.5)+bbF(.9)*exp(-length(v)/((2.4+1.2*Rc)*(.5+.5*min(St,1.6))))*env*min(St,1.5)*Gl;eS+=bbF(.55)*exp(-pow(pp/(wj*1.4),2.))*smoothstep(-2.,1.,al)*step(al,Lj)*(1.-u)*env*.5;light+=env*.55*Gl*exp(-length(v)/50.);
    float soot=smoothstep(.05,.25,tj)*exp(-max(tj-.25,0.)/.35)*smoothstep(.45,.7,fbm3(v2/5.+vec2(-tj*3.,float(j))))*exp(-pow(pp/(wj*2.2),2.))*smoothstep(0.,6.,al)*(1.-smoothstep(Lj*.6,Lj*1.1,al));engA=max(engA,soot*.35*min(Sm,1.5));}
   cS+=.3*exp(-length(PX-o)/6.)*smoothstep(0.,.1,at);
  }else if(act<12.5){
   /* heat shockwave: the ripple is a refraction of the control's own surface (dsp, above); here only the heat it leaves */
   float hz=exp(-max(ds,0.)/5.)*smoothstep(0.,.2,at)*exp(-max(at-.3,0.)/(.3+.7*H4.y));haze=max(haze,hz*.8*H4.y*min(St,1.5));
   float dI=length(PX-ip);float mR=(circ?rad*2.:max(R.z,R.w*1.6))*(.6+.5*Rc);float nr=floor(H4.x+.5);float lens=0.;
   for(int j=0;j<3;j++){if(float(j)>=nr)break;float tj=at-float(j)*.17;if(tj<0.)continue;float Rj=mR*(1.-pow(1.-clamp(tj/.8,0.,1.),2.2));float fade=(1.-smoothstep(.3,.9,tj))*smoothstep(0.,.05,tj);float wl=4.+2.*Rc;float wv=dI-Rj;lens+=-(1.-2.*wv*wv/(wl*wl))*exp(-pow(wv/wl,2.))*fade*(1.-.22*float(j));}
   float aft=smoothstep(.03,.2,at)*exp(-max(at-.45,0.)/(.2+.6*H4.y))*(.5+.5*H4.y)*inF;lens+=((fbm3(PX/3.5+vec2(0.,at*9.))-.5)*2.2+(fbm3(PX/8.+vec2(at*4.,3.))-.5)*1.2)*aft;
   float rimE=smoothstep(0.,.04,at)*exp(-max(at-.08,0.)/.4)*min(St,1.5);eS+=bbF(.42+.12*exp(-at/.15))*exp(-pow((ds+.6)/1.3,2.))*rimE*1.3*(.75+.5*n2(vec2(th*8.,at*10.)));eA+=bbF(.4)*exp(-max(ds,0.)/2.5)*step(0.,ds)*rimE*.4*Gl;
   tn=vec3(1.+.75*lens*min(St,1.5));eS+=(bbF(.36)*max(lens,0.)*.22+vec3(.05,.035,.02)*abs(lens))*inF*min(St,1.5)*(1.-.85*aft);
   float wbE=smoothstep(.05,.18,at)*exp(-max(at-.35,0.)/(.25+.4*H4.y))*min(St,1.5)*(.6+.4*H4.y)*inF;float bnd=sin(PX.y*1.1+at*34.+sin(PX.x*.21)*2.+(fbm3(PX/6.)-.5)*4.);eS+=bbF(.4)*pow(max(bnd,0.),4.)*wbE*.26*(.5+fbm3(PX/9.+at*2.));tn*=1.+.18*bnd*wbE;
   float swp=clamp((at-.04)/.5,0.,1.);float xs=circ?c.x+rad*(2.*swp-1.):R.x+R.z*swp;float lnE=smoothstep(0.,.05,at-.04)*(1.-smoothstep(.45,.6,at));float lq=(PX.x-xs+3.*sin(PX.y*.2+at*14.))/3.2;
   eS+=(bbF(.5)*exp(-lq*lq)*1.1+bbF(.4)*exp(-abs(lq)/3.)*.35)*lnE*inF*min(St,1.5)*(.8+.4*n2(vec2(PX.y*.4,at*12.)));
   eS+=bbF(.36)*exp(-at/.18)*smoothstep(0.,.03,at)*inF*.35*min(St,1.5);light+=exp(-at/.2)*.35*Gl*exp(-max(ds,0.)/30.);
  }else if(act<13.5){
   /* flame wipe: a ragged burning front crosses the face like burning paper: a glowing edge, low flames riding it, char and cooling embers behind */
   float spd=H4.x;float W=circ?rad*2.:R.z;float xa=circ?c.x-rad:R.x;float u=clamp(at*spd/.55,0.,1.2);float fx=sd>0.?xa-4.+(W+10.)*u:xa+W+4.-(W+10.)*u;
   float nF=fbm3(vec2(PX.y/6.,at*1.4+float(i)))-.5;float nF2=n2(PX*.4+float(i))-.5;
   float beh=(sd>0.?fx-PX.x:PX.x-fx)+nF*13.+nF2*3.+(PX.y-c.y)*.55;float env=smoothstep(0.,.04,at)*(1.-smoothstep(.6/spd,.85/spd,at));
   float rim=exp(-pow(beh/1.1,2.))*inF*env;float glow=exp(-pow((beh-2.5)/3.5,2.))*inF*env;
   float h=topY-PX.y;float Lw=min(mg-1.,(3.+6.*H4.y)*min(St,1.5));float lick=exp(-pow((beh+1.)/(3.+2.*H4.y),2.))*env*(.55+.7*n2(vec2(PX.x/3.,at*9.)));
   float f=lick*(h>0.?1.-pow(clamp(h/Lw,0.,1.),1.2):inF*.35*smoothstep(.45,.8,n2(PX*.5+at*4.)))*(.9+.2*H4.y)*min(St,1.8);if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.6);
   float burnt=smoothstep(0.,7.,beh)*inF;float cool=exp(-max(at-.4,0.)/1.);vec2 vr=vor(PX/3.6+float(i));float cr=1.-smoothstep(.02,.08,vr.y-vr.x);
   cS+=.5*burnt*(1.-smoothstep(1.6,3.2,at))*min(1.,.3+.7*St);eS+=(bbF(.3+.18*cool)*cr*burnt*cool*.6*exp(-max(beh-6.,0.)/14.)*(.3+.7*smoothstep(.35,.7,fbm3(PX/8.)))+(bbF(.5)*rim*1.1+bbF(.4)*glow*.45))*(.1+.9*min(St,2.));
   light+=env*.45*Gl*exp(-abs(PX.x-fx)/40.)*exp(-max(ds,0.)/30.);
  }else if(act<14.5){
   /* molten drip: glowing beads swell on the lower lip, stretch into a necked teardrop, let go and fall a short way, cooling as they go */
   float nd=floor(H4.x+.5);float vis=H4.y;float Wd=circ?rad*1.2:R.z-14.;float sc=.55+.45*clamp(mn/18.,0.,1.);
   for(int j=0;j<7;j++){if(float(j)>=nd)break;float fj=float(j);float hj=h21(vec2(fj,float(i)*3.1));
    float xj=c.x+(nd>1.5?(fj/(nd-1.)-.5)*Wd:0.)+(hj-.5)*5.;float yb=circ?c.y+sqrt(max(rad*rad-(xj-c.x)*(xj-c.x),0.))-1.:R.y+R.w-1.;
    float tj=(at-.12*hj-fj*.08)*vis;if(tj<0.)continue;float form=smoothstep(0.,.4,tj);float st=smoothstep(.3,.9,tj);float fall=max(tj-(1.+.25*hj),0.);
    float yD=yb+1.+(2.5+3.*Rc)*sc*st+(mg+6.)*min(fall*fall*6.,1.6);float rB=(1.3+1.3*form)*sc;
    vec2 dq=PX-vec2(xj,yD);float ell=length(vec2(dq.x*(1.+.35*clamp(-dq.y/rB,0.,2.)),dq.y*(.5-.14*st)))-rB;
    float neckW=mix(.9,.25,st)*sc;float dN=fall>0.?9.:sdSeg(PX,vec2(xj,yb),vec2(xj,yD-rB))-neckW;
    float dS=length((PX-vec2(xj,yb+.5))*vec2(.7,1.2))-(1.+1.3*form)*sc*(1.-.4*st);
    float dm=min(min(ell,dS),dN);float m=1.-smoothstep(-.6,.6,dm);float core=1.-smoothstep(-rB*.9,0.,ell);
    float T=(.62-.26*smoothstep(0.,.6,fall))*(.78+.3*core)*(.85+.15*clamp(dq.y/rB+.5,0.,1.));float fz2=1.-smoothstep(mg*.55,mg,yD-yb);
    eA+=(bbF(T)*m*(.95+.45*core)+bbF(T*.75)*exp(-max(dm,0.)/2.2)*.5*Gl)*fz2*min(St,1.6);}
   eS+=bbF(.4)*smoothstep(c.y,c.y+mn,PX.y)*exp(-max(-ds,0.)/2.5)*smoothstep(0.,.2,at)*exp(-max(at-.9,0.)/.8)*.9*min(St,1.5);
   light+=smoothstep(0.,.2,at)*exp(-max(at-.8,0.)/.8)*.25*Gl*exp(-max(ds,0.)/30.);
  }else if(act<15.5){
   /* spark grinder: a white-hot contact point drags along the edge, cutting a glowing line; the sparks are thrown by the particle layer */
   float u=clamp(at/.8,0.,1.);vec2 cp,cs;
   if(circ){float a0=-PI*.5-sd*.5,a1=a0+sd*H4.y*u*2.4*(.3+.55*min(St,1.6));cp=c+rad*vec2(cos(a1),sin(a1));float aa=atan(q.y,q.x);float lo=min(a0,a1),hi=max(a0,a1);float am=mod(aa-lo+PI,TAU)-PI;
     float onArc=step(0.,am)*step(am,hi-lo);float tpass=(hi-lo)>1e-3?(sd>0.?am:(hi-lo)-am)/(hi-lo)*u*.8:0.;eS+=bbF(.62*exp(-max(at-tpass,0.)/.35))*exp(-pow((length(q)-rad+1.)/1.,2.))*onArc*St;}
   else{float xs=clamp(ip.x,R.x+8.,R.x+R.z-8.);float xe=clamp(xs+sd*H4.y*R.z*.5*u*(.3+.55*min(St,1.6)),R.x+8.,R.x+R.z-8.);cp=vec2(xe,R.y+1.);float lo=min(xs,xe),hi=max(xs,xe);
     float onL=smoothstep(lo-1.,lo,PX.x)*smoothstep(hi+1.,hi,PX.x);float tpass=abs(PX.x-xs)/max(abs(xe-xs),1.)*u*.8;eS+=bbF(.62*exp(-max(at-tpass,0.)/.35))*exp(-pow((PX.y-(R.y+1.6))/1.4,2.))*onL*St*1.4;}
   float env=smoothstep(0.,.04,at)*(1.-smoothstep(.75,.95,at));float dc=length(PX-cp);
   eA+=bbF(1.)*exp(-dc/(1.6+1.4*min(St,1.6)))*env*2.*min(St,1.5)+bbF(.6)*exp(-dc/(4.+5.*min(St,1.6)))*env*.7*Gl*min(St,1.5);light+=env*.7*Gl*exp(-dc/45.);
  }else if(act<16.5){
   /* cinder spiral: embers wind round the control on a tightening helix, passing behind it and in front of it, lifting on the heat */
   float turns=H4.x;float env=smoothstep(0.,.12,at)*(1.-smoothstep(1.3,1.8,at));float u=clamp(at/1.25,0.,1.);float ex=circ?rad:hs.x,ey=circ?rad:hs.y;
   for(int j=0;j<22;j++){float fj=float(j);float hj=h21(vec2(fj,float(i)+5.));float h2=h21(vec2(fj,9.3));float uj=clamp(u*1.15-hj*.12+.05,0.,1.);if(uj<=0.)continue;
    float an=fj/22.*TAU+uj*turns*TAU*sd*(.8+.4*h2)+hj*2.;float off=mix(mg*.75,-1.5,uj*uj)*(.4+.6*h2)+(n2(vec2(fj,at*3.))-.5)*2.;float lift=mg*.45*H4.y*uj;
    vec2 P=c+vec2(cos(an)*(ex+off),sin(an)*(ey+off)*.5+(h2-.5)*ey*1.3-lift);vec2 tg=normalize(vec2(-sin(an)*(ex+off),cos(an)*(ey+off)*.85)+1e-4)*sd;
    float dS=sdSeg(PX,P-tg*(.6+1.2*h2),P);float hid=step(sin(an),-.05)*inF;float T=(.7-.3*uj)*(.75+.45*hj)*(.8+.2*sin(at*23.+fj*4.));float a=env*(1.-hid*.92)*(1.-smoothstep(.85,1.,uj));float sz=.35+.55*h2;
    eA+=(bbF(T)*(1.-smoothstep(sz*.5,sz+.8,dS))*1.6+bbF(T*.85)*exp(-dS/2.6)*.45*Gl)*a*min(St,1.6);}
   light+=env*.25*Gl*exp(-max(ds,0.)/20.);
   haze=max(haze,exp(-max(ds,0.)/6.)*env*.5);eS+=bbF(.36)*exp(-max(-ds,0.)/3.)*env*.4*St;light+=env*.3*Gl*exp(-max(ds,0.)/40.);
  }else if(act<17.5){
   /* penance glow: heat soaks in from the press point; the steel takes real temper colours in bands round the hot spot (straw, bronze, purple, blue), only the core glows dull red, then it cools back */
   float hold=H4.x;float pk=min(St,1.6);float up=smoothstep(0.,.28,at);float dn=1.-smoothstep(.6+hold,2.+hold,at);
   vec2 hp=circ?c:vec2(ip.x,c.y+hs.y*.2);float dI=length((PX-hp)*vec2(1.,1.25))+(fbm3(PX/5.+float(i))-.5)*mn*.35;float L=(3.+mn*(circ?.75:.45)*Rc+(circ?0.:hs.x*.24))*(.3+.7*up)*(circ?1.:1.2);
   float n=fbm3(PX/6.+float(i)*2.);float vr=vor(PX/5.+float(i)).x;
   float T=((circ?.6:.52)*pk)*up*dn*exp(-max(dI,0.)/L)*(.85+.25*n)*inF;float brush=.75+.5*n2(vec2(PX.x*.12,PX.y*1.6)+float(i));
   float bw=.016;float k1=exp(-pow((T-.07)/bw,2.)),k2=exp(-pow((T-.11)/bw,2.)),k3=exp(-pow((T-.15)/bw,2.)),k4=exp(-pow((T-.195)/(bw*1.3),2.));
   bool smallP=circ||R.z<80.;vec3 sheen=vec3(.95,.75,.32)*k1+vec3(.85,.45,.2)*k2+(vec3(.5,.22,.3)*k3*.3+vec3(.2,.3,.6)*k4*.2)*(smallP?.7:1.);float tw=H4.y*(smallP?.9:1.);
   tn=mix(vec3(1.),vec3(1.)+sheen*1.6,tw*inF);eS+=sheen*.14*tw*(.55+.6*vr)*brush*inF;cS+=.08*smoothstep(.25,.35,T)*inF;
   eS+=bbF(T*.95+.04)*smoothstep(.18,.36,T)*(.7+.5*n)*(circ?(kind>1.5?1.6:2.6):1.9)*(.45+.6*Gl)+(smallP?bbF(.26+.3*T)*smoothstep(.06,.3,T)*(.6+.5*n)*(circ?1.5:.9)*(.3+.75*Gl):vec3(0.));
   haze=max(haze,up*dn*.6*exp(-max(ds,0.)/8.)*step(PX.y,c.y+2.)*(.4+.6*Sm));light+=T*(circ?1.2:1.8)*Gl*exp(-max(ds,0.)/40.);eA+=bbF(.3)*T*.5*exp(-max(ds,0.)/4.)*step(0.,ds)*Gl;
  }else if(act<18.5){
   /* chain wrap: the links are drawn over the control by the canvas layer; here the real flame running along the hot chain and the welt it bites into the rim */
   float coil=smoothstep(0.,.38,at);float tight=smoothstep(.3,.42,at)*(1.-smoothstep(.95,1.4,at));
   float a0=circ?-PI*.5:atan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(mod(th-a0+PI,TAU)-PI)/PI;float on2=smoothstep(coil+.06,coil-.02,da);
   float up=smoothstep(c.y+mn*.3,c.y-mn*.9,PX.y);float Lu=min(mg-1.,(2.+5.*min(St,1.5))*(.2+.8*up));float tong=smoothstep(.45,.8,fbm3(vec2(th*9.+float(i),at*3.2-PX.y*.08)))*1.2;
   float ht=on2*(.25+.75*tight)*(1.-smoothstep(1.,1.5,at))*up;float dc=ds-3.5;
   float f=(dc>0.?1.-pow(clamp(dc/max(Lu,.5),0.,1.),1.2):smoothstep(-2.5,0.,dc))*ht*tong*min(St,1.5);if(f>fuel){fuel=f;fI=I4;}haze=max(haze,f*.6);
   eS+=bbF(.34+.15*tight)*exp(-pow(ds/.8,2.))*tight*.3*St;eA+=bbF(.4)*exp(-max(ds,0.)/3.)*step(0.,ds)*ht*.4*Gl;light+=ht*.6*Gl*exp(-max(ds,0.)/40.);
  }else if(act<20.5){
   /* eldritch lightning: the arcs are drawn by the canvas layer; the iron flashes under them */
   float fl=(.6+.4*sin(at*70.))*exp(-at/.5)*smoothstep(0.,.03,at);eS+=vec3(.08,.75,.38)*fl*.7*exp(-max(-ds,0.)/6.)*St;light+=fl*.6*Gl*exp(-max(ds,0.)/50.);
  }else if(act<21.5){
   float e=smoothstep(0.,.2,at)*(1.-smoothstep(.9,1.3,at));eS+=vec3(.06,.7,.34)*e*.7*exp(-max(-ds,0.)/4.)*St;eA+=vec3(.05,.6,.3)*e*.35*exp(-max(ds,0.)/3.)*step(0.,ds)*Gl;light+=e*.3*Gl*exp(-max(ds,0.)/50.);
  }else if(act<22.5){
   /* forge strike: a hammer blow on the iron: white flash, a shock ring racing over the face, a burst of sparks, the struck point glowing then cooling to a dent */
   vec2 ipf=circ?R.xy+B.xy:vec2(ip.x,c.y+hs.y*.15);float dI=length(PX-ipf);float fl=exp(-at/.12)+.55*exp(-at/.6);float big=clamp(mn/18.,.85,1.4)*(circ?1.:1.2);
   eA+=(vec3(.75,1.,.85)*exp(-dI/(4.+4.*big))*1.5+vec3(.06,.8,.4)*exp(-dI/(16.*big))*.7)*fl*Gl*min(St,1.5);
   float Rmax=(circ?rad:max(hs.x,hs.y))*(.8+.4*Rc);float Rr=Rmax*(1.-pow(1.-clamp(at/.32,0.,1.),2.));float ring=exp(-pow((dI-Rr)/(1.4+.8*big),2.))*exp(-at/.45)*(1.-smoothstep(-2.5,-.5,ds));eS+=vec3(.1,.85,.45)*ring*1.4*St;
   for(int j=0;j<12;j++){float fj=float(j);float hj=h21(vec2(fj,float(i)+2.));float aj=-PI*.5+(hj-.5)*PI*1.7;vec2 dj=vec2(cos(aj),sin(aj));float rj=(3.+(mn+mg)*(.7+.5*h21(vec2(fj,9.))))*eo3(at/.4)*1.25;
    vec2 P=ipf+dj*rj+vec2(0.,30.*at*at);float dS=sdSeg(PX,P-dj*min(rj*.6,9.),P);float a=exp(-at/.6)*smoothstep(0.,.02,at);eA+=vec3(.55,1.,.72)*(1.-smoothstep(.25,.9,dS))*a*1.3*min(St,1.5)+vec3(.06,.8,.4)*exp(-dS/2.)*a*.2*Gl;}
   float spt=exp(-pow(dI/((4.2+3.*H4.y)*big),2.));float Tm=H4.x*(.85*exp(-at/1.)+.15*exp(-at/2.2));eS+=bbF(.22+.62*Tm)*spt*2.4*min(St,1.4)+bbF(.34)*exp(-dI/(9.*big))*Tm*.6*min(St,1.4)+vec3(.06,.8,.4)*exp(-dI/(6.*big))*Tm*.5*min(St,1.4);
   cS+=.38*H4.y*spt*smoothstep(0.,.05,at);eS+=vec3(.1)*exp(-pow((dI-(3.6+2.*H4.y)*big)/.8,2.))*H4.y*smoothstep(0.,.05,at)*.6;light+=fl*.9*Gl*exp(-dI/50.);
  }else if(act<23.5){
   /* hex shield: a lattice of hexagonal light locks over the face, rippling out from the touch, holds, then breaks up cell by cell */
   float cs=(3.5+3.5*H4.x)*clamp(mn/16.,.65,1.2);vec2 hp=(PX-c)/cs;vec2 r2=vec2(1.,1.732);vec2 hh=r2*.5;vec2 a=mod(hp,r2)-hh;vec2 b=mod(hp-hh,r2)-hh;vec2 gv=dot(a,a)<dot(b,b)?a:b;vec2 id=hp-gv;
   float hd=max(dot(abs(gv),normalize(vec2(1.,1.732))),abs(gv).x);float line=1.-smoothstep(.0,.08,.5-hd);
   float dI=length(PX-ip);float m=smoothstep(0.,.08,at-dI/(220.*H4.y));float rp=exp(-pow((dI-at*170.*H4.y)/6.,2.))*step(at,.6);
   float alive=1.-smoothstep(.0,.08,at-(.62+.35*h21(id+float(i))));float inF2=1.-smoothstep(-.5,1.,ds);float fres=exp(-max(-ds,0.)/3.5);float edge=exp(-pow(ds/1.,2.));
   vec3 e=vec3(.1,.9,.45)*(line*(.22+.78*fres)*.65+rp*line*1.2+fres*.1+edge*.55)*m*alive*inF2;
   eA+=e*min(St,1.6)*(.6+.4*Gl);light+=m*alive*.25*Gl*exp(-max(ds,0.)/30.);
  }else if(act<24.5){
   /* arcane chains: the links are drawn by the canvas layer; here the green energy they bleed into the rim */
   float coil=smoothstep(0.,.38,at);float tight=smoothstep(.3,.42,at)*(1.-smoothstep(.95,1.4,at));
   float a0=circ?-PI*.5:atan(-1.,clamp((ip.x-c.x)/max(hs.x,1.),-1.,1.));float da=abs(mod(th-a0+PI,TAU)-PI)/PI;float on2=smoothstep(coil+.06,coil-.02,da)*(1.-smoothstep(1.,1.5,at));
   eS+=vec3(.06,.7,.34)*exp(-pow((ds+1.4)/1.3,2.))*tight*1.5*St+vec3(.05,.5,.25)*exp(-max(-ds,0.)/5.)*on2*.25*St;eA+=vec3(.05,.6,.3)*exp(-max(ds,0.)/2.5)*step(0.,ds)*on2*(.3+.7*tight)*.4*Gl;light+=on2*.3*Gl*exp(-max(ds,0.)/40.);
  }else if(act<25.5){
   /* spectral wisps: ribbons of dark smoke with green-lit cores peel up off the face and curl, staying low over the control */
   float nw=min(7.,floor(H4.x+.5)+(circ||R.z<80.?0.:2.));float Wd=circ?rad*1.3:R.z*.82;float top=circ?c.y-rad:R.y;float y0=top+mn*.7;float cap=mn*.7+mg;
   for(int j=0;j<7;j++){if(float(j)>=nw)break;float fj=float(j);float hj=h21(vec2(fj,float(i)+1.7));float xw=c.x+((nw>1.5?fj/(nw-1.):.5)-.5)*Wd;
    float tj=at-fj*.07-hj*.1;if(tj<0.)continue;float rise=min(tj*(34.+20.*Rc),cap);float hy=y0-PX.y;if(hy<-4.||hy>rise+10.)continue;
    float cu=H4.y;float pxw=xw+sin(hy*.16*cu+tj*2.6+hj*6.3)*(2.+hy*.25)*cu+(hj-.5)*hy*.3;float w=(circ||R.z<80.?2.2:3.2)+hy*.13;float pxw2=pxw+(2.5+hy*.22)*sin(hy*.21+tj*3.1+hj*4.)*cu;float dx=min(abs(PX.x-pxw),abs(PX.x-pxw2)*1.3);
    float n=fbm3(vec2(PX.x/7.,(PX.y+tj*35.)/9.)+fj*3.1);float body=exp(-pow(dx/(w*1.7),2.))*smoothstep(rise+8.,rise-10.,hy)*smoothstep(-4.,4.,hy)*smoothstep(.2,.6,n+.25)*smoothstep(cap+2.,cap-8.,hy);
    float fade=1.-smoothstep(.85,1.5,tj);engA=max(engA,body*.92*fade*min(Sm,1.5));engE+=fxCol(vec3(.04,.42,.22)*body*(.25+.35*smoothstep(.4,.8,n))*fade*min(St,1.6)*(.4+.6*Gl),I4);
    engE+=fxCol(vec3(.08,.85,.42)*(exp(-pow(dx/(w*.5),2.))*2.1*smoothstep(rise+4.,rise-16.,hy)+body*smoothstep(.5,.8,n)*.7)*fade*min(St,1.6)*body*(.4+.6*Gl)+vec3(.5,1.,.7)*exp(-pow(dx/(w*.22),2.))*smoothstep(rise+2.,rise-10.,hy)*body*fade*.9*Gl,I4);}
   eS+=vec3(.06,.7,.34)*exp(-max(-ds,0.)/4.)*smoothstep(0.,.1,at)*(1.-smoothstep(.9,1.4,at))*.6*St;light+=smoothstep(0.,.1,at)*(1.-smoothstep(.9,1.4,at))*.35*Gl*exp(-max(ds,0.)/40.);
  }else if(act<26.5){
   /* energy vortex: a whirl of thin green filaments and dark smoke twists across the face, draws inward and collapses with a flash */
   float colp=smoothstep(.6,1.,at);vec2 e2=qn*(1.+1.6*colp);float r=length(e2);float an=atan(e2.y,e2.x);
   float env=smoothstep(0.,.15,at)*(1.-smoothstep(.85,1.,at));float arms=floor(H4.y+.5);float spin=H4.x*sd;
   float an2=an+(1.3/(r+.2))*(.4+at*2.)*spin;vec2 p2=vec2(cos(an2),sin(an2))*r*2.6;
   float f1=fbm3(p2*1.4+float(i)*3.);float fil=pow(max(0.,1.-abs(2.*f1-1.)),12.);float armM=.4+.6*pow(.5+.5*sin(an2*arms),2.);
   float f2=fbm3(p2*.9+vec2(5.,1.));float rm2=smoothstep(1.05,.75,r)*smoothstep(.0,.3,r);
   engA=max(engA,smoothstep(.45,.75,f2)*rm2*.45*env*min(Sm,1.5)*inF);
   engE+=fxCol(vec3(.08,.85,.42)*(fil*armM*rm2*1.15+smoothstep(.6,.85,f2)*rm2*.2)*env*min(St,1.6)*inF+vec3(.7,1.,.8)*exp(-r*4.)*exp(-pow((at-.9)/.05,2.))*1.4*Gl*inF,I4);
   light+=env*.35*Gl*exp(-max(ds,0.)/40.);
  }else if(act<27.5){
   /* glyph inscription: runes engrave one after another along the lower band (round the frame on small cells and rings), each flaring as it is cut, then all flash and fade */
   float ng=floor(H4.x+.5);float ws=H4.y*1.35;float fade=1.-smoothstep(1.5,2.2,at);float fl=exp(-pow((at-(.62/ws+.12))/.07,2.));
   vec2 lp;float gi;float gs=1.35;
   if(circ){float aa=atan(q.y,q.x)+PI*.5;float seg=TAU/ng;gi=floor(mod(aa,TAU)/seg);float ca=(gi+.5)*seg-PI*.5;vec2 tg=vec2(-sin(ca),cos(ca)),rd=vec2(cos(ca),sin(ca));lp=vec2(dot(q,tg),(rad-5.)-dot(q,rd));gs=1.75;}
   else if(R.z<80.){vec2 ih=hs-5.;float Pp=4.*(ih.x+ih.y);float sp=perim(PX,c,ih);float seg=Pp/ng;gi=floor(sp/seg);lp=vec2(sp-(gi+.5)*seg,sdRR(PX,c,ih,max(bA[i].x-5.,1.)));gs=1.3;if(abs(lp.y)>4.5)lp=vec2(99.);}
   else{float xa=R.x+16.,xb=R.x+R.z-16.;float cw=(xb-xa)/ng;gi=floor((PX.x-xa)/cw);lp=vec2(PX.x-(xa+(gi+.5)*cw),PX.y-(R.y+R.w-9.5));if(gi<0.||gi>=ng)lp=vec2(99.);}
   float ord=sd>0.?gi:ng-1.-gi;float tj=at-ord/ng*(.6/ws);float app=smoothstep(0.,.05,tj);float hot=tj>0.?exp(-tj/.12):0.;
   float gd=runeD(lp/gs,gi*3.+float(i)*7.)*gs;float m=(1.-smoothstep(.35,.9,gd))*step(abs(lp.y),6.5)*step(abs(lp.x),5.);
   cS+=.6*m*app*fade;eS+=bbF(.42+.3*hot+.2*fl)*m*(app*1.05+hot*1.6+fl*1.4)*fade*St+vec3(.04,.4,.2)*exp(-gd/1.5)*step(abs(lp.y),7.)*step(abs(lp.x),5.5)*(app*.4+hot+fl)*.8*Gl;
   if(circ){float bandR=exp(-pow((length(q)-(rad-5.))/2.6,2.));eS+=vec3(.06,.7,.36)*bandR*(app*.45+fl*1.6)*fade*min(St,1.6)*(.3+.7*Gl);eA+=vec3(.05,.6,.3)*exp(-max(ds,0.)/3.)*step(0.,ds)*(fl*1.2+app*.25)*fade*Gl*min(St,1.6);light+=(fl+app*.2)*fade*.5*Gl*exp(-max(ds,0.)/40.);}
  }
  if(fuel>fu0+1e-4)fS=clamp(min(R.z,R.w)/60.,.6,1.);
  fuel=fu0+(fuel-fu0)*cm;haze=hz0+(haze-hz0)*cm;engA=ea0+(engA-ea0)*cm;engE=ee0+(engE-ee0)*cm;shk=sh0+(shk-sh0)*cm;
  float cmL=(1.-smoothstep(mg,mg+30.,ds))*smoothstep(sy-6.,sy+10.,PX.y);light=li0+(light-li0)*cmL;
  eA*=cm;
  addE+=fxCol(eA,I4);
  if(ds<1.){float cv=clamp(.5-ds,0.,1.)*step(.01,mCov);mEm+=fxCol(eS,I4)*cv;mCol*=1.-cS*cv;mCol*=mix(vec3(1.),tn,cv);}
 }

 /* timeline landing effects: a heat shockwave off the wheel, or a burst of dark smoke round the rune stud */
 if(sq.y>=0.&&rm<.5){vec2 lq=px-vec2(pX,sy);float dl=length(lq);float at=sq.y;
  if(G&&abs(sq.x)<.5){addE+=grE(.7)*exp(-max(dl-10.,0.)/3.)*step(9.,dl)*exp(-at/.6)*smoothstep(0.,.03,at)*1.1*sq.z+grE(.5)*exp(-dl/26.)*exp(-at/.4)*.3*sq.z;light+=exp(-at/.3)*.35*sq2.x*exp(-dl/50.);}
  /* flame wake landing: the fire stands up tall round the wheel where it stops, then settles back over about 0.7 s */
  if(G&&abs(sq.x-30.)<.5){float ev=smoothstep(0.,.06,at)*exp(-max(at-.2,0.)/.4);float fl=.6+.55*n2(vec2(px.x/5.,tm*3.2));float h=sy-6.-px.y;float wx=exp(-pow(lq.x/(14.+10.*sq.w),2.));
   float Lu=(26.+30.*min(sq.z,1.6))*wx*fl*sqrt(ev);float sv=h>0.?1.-pow(clamp(h/max(Lu,.5),0.,1.),1.3):clamp(1.-(px.y-sy+6.)/4.,0.,1.)*step(.05,ev*wx);fuel=max(fuel,sv*ev*wx);haze=max(haze,ev*wx*clamp(1.-h/(Lu*2.+1.),0.,1.));light+=ev*.4*sq2.x*exp(-dl/40.);}
  if(abs(sq.x-32.)<.5){haze=max(haze,smoothstep(0.,.1,at)*exp(-at/.6)*exp(-pow(lq.y/10.,2.))*exp(-abs(lq.x)/(30.+60.*sq.w))*.8*sq.z);light+=exp(-at/.15)*.4*sq2.x*exp(-dl/40.);if(G)addE+=grE(.58)*exp(-max(dl-11.,0.)/3.5)*step(10.,dl)*exp(-at/.5)*smoothstep(0.,.03,at)*1.4*sq.z+grE(.45)*exp(-dl/34.)*exp(-at/.55)*.5*sq.z;}
  if(abs(sq.x-35.)<.5){float Rb=(12.+34.*sq.w)*(1.-pow(1.-clamp(at/.3,0.,1.),2.));float n=fbm3(vec2(px.x/16.,px.y/12.-at*.5)+3.);float dd=dl-Rb+(n-.5)*16.;
    float dns=(1.-smoothstep(-6.,6.,dd))*smoothstep(.25,.55,n)*(1.-smoothstep(.5,1.3,at));engA=max(engA,dns*.75*min(sq2.y,1.5));
    float f2=fbm3(vec2(px.x/12.,px.y/7.)+at*.8);float fil=pow(max(0.,1.-abs(2.*f2-1.)),16.)*dns;engE+=vec3(.06,.85,.42)*(fil*1.2+smoothstep(.55,.85,n)*dns*.35)*sq.z*(1.-smoothstep(.4,1.,at))*sq2.x;}
 }
 /* timeline drag looks: each timeline effect shows its own character while the wheel or stud is being dragged */
 if(dI>.01&&rm<.5){vec2 lq=px-vec2(pX,sy);float dl=length(lq);
  if(G&&abs(o6.w-30.)<.5){float lx=px.x+dDir*max(sy-px.y,0.)*(.5+.4*dSp);float al=(pX-lx)*dDir;float env=smoothstep(-6.,4.,al)*(1.-smoothstep(16.,46.+90.*dSp,al));
   float fl=.6+.55*n2(vec2(lx/5.,tm*3.2));float h=sy-5.-px.y;float Lu=(12.+20.*dI*min(sq.z,1.6)*(.6+.4*sq.w*2.))*(1.-.55*smoothstep(0.,60.,al))*fl;
   float sv=h>0.?1.-pow(clamp(h/Lu,0.,1.),1.3):clamp(1.-(px.y-sy+5.)/4.,0.,1.);fuel=max(fuel,sv*env*dI);haze=max(haze,env*dI*clamp(1.-h/(Lu*2.),0.,1.));light+=env*dI*.25*exp(-abs(lq.y)/20.);}
  if(G&&abs(o6.w-32.)<.5){float w=exp(-dot(lq,lq)/(28.*28.));haze=max(haze,w*.85*dI);addE+=grE(.5)*exp(-max(dl-10.,0.)/3.)*step(9.,dl)*.5*dI*(.6+.4*sin(tm*25.))+grE(.42)*exp(-dl/24.)*.25*dI;}
  if(!G&&abs(o6.w-35.)<.5){float al=(pX-px.x)*dDir;vec2 sq2p=vec2(px.x+dDir*tm*30.,px.y-tm*14.);float n=fbm3(sq2p/vec2(11.,9.)+3.);float trail=exp(-max(al,0.)/(30.+50.*dSp))*smoothstep(-16.,0.,al);
   float rad=(10.+8.*sq.w)*(1.+.6*smoothstep(0.,40.,al));float dd=length(vec2(lq.x*.8,(lq.y+4.)*1.15))-rad*(.6+.6*trail);float dns=(1.-smoothstep(-5.,7.,dd+(n-.5)*14.))*smoothstep(.28,.6,n)*dI;
   engA=max(engA,dns*.95*min(sq2.y,1.5));float f2=fbm3(vec2(px.x/9.,px.y/6.)+tm*.7);engE+=vec3(.06,.85,.42)*(pow(max(0.,1.-abs(2.*f2-1.)),10.)*1.8+smoothstep(.5,.85,n)*.6+exp(-max(dd,0.)/4.)*.25)*dns*min(sq.z,1.5)*sq2.x;}
 }
 if(rm>.5){fuel=0.;haze=0.;bfuel=0.;}
 vec2 uv=uv0+shk/res;
 if(haze>.002){vec2 hq=px/vec2(6.,9.)+vec2(0.,tm*(G?2.6:1.6));uv+=(vec2(n2(hq),n2(hq+7.3))-.5)*haze*3.4/res;}
 vec3 col=texture2D(film,uv).rgb*shade;
 col+=col*lightCol*light*.9+lightCol*light*.035;
 vec3 fc=vec3(0.);float fd=0.;
 if(fuel>.004){
  float hgt=1.-fuel;
  if(G){
   vec2 q=px/(13.5*fS);q.y+=tm*1.9/fS;q.x-=o5.x*(hgt*2.4+tm*1.1);
   vec2 w=vec2(fbm3(q*.45+vec2(0.,tm*.18)),fbm3(q*.45+vec2(5.2,1.3+tm*.18)));
   q+=(w-.5)*(1.+2.3*hgt)*o5.y;
   float n=fbm(q*vec2(1.75,.5));float N=clamp((n-.5)*2.7,-1.,1.);
   float nk=min(1.,fuel*3.5);float v=fuel*1.12-.38+N*(.26+.56*hgt)*nk;
   fd=smoothstep(0.,.12,v);
   float T=(.25+.5*clamp(v*1.2,0.,1.))*(.84+.3*n);
   fc=(fI.w>.5?bbP(T,fI.xyz,vec3(1.),7.):bbF(T))*smoothstep(0.,.22,fd);
  }else{
   /* Doom: a faint wisp of arcane smoke: soft, low-frequency, slowly curling, no flame shapes */
   vec2 q=px/22.;q.y+=tm*.35;
   vec2 w=vec2(fbm3(q*.6+vec2(0.,tm*.08)),fbm3(q*.6+vec2(4.1,2.7+tm*.08)));
   q+=(w-.5)*(1.4+2.2*hgt);
   float n=fbm(q*vec2(1.,.7));
   float dens=smoothstep(.42,.78,n)*smoothstep(0.,.6,fuel)*.55;
   fc=vec3(.16,.3,.24)*dens*.55+bbF(.3)*dens*.35;fd=dens*.25;
  }
 }
 if(!G)smA*=1.-.8*smoothstep(7.,3.,abs(px.y-sy))*step(x0-8.,px.x)*step(px.x,x1+8.);
 col=mix(col,smC*(1.+lightCol*light*.6),smA)+smE;
 float over=mCov*smoothstep(.5,3.5,mIn);
 col=col*(1.-fd*(G?.12:.05)-fd2*.1)+fc+fc2;
 if(mCov>0.){vec3 bc=mCol*(1.+lightCol*light*(G?1.6:.2))+mEm;col=mix(col,bc*(1.-fd2*.25)+fc2+fc*(1.-over*.45),mCov);}
 if(sCov>0.){col=mix(col,sCol*(1.+lightCol*light*1.2),sCov);}col+=sEm*max(sCov,.0)+addE;
 if(sCov>0.)col+=(fc+fc2)*sCov*.85;
 float vl=G?max(mCov,sCov)*.3:max(mCov*.85,sCov*.12);col=mix(col,smC,smA*vl)+smE*vl*.5;
 col=mix(col,vec3(.006,.01,.008),engA)+engE;
 col+=(h21(px+fract(tm*7.))-.5)/180.;
 gl_FragColor=vec4(col,1.);
}
