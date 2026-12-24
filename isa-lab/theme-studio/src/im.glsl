/* ===================== Iron Man (gm == 2): an engineered suit of armour, built as a height field.
   Every control is a set of lacquer plates (a centre plate that carries the label, and top and bottom bands cut into segments), each with its own
   position, thickness and bevel, sitting over a dark cavity. A cold energy source lives in the cavity. Effects move the plates and the light;
   the look follows from shading. No fire, no smoke-magic, no runes, no outlines drawn on top.
   Uniforms when gm == 2: o1 lacquer rgb + gloss, o2 trim rgb + wear, o3 reactor output, seam glow, pulse speed, plate movement,
   o4 display detail, ambient level (0 when off), flake, glints, o5 knob style, timeline region, reactor power (0 .. 1), playing,
   o6.x reactor surge, o6.w timeline effect. Per control: bA rad, hover, spin, ambient; bB press x,y, 0, kind; bC mouse down, coil chase, fill, on;
   bE effect id, time, side, lit; bF label box (x0,y0,x1,y1); bG strength, reach, glow, smoke; bH effect dials; bI own colour. ===================== */
vec3 imE(float T){return bbF(T);}
float imBr(float ph){return .5+.5*sin(tm*1.571*o3.z+ph);}
vec2 imGr(vec2 p,vec2 c,vec2 hs,float r){vec2 e=vec2(.6,0.);return vec2(sdRR(p+e.xy,c,hs,r)-sdRR(p-e.xy,c,hs,r),sdRR(p+e.yx,c,hs,r)-sdRR(p-e.yx,c,hs,r))/1.2;}
const vec3 IML=vec3(-.39,-.78,.49);   /* key light, from the upper left */
const vec3 IMA=vec3(-.2,-.6,.775);    /* the studio softbox the clear coat reflects */
vec3 imFE=vec3(0.);float imLC=0.;float imLS=0.,imCi=0.;vec3 imLH=vec3(0.);float imSK=1.,imSfl=0.,imShell=0.,imSpin=0.,imLb=0.,imLbR=0.,imFlk=0.,imLat=1.,imRim=9.;
float imLum(vec3 c){return dot(c,vec3(.3,.55,.15));}
vec3 imRef(vec3 N){return vec3(2.*N.z*N.xy,2.*N.z*N.z-1.);}
/* 1 inside the label box (a little padding), 0 outside */
float imLabW(vec2 p,vec4 L){if(L.z<=L.x+1.)return 0.;vec2 c=(L.xy+L.zw)*.5,h=(L.zw-L.xy)*.5+vec2(1.,0.);vec2 d=abs(p-c)-h;return 1.-smoothstep(0.,9.,length(max(d,0.))+min(max(d.x,d.y),0.));}
float imLab(vec2 p,vec4 L){if(L.z<=L.x+1.)return 0.;vec2 c=(L.xy+L.zw)*.5,h=(L.zw-L.xy)*.5+vec2(1.,0.);vec2 d=abs(p-c)-h;return 1.-smoothstep(-2.,4.,length(max(d,0.))+min(max(d.x,d.y),0.));}

/* candy lacquer under a clear coat: mostly deep, shadowed red; one soft narrow reflection of the softbox that follows the curvature;
   sparse flake glints only inside that reflection; the picture faintly at grazing angles. tint: cold light reflected in the coat; liq: dark chrome liquid */
/* liquid chrome: a dark ground, a soft sky, a bright horizon line, the picture and the softbox mirrored */
vec3 imChrome(vec3 R,vec3 N,vec2 px){float lq=1.-.8*imLbR;float hz=exp(-pow((R.y+.12)*16.,2.))*1.15+exp(-pow((R.y+.12)*4.,2.))*.18;vec3 sky=vec3(.16,.18,.22)*smoothstep(-.1,-.9,R.y);
 vec3 film=texture2D(filmB,clamp((px+N.xy*60.)/res,0.,1.)).rgb;float ra=max(dot(R,IMA),0.);
 return vec3(.012,.014,.018)+(sky+vec3(.85,.9,.95)*hz*.9+film*.3+vec3(1.)*pow(ra,60.)*.5*o1.w)*lq+imE(.4)*pow(1.-clamp(N.z,0.,1.),2.)*.18;}
vec3 imLacq(vec2 p,vec2 px,vec3 N,float id,float gb,float tint,float liq){
 vec3 base=o1.rgb;float lum=max(imLum(base),.02);vec3 sat=clamp(base+(base-vec3(lum))*.45,0.,1.);vec3 deep=sat*sat;
 float dif=clamp(dot(N,IML),0.,1.);
 vec3 col=deep*(.08+.8*dif*dif)+sat*.035;
 vec3 R=imRef(N);float ra=max(dot(R,IMA),0.);float s1=pow(ra,38.),s2=pow(ra,12.);float gl=o1.w;float lm=1.-.75*imLb;
 col+=mix(sat,vec3(1.),.55)*s1*.62*gl+mix(sat,vec3(1.),.25)*s2*.09*gl;
 vec2 fh=h22(floor(p*1.6)+id*7.);float fl=step(.986,fh.x)*smoothstep(.25,.8,s1)*(.55+.45*sin(tm*.7+fh.y*6.283));
 col+=mix(sat,vec3(1.),.6)*fl*.9*o4.z;col+=vec3(1.)*step(.955,fh.x)*gb*imFlk*.7*(.6+.4*sin(tm*9.+fh.y*30.))*lm;
 col+=mix(vec3(1.),sat,.15)*gb*(.3+.7*s2)*.5*gl*lm;
 float fr=pow(1.-clamp(N.z,0.,1.),3.);col+=texture2D(filmB,clamp((px+N.xy*30.)/res,0.,1.)).rgb*fr*.22*gl;
 if(tint>0.){float tq=min(tint,1.4);float tc2=tq*min(tq,1.);float tk=min(tc2,1.);float lu=dot(col,vec3(.3,.55,.15));col=mix(col,vec3(.08,.42,1.)*(lu*1.6+.018),.9*tk)*(1.-.35*tk);col+=imE(.4)*tc2*(.13+1.1*s2+.7*fr)*(1.-.5*imLb)+imE(.5)*tc2*s1*.6*(1.-.8*imLb);}
 if(lum>.6)col=mix(col,max(col,sat*(.8+.15*dif)),imLbR*smoothstep(.68,.76,lum)*.8);
 if(liq>0.)col=mix(col,imChrome(R,N,px),liq);
 return col;}
/* brushed trim: anisotropic streaks along al, a metal mirrors the softbox, so upward faces are bright and downward ones dark */
vec3 imGold(vec3 N,float al,float ac,float gb){vec3 t=o2.rgb;
 float st=n2(vec2(al*.7,ac*3.))*.5+n2(vec2(al*2.3,ac*8.))*.5;float dif=clamp(dot(N,IML),0.,1.);float ra=max(dot(imRef(N),IMA),0.);
 return t*t*(.2+.75*dif)*(.85+.3*st)+mix(t,vec3(1.),.35)*(pow(ra,14.)*.95+pow(ra,3.)*.13)*(.8+.4*st)+mix(t,vec3(1.),.5)*gb*.5;}
/* machined gunmetal: smooth, a soft softbox reflection, no speckle */
vec3 imMetal(vec3 N,float gb){float dif=clamp(dot(N,IML),0.,1.);float ra=max(dot(imRef(N),IMA),0.);
 return vec3(.045,.05,.058)*(.55+.8*dif)+vec3(.55,.58,.62)*(pow(ra,40.)*.26+pow(ra,6.)*.04)*o1.w+vec3(.6,.63,.67)*gb*.25*o1.w;}
vec3 imGap(float I){return imE(.3+.32*min(I,1.8))*(I/(1.+.3*I))*1.25;}
vec3 imGun(float s){return vec3(.03,.034,.04)*(.7+.6*s);}
float imWear(vec2 p,float e){float n=fbm3(p*.45)*.65+n2(p*2.1)*.35;return smoothstep(-.015,.015,n-(.97-.5*o2.w-.2*smoothstep(.45,1.,e)))*step(.05,e)*step(.005,o2.w);}
/* plates-part timing: open in .12 s, hold, slam shut, an 80 ms lock flash and a recoil */
vec3 imPart(float at,float hold){float to=.12,th=.2*hold,tc=.08;float lockT=to+th+tc;
 float o=at<to?1.-pow(1.-at/to,2.):at<to+th?1.:at<lockT?1.-pow((at-to-th)/tc,2.):0.;
 float t2=at-lockT;float fl=t2>0.?exp(-t2/.035)*step(t2,.08)+exp(-t2/.08)*.3:0.;return vec3(o,fl,t2);}

/* what an effect does to the armour: plate positions and the light below */
struct IMF{float g;float gB;float sp;vec2 cd;float ch;float I;vec2 lp;float lk;float fl;float gb;float liq;float tint;float rk;float run;float vent;float asmT;float heat;float rr;float ra;float hl;float gl2;float sh;float jet;};
IMF imNone(){IMF f;f.g=0.;f.gB=0.;f.sp=0.;f.cd=vec2(0.);f.ch=0.;f.I=0.;f.lp=vec2(-999.);f.lk=0.;f.fl=0.;f.gb=0.;f.liq=0.;f.tint=0.;f.rk=-9.;f.run=-1.;f.vent=0.;f.asmT=-1.;f.heat=0.;f.gl2=0.;f.rr=-1.;f.ra=0.;f.hl=0.;f.sh=0.;f.jet=0.;return f;}
IMF imFx(vec2 PX,vec2 c,vec2 hs,vec2 ip,vec4 E,vec4 G4,vec4 H4,float hov,float lev,float seed,float gsc){imFlk=0.;imLat=1.;
 IMF f=imNone();float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;float St=min(G4.x,1.6),Rc=G4.y,Gl=G4.z;bool on=at>=0.;
 /* at rest the seams are almost dark: a slow breath, a glint now and then, and rarely a plate settles */
 float br=imBr(seed*2.1);f.I=(.05+.09*br)*imSK*lev;
 if(rm<.5){float gp=fract(tm*(.45+.35*o4.w)/(6.+2.*h21(vec2(seed,4.)))+h21(vec2(seed,1.)));float gx=(PX.x-c.x)/(hs.x+18.)+(PX.y-c.y)/(hs.x+18.)*.7;float gpos=-1.5+3.*smoothstep(0.,.3,gp);
  f.gb=exp(-pow((gx-gpos)/.2,2.))*step(gp,.31)*.45*o4.w*min(lev*1.4,1.);
  float mp=fract(tm/(11.+5.*h21(vec2(seed,9.)))+h21(vec2(seed,3.)));float mv=smoothstep(0.,.03,mp)*(1.-smoothstep(.05,.12,mp));f.g+=o3.w*.8*mv*min(lev*1.5,1.)*gsc;f.I+=o3.w*mv*.25*min(lev,1.)*imSK;}
 /* hover: the plates lift a fraction and light leaks from the seams near the pointer */
 f.g+=hov*1.2*o3.w*gsc;f.lp=ptr.xy;f.lk=hov*ptr.w*3.;f.I+=hov*.18*imSK;
 if(!on)return f;
 float I0=f.I,gb0=f.gb;
 if(abs(act-50.)<.5){vec3 pt=imPart(at,H4.y);f.g=max(f.g,pt.x*7.*H4.x*St*(.55+.45*Rc)*gsc);f.sp=f.g*.35;f.I+=pt.x*1.5*St+pt.y*1.6*St;f.fl=pt.y*St;f.ch=-pt.x*.6;
  f.cd.y=pt.z>0.?-sin(pt.z*55.)*exp(-pt.z/.05)*1.*St:0.;f.lp=ip;f.lk=max(f.lk,1.2);}
 else if(abs(act-51.)<.5){f.asmT=at;f.I+=smoothstep(.05,.2,at)*exp(-max(at-.9,0.)/.4)*.22*St;}
 else if(abs(act-52.)<.5){float tc=.28*H4.x;float t2=at-tc;f.lp=c;
  if(t2<0.){float u=at/tc;f.I+=(u*1.4+u*u*1.8)*St;f.lk=3.*u;f.g=max(f.g,u*1.8*gsc);f.rr=(1.-u)*max(hs.x,hs.y)*1.05;f.ra=-u*St;}
  else{f.fl=exp(-t2/.06)*1.3*St;f.g=max(f.g,(2.6*exp(-t2/.12)+.6*exp(-t2/.5))*St*gsc);f.I+=(exp(-t2/.1)*2.+exp(-t2/.6)*.5)*St;f.rr=t2*(hs.x+hs.y)*2.8*(.4+.6*Rc);f.ra=1.6*St*exp(-t2/.35)*H4.y;f.I+=exp(-t2/.25)*.6*St*(H4.y-1.);}}
 else if(abs(act-53.)<.5){float env=smoothstep(0.,.05,at)*exp(-max(at-.3,0.)/.22);f.tint=env*St*1.1*(.15+.85*H4.x*H4.x*.6);f.I+=env*.7*St*H4.y;f.lp=vec2(c.x,c.y-hs.y);f.lk=2.;}
 else if(abs(act-54.)<.5){float env=smoothstep(0.,.06,at)*(1.-smoothstep(.72,.98,at));f.gB=env*4.4*min(St,1.2)*gsc*(.35+.2*H4.x)*(.75+.25*H4.y);f.jet=env*St*(.5+.15*H4.x);f.heat=smoothstep(0.,.45,at)*(1.-smoothstep(.85,1.5,at))*St;f.I+=env*.5*St;}
 else if(abs(act-55.)<.5){float lk=at-.36;float npl=floor(H4.y+.5);f.I+=lk>0.?(exp(-lk/.06)+.9*exp(-pow((lk-.22)/.06,2.))*step(1.5,npl)+.9*exp(-pow((lk-.44)/.06,2.))*step(2.5,npl))*1.4*St:at/.36*.3*St;f.g=max(f.g,lk>.15?(exp(-pow((lk-.22)/.08,2.))*step(1.5,npl)+exp(-pow((lk-.44)/.08,2.))*step(2.5,npl))*2.4*gsc*St:0.);f.fl=lk>0.?exp(-lk/.08)*St:0.;f.g=max(f.g,lk>0.?(exp(-lk/.1)*3.2+exp(-lk/.4)*.8)*gsc*St:0.);f.I+=lk>0.?exp(-lk/.35)*.8*St:0.;}
 else if(abs(act-56.)<.5){f.run=at/(.35*H4.x);f.I+=.3*St*(1.-smoothstep(.7,1.,at));}
 else if(abs(act-57.)<.5){f.I+=smoothstep(0.,.05,at)*exp(-at/.4)*.8*St;f.g=max(f.g,smoothstep(0.,.05,at)*exp(-at/.3)*1.2*gsc);}
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;f.run=at<tb?at/tb:-1.;f.I+=at<tb?pow(at/tb,2.)*.9*St:(exp(-t2/.07)*3.*St+exp(-t2/.6)*.6*St);f.fl=t2>0.?exp(-t2/.06)*1.5*St:0.;
  f.g=max(f.g,t2>0.?exp(-t2/.1)*.8*H4.y*St*gsc:0.);f.cd.y=t2>0.?-exp(-t2/.06)*H4.y*St:0.;}
 else if(abs(act-60.)<.5){f.vent=smoothstep(0.,.2,at)*(1.-smoothstep(1.,1.35,at));f.I+=f.vent*.9*St;f.heat=f.vent*.35*H4.y*St;}
 else if(abs(act-61.)<.5){f.sh=smoothstep(0.,.08,at)*(1.-smoothstep(.9,1.3,at))*St;f.rr=at*120.*(.4+.6*Rc)*(.45+.55*gsc);f.ra=floor(H4.x+.5);f.lp=ip;f.I+=f.sh*.6*H4.y;imLat=H4.y;}
 else if(abs(act-62.)<.5){float bw=.3*H4.x;float gx=((PX.x-c.x)*sd/(hs.x+14.)+(PX.y-c.y)/(hs.x+14.)*.45);float gpos=-1.4+2.8*smoothstep(0.,.55,at);
  if(imCi>.5){vec2 dq=PX-c;float ga=-PI*.85+sd*TAU*.95*smoothstep(0.,.6,at);float dA=abs(mod(atan(dq.y,dq.x)-ga+PI,TAU)-PI);gx=dA*max(length(dq),3.)/(hs.x+14.);gpos=0.;}
  float gk2=1.+1.1*(1.-gsc);f.gb+=(exp(-pow((gx-gpos)/bw,2.))*.8*St+exp(-pow((gx-gpos)/(bw*.18),2.))*.9*St*(1.-smoothstep(.75,.92,at)))*gk2;f.gl2=(exp(-pow((gx-gpos)/(bw*.8),2.))*.55+exp(-pow((gx-gpos)/(bw*.15),2.))*.6)*St*(1.-smoothstep(.75,.92,at))*(.8+.4*(1.-gsc));f.tint=0.;f.liq=0.;f.ra=H4.y;imFlk=H4.y;}
 else if(abs(act-63.)<.5){float up=smoothstep(0.,.22,at),dn=smoothstep(.95,1.25,at);f.hl=(1.-pow(1.-up,3.))*(1.-dn*dn)*St*min(H4.x,1.6);f.ch=f.hl*2.;f.cd.y=-f.hl*1.6*gsc;f.g=max(f.g,f.hl*2.6*gsc);f.I+=f.hl*1.8;f.run=at;}
 float gk=.2+.8*Gl;f.I=I0+(f.I-I0)*gk;f.gb=gb0+(f.gb-gb0)*gk;f.gl2*=gk;f.fl*=gk;
 return f;}

/* one face segment as a signed distance in its own (moved) frame. row 0 centre, 1 top band, 2 bottom band; l0,l1: the cuts in slanted u */
float imSegD(vec2 q,vec2 c,vec2 hi,float ri,float yb,float gw,float sl,float row,float l0,float l1,out vec2 n){
 float dr=sdRR(q,c,hi,ri)+gw*1.4;float y=q.y-c.y;float dy;vec2 ny;
 if(row<.5){dy=abs(y)-(yb-gw);ny=vec2(0.,y<0.?-1.:1.);}else if(row<1.5){dy=y+yb+gw;ny=vec2(0.,1.);}else{dy=yb+gw-y;ny=vec2(0.,-1.);}
 float u=q.x-y*sl;float kn=inversesqrt(1.+sl*sl);float d0=(l0+gw-u)*kn,d1=(u-l1+gw)*kn;
 float d=dr;n=vec2(0.);float sel=0.;if(dy>d){d=dy;sel=1.;}if(d0>d){d=d0;sel=2.;}if(d1>d){d=d1;sel=3.;}
 if(sel<.5){vec2 g=imGr(q,c,hi,ri);n=g/max(length(g),.001);}else if(sel<1.5)n=ny;else if(sel<2.5)n=vec2(-1.,sl)*kn;else n=vec2(1.,-sl)*kn;
 return d;}
float imCut(float k,float n,float x0,float W,float id){return x0+W*k/(n+1.)+(h21(vec2(k,id))-.5)*W/(n+1.)*.3;}

/* shading of a plate surface. e: distance in from its edge, bn: outward edge normal, Nf: the face normal */
void imSeg(vec2 q,vec2 px,vec3 Nf,vec2 bn,float e,float BW,float id,IMF f,float Il,float open,float lift,bool metal,out vec3 col,out vec3 em){
 float b=clamp(1.-e/BW,0.,1.);b*=b;vec3 N=normalize(vec3(Nf.xy+bn*b*1.7,Nf.z));
 col=metal?imMetal(N,f.gb):imLacq(q,px,N,id,f.gb,f.tint,f.liq);
 col=mix(col,vec3(.6,.58,.54)*(.55+.55*clamp(-N.y,0.,1.)),imWear(q*1.2+id*3.,b*.9)*.8*(metal?0.:1.));
 /* the hairline where an edge faces the key light */
 col+=vec3(1.,.98,.95)*.16*exp(-e/.28)*max(dot(bn,normalize(IML.xy)),0.)*o1.w*(1.-f.liq);
 /* light from the cavity catches the inner bevel */
 float It=Il/(1.+.35*Il);em=imE(.3+.08*min(Il,1.5))*It*b*(.2+1.1*open)*(1.-f.liq)+(imE(.42)*exp(-e/1.2)*.55+imE(.3)*.22*(1.-.85*imLb))*f.fl;
 col*=1.+.12*lift;
 if(f.sh>0.){/* shield: a thin energy shell over the face; its fresnel edge hugs the rim, ripple crests run out from the finger */
  float dI=length(px-f.lp);float rip=0.;for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float tj=f.rr-float(j)*14.;rip+=exp(-pow((dI-tj)/2.2,2.))*exp(-max(tj,0.)/90.);}rip*=1.4;
  float fres=exp(-max(imRim,0.)/(1.3*imLat))*1.3+exp(-max(imRim,0.)/(5.*imLat))*.22;
  em+=(imE(.33+.12*fres)*fres+imE(.4)*rip*.55+imE(.28)*.05)*f.sh*(1.-.85*imLb);}}
/* shading of the cavity between plates: dark machined floor (it does not move, so it shows parallax), lit from below */
void imCav(vec2 p,float d1,float d2,float Il,IMF f,float id,out vec3 col,out vec3 em){
 float w=d1+d2;float m=min(d1,d2);float open=smoothstep(.3,3.,w);
 /* machined floor: struts and a bolt line; they stand in front of the light as silhouettes */
 vec2 g=mod(p+vec2(id*5.,0.),vec2(15.,5.));float hc=h21(floor((p.x+id*5.)/15.)+vec2(id,3.));float rw=.4+.9*hc;float rib=(1.-smoothstep(rw,rw+.45,min(g.x,15.-g.x)))*step(.35,hc)*.6+(1.-smoothstep(.25,.55,abs(g.x-4.-6.*hc)))*.25;float bolt=1.-smoothstep(.5,.9,length(g-vec2(4.,2.5)));
 float ao=smoothstep(0.,1.6,m);col=imGun(.3+.3*bolt)*(.3+.7*ao)*(1.-.4*rib);
 float x=(d1-d2)/max(w,.6);float body=exp(-x*x*1.1);float core=exp(-x*x*7.);
 float pool=.6+.4*n2(vec2(p.x*.09+id,id*.3));float Ig=Il*(.04+.96*open*open)*pool;float t=Ig/(1.+.35*Ig);
 vec3 eb=imE(.27+.03*min(t,2.))*t*body*(.3+.7*ao)*1.45;
 vec3 ec=imE(.45+.4*min(t*core*pool,1.))*t*core*core*.8*open*smoothstep(1.5,4.,w)*pool;
 em=(eb+ec)*(1.-.8*rib*smoothstep(1.5,3.,w))+imE(.45)*f.fl*(.4+.6*body)*1.;if(f.asmT>=0.)em*=.15+.85*smoothstep(.0,3.,4.-w);}

/* electric arcs: ridged noise drifting fast but smoothly in time; br adds short side branches */
float imArc(vec2 p,float t,float id,float sc){float a=1.-abs(2.*n2(p*sc+vec2(t*7.,id*3.1+t*2.))-1.);float b=1.-abs(2.*n2(p*sc*2.1+vec2(id*1.7-t*9.,t*5.))-1.);
 return pow(a,14.)+pow(b,18.)*.6*smoothstep(.45,.75,n2(p*.25+vec2(t*3.,id)));}
/* a lightning strike from A to B: a jagged path (two octaves of smooth noise across it) with one side branch; returns core, glow */
vec2 imBolt(vec2 p,vec2 A,vec2 B,float sd2){vec2 ab=B-A;float L=max(length(ab),1.);vec2 t=ab/L,nn=vec2(-t.y,t.x);float u=dot(p-A,t);float v=dot(p-A,nn);float uc=clamp(u,0.,L);
 float env=sin(PI*uc/L);float off=(n2(vec2(uc*.11,sd2))-.5)*L*.28*env+(n2(vec2(uc*.45,sd2*3.1))-.5)*3.2*env;
 float d=length(vec2(u-uc,v-off));
 float bu=L*(.35+.3*h21(vec2(sd2,2.)));float bl=L*.35;vec2 bd=normalize(t+nn*(h21(vec2(sd2,5.))>.5?1.:-1.)*.9);vec2 P0=A+t*bu+nn*((n2(vec2(bu*.11,sd2))-.5)*L*.28*sin(PI*bu/L)+(n2(vec2(bu*.45,sd2*3.1))-.5)*3.2*sin(PI*bu/L));
 float bu2=clamp(dot(p-P0,bd),0.,bl);float bo=(n2(vec2(bu2*.4,sd2*7.))-.5)*2.5*(bu2/bl);float d2=length(p-P0-bd*bu2-vec2(-bd.y,bd.x)*bo)+bu2/bl*1.2;
 d=min(d,d2);return vec2(exp(-d/.6),exp(-d/3.));}
/* hologram: the plate goes translucent blue and shows its internal frame */
void imHolo(vec2 q,float hl,float e,float at,float H,inout vec3 col,inout vec3 em){
 vec2 g=abs(mod(q+vec2(5.,3.),vec2(10.,6.))-vec2(5.,3.));float fr=1.-smoothstep(.12,.55,min(g.x,g.y));float dg=1.-smoothstep(.1,.45,abs(mod(q.x-q.y*1.6,14.)-7.));
 float sl=pow(.5+.5*sin(q.y*1.4-at*14.),6.);float edge=exp(-e/.9);
 col=mix(col,vec3(.008,.025,.05)+col*.15,hl*.8);
 em+=imE(.3)*hl*(.14+.6*fr+.25*dg+.9*edge)*(1.-.85*imLb)+imE(.55)*hl*sl*.3*H*(1.-.9*imLb);}
/* micro-missiles: the light of their exhausts on the band lacquer below the canvas trails (same paths as the particles) */
vec3 imMis(vec2 P,vec2 c,vec2 hs,float yb,float bH,float at,float sd,vec4 H4,vec4 G4){vec3 e=vec3(0.);float n=floor(H4.x+.5);float v=(hs.x*2.-10.)/.336*(.6+.4*G4.y);
 float xs=sd>0.?c.x-hs.x+5.:c.x+hs.x-5.;
 for(int k=0;k<6;k++){float fk=float(k);if(fk>=n)break;float t=at-fk*.055-.01;if(t<0.||t>.4)continue;float up=mod(fk,2.)>.5?-1.:1.;float yc=c.y+up*(yb+bH*.5);
  float hx=xs+sd*v*min(t,.336);float al=(hx-P.x)*sd;float fade=t<.336?1.:1.-(t-.336)/.064;float tr=smoothstep(-1.,1.,al)*exp(-max(al,0.)/14.)*step(al,v*min(t,.336)+1.);
  float dy=P.y-yc;e+=imE(.35)*(tr*exp(-dy*dy/5.)*.55+exp(-length(vec2(al,dy))/3.5)*.8)*fade*min(G4.x,1.6);}
 return e;}
/* the plates of a plate, a flush cell or a container shell */
/* whole-face effects (round 5): they use the full face and may pass behind the label in saturated light; their light goes to imFE,
   which skips the label dimming. The composite caps the luminance behind labels so white text keeps 4.5:1. */
void imFace(vec2 p,vec2 c,vec2 hi,float inner,float bz,float best,vec2 ip,float id,IMF f,vec4 E,vec4 G4,vec4 H4,bool plate,inout vec3 col,inout vec3 em){
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;if(at<0.)return;float St=min(G4.x,1.6),Rc=G4.y;
 vec2 u=(p-c)/hi;float seamL=exp(-abs(best)/.55);float bev=best<0.?clamp(1.+best/1.6,0.,1.):0.;
 /* scan: a crisp line sweeps the face there and back; bevels, seams and screws light up behind it as a contour drawing and fade */
 if(abs(act-56.)<.5){float tS=.35*H4.x;float ph=at/tS;float dim=smoothstep(0.,.06,at)*(1.-smoothstep(2.,2.6,ph));col*=1.-.45*dim;em*=1.-.5*dim;
  for(int j=0;j<2;j++){float fj=float(j);float dir=j==0?sd:-sd;float fr=ph-fj;if(fr<0.)continue;float xs=c.x+dir*(-1.1+2.2*min(fr,1.))*(hi.x+1.5);float d=(p.x-xs)*dir;
   float spd=2.2*(hi.x+1.5)/tS;float live=step(fr,1.);float core=exp(-pow(d/.7,2.))*live;float trail=step(d,0.)*exp(d/7.)*live;
   float fp=((p.x-c.x)*dir/(hi.x+1.5)+1.1)/2.2;float age=(fr-fp)*tS;float fade=step(0.,age)*exp(-age/.16);float cont=clamp(seamL*1.2+bev*.35+smoothstep(.3,.5,imLum(col))*1.2,0.,1.);
   imFE+=(imE(.66)*core*2.6*(1.-.75*imLb)+imE(.45)*trail*.5*(1.-.4*imLb)+imE(.48)*cont*fade*1.1*(.3+.7*H4.y))*St;}}
 /* vents: the whole face becomes a louvre of wide slats that tilt open; lit top edges, dark undersides, blue glow between them, then close */
 else if(abs(act-60.)<.5&&f.vent>0.){float ns=H4.x>=4.?5.:3.;float o=f.vent;o=o*o*(3.-2.*o);float sh=2.*hi.y/ns;float yy=p.y-(c.y-hi.y);float i=clamp(floor(yy/sh),0.,ns-1.);
  float v=yy/sh-i-.5;v+=.008*sin(p.x*.3+tm*9.+i*2.)*o*H4.y;float th=o*.8;float hv=.5*cos(th)-.035;float m=smoothstep(0.,.06,o);
  float onS=smoothstep(.04,-.04,abs(v)-hv);float vs=clamp((v+hv)/(2.*hv),0.,1.);
  vec3 sl=mix(col*.55,imGun(.6),.55)*(1.25-.9*vs)+vec3(.85,.87,.9)*exp(-vs*2.*hv*sh/.7)*(.35+.65*sin(th))*.9*o1.w;sl*=1.-.6*smoothstep(.7,1.,vs)*sin(th);
  float gp=clamp((abs(v)-hv)/max(.5-hv,.02),0.,1.);float dep=sin(gp*PI*.5+PI*.5*step(0.,v));float flick=.85+.15*sin(tm*7.+i*2.3+p.x*.08);
  vec3 gc=imGun(.05);vec3 ge=imE(.29+.08*H4.y)*(.35+.9*(1.-gp))*(.8+.6*H4.y)*flick*o*St;
  col=mix(col,mix(gc,sl,onS),m);em=mix(em,vec3(0.),m);imFE+=ge*(1.-onS)*m*(1.-.3*imLb)+imE(.3)*onS*exp(-vs*2.*hv*sh/1.2)*o*.35*St;}
 /* power surge: every seam charges with a rising flicker, then one branching discharge across the face, then the seams glow on */
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;
  if(t2<0.){float q=at/tb;float fl=.7+.3*sin(at*83.+id)*sin(at*41.);imFE+=imE(.36+.3*q)*seamL*q*q*1.9*fl*St+imE(.3)*bev*q*q*.25*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-pow((t2-.1)/.03,2.))*.8;vec2 A=vec2(c.x-sd*(hi.x+1.),c.y+hi.y*.25),B=vec2(c.x+sd*(hi.x+1.),c.y-hi.y*.2);
   vec2 bo=imBolt(p,A,B,id+floor(t2*12.)*0.);vec2 Bm=mix(A,B,.45);vec2 b2=imBolt(p,Bm,vec2(Bm.x+sd*hi.x*.4,c.y+hi.y*.95),id+17.);vec2 b3=imBolt(p,mix(A,B,.7),vec2(c.x+sd*hi.x*.6,c.y-hi.y*.95),id+29.);
   bo=max(bo,max(b2*.8,b3*.7));vec3 hot=mix(imE(.95),imE(.5),imLb);
   imFE+=(hot*bo.x*2.4+imE(.45)*bo.y*.9)*dk*St+imE(.38)*seamL*(exp(-t2/.45)*1.3+dk*.6)*St+imE(.3)*bev*exp(-t2/.3)*.3*St;col*=1.+.25*exp(-t2/.1);}}
 /* showroom glint: a wide studio highlight crosses the lacquer, flake flares inside it */
 else if(abs(act-62.)<.5){float bw=.3*H4.x;float gx=(u.x*sd*hi.x/(hi.x+14.)+u.y*hi.y/(hi.x+14.)*.45);float gpos=-1.4+2.8*smoothstep(0.,.55,at);
  float band=exp(-pow((gx-gpos)/bw,2.))*(1.-smoothstep(.75,.92,at))*St;float sharp=exp(-pow((gx-gpos)/(bw*.16),2.))*(1.-smoothstep(.75,.92,at))*St;
  vec2 fh=h22(floor(p*1.4)+id*5.);float fk=step(.9,fh.x)*(.6+.4*sin(tm*12.+fh.y*30.));
  imFE+=col*band*2.6+mix(vec3(.95),imE(.5),imLb)*sharp*.9+vec3(1.,.97,.92)*fk*band*1.6*H4.y*(1.-.6*imLb);}
 /* thruster: the lacquer above the jet takes its heat */
 else if(abs(act-54.)<.5&&f.heat>0.){imFE+=vec3(1.,.42,.12)*f.heat*.55*exp(-max(c.y+hi.y-p.y,0.)/(hi.y*.45))*(1.-.6*imLb);}
}
void imPlate(vec2 P0,vec2 c,vec2 hs,float rad,float bz,float bH,float nT,float nC,float id,float hov,IMF f,vec4 E,vec4 G4,vec4 H4,vec2 ip,bool plate,bool metal,
  out vec3 col,out vec3 em,out float cov,out float inner){
 col=vec3(0.);em=vec3(0.);vec2 p=P0;
 float d=sdRR(p,c,hs,rad);cov=clamp(.5-d,0.,1.);inner=-d;if(d>1.)return;
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;float St=min(G4.x,1.6);
 vec2 hi=hs-vec2(bz);float ri=max(rad-bz,1.);float yb=hi.y-bH;float gw=.32;float sl=.32;float W=hi.x*2.;float x0=c.x-hi.x;
 float Il=f.I*(1.+f.lk*exp(-dot(p-f.lp,p-f.lp)/(22.*22.)));float open=smoothstep(0.,3.,max(f.g,f.gB));
 if(inner<bz){
  float tb=clamp(1.-inner/max(bz,.1),0.,1.);vec2 gr=imGr(p,c,hs,rad);vec3 N=normalize(vec3(gr*(.3+1.4*tb*tb),1.));
  float al=abs(gr.y)>abs(gr.x)?p.x:p.y;col=metal?imMetal(N,f.gb*.5):imGold(N,al,inner,f.gb*.6);
  col=mix(col,vec3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(p*1.3+id,tb)*.85*(metal?0.:1.));
  float lip=smoothstep(bz-.8,bz,inner);col*=1.-.55*lip;float It=Il/(1.+.35*Il);if(f.sh>0.)em+=imE(.36)*f.sh*smoothstep(.2,bz,inner)*.9*imLat;float gy=yb+min(f.g,bH*.55)*.5;
  float near=exp(-abs(abs(p.y-c.y)-gy)/4.)*step(.5,bH)*open;em=imE(.3)*It*(lip*.6+.35*(.3+.7*N.z))*near*(.4+.6*imLum(col)*3.)+imE(.3)*It*lip*.05;
  /* heat on the metal near the thruster channel */
  if(f.heat>0.){float hy=c.y+yb+f.gB*.5;em+=vec3(1.,.42,.12)*f.heat*.55*exp(-abs(p.y-hy)/5.)*exp(-abs(p.x-(sd>0.?c.x-hs.x:c.x+hs.x))/(hs.x*.9));}
  return;}
 /* find the segment under this pixel: the nearest two distances also give the cavity width */
 float best=1e4,second=1e4,bseg=0.,brow=0.,blift=0.,bfl=0.;vec2 bn=vec2(0.),bq=p;
 float asT=abs(act-51.)<.5?-1.:f.asmT;
 for(int rr=0;rr<3;rr++){float row=float(rr);if(row>.5&&bH<.5)break;float n=row<.5?nC:nT;
  for(int k=0;k<6;k++){float fk=float(k);if(fk>n)break;
   float l0=k==0?-1e4:imCut(fk,n,x0,W,id+row*7.);float l1=fk+1.>n?1e4:imCut(fk+1.,n,x0,W,id+row*7.);
   float xm=clamp((max(l0,x0)+min(l1,x0+W))*.5,x0,x0+W);vec2 sh=vec2(0.);float lf=0.;
   if(row<.5)sh=f.cd;else{float gg=min(f.g,bH*.55);sh.y=row<1.5?-gg:gg+min(f.gB,bH*.75);sh.x=sign(xm-ip.x)*f.sp*(.4+.6*abs(xm-ip.x)/max(W*.5,1.));}
   float sfl=0.;if(asT>=0.){float un=(xm-x0)/W;un=sd>0.?un:1.-un;float tl=.12+(row<.5?.62*(.5+H4.x*.1):un*.45*H4.x*.2)/H4.y;float a=clamp((asT-tl+.18)/.18,0.,1.);float ar=1.-a;
    if(row<.5){sh+=vec2(0.,-ar*(plate?1.2:2.6)*smoothstep(0.,.06,asT));lf=ar*.6;}else{sh+=vec2(-sd*ar*ar*W*(plate?.35:.7),(row<1.5?-1.:1.)*ar*2.);lf=ar*step(.001,a)+step(a,.001)*2.;}sfl=asT>tl?exp(-(asT-tl)/.07):0.;}
   if(lf>1.5)continue;
   vec2 n2v;float s=imSegD(p-sh,c,hi,ri,yb,gw,sl,row,l0,l1,n2v);
   if(s<best){second=best;best=s;bn=n2v;bq=p-sh;bseg=fk;brow=row;blift=lf;bfl=sfl;}else second=min(second,s);}}
 second=min(second,max(inner-bz,0.));
 /* anti-aliased plate edges: near an edge both the plate and the cavity are shaded and blended over ~1 px */
 float aw=.55;vec3 cC=vec3(0.),eC=vec3(0.);
 if(best>-aw){imCav(p,max(best,0.),max(second,0.),Il,f,id,cC,eC);
  /* the side wall of a band that has slid away: its thickness shows, dark lacquer lit from below */
  if(brow>.5){float swd=min(min(f.g,bH*.55)*.5,2.4);float face=bn.y*(brow<1.5?1.:-1.);if(face>.6&&swd>.2&&best<swd){float u=max(best,0.)/swd;
   cC=mix(cC,o1.rgb*o1.rgb*(.12+.25*(1.-u))+vec3(.04),1.-smoothstep(swd-.4,swd+.1,best));eC=mix(eC,imE(.29)*(Il/(1.+.35*Il))*(.15+.6*u),1.-smoothstep(swd-.4,swd+.1,best));}}}
 if(best<aw){
  vec2 q=bq;float ux=clamp((q.x-c.x)/hi.x,-1.,1.),vy=clamp((q.y-c.y)/hi.y,-1.,1.);
  vec3 em2=vec3(0.);vec3 Nf=vec3(.2*ux*abs(ux),.46*vy,1.);if(brow>.5)Nf.y+=(brow<1.5?-.55:.55)*smoothstep(0.,4.,f.g);
  if(f.liq>0.){vec2 u0=clamp((P0-c)/hi,-1.,1.);Nf=mix(Nf,vec3(.15*u0.x*abs(u0.x),.3*u0.y,1.),min(f.liq*1.5,1.));}
  /* pressure ring (repulsor) and liquid ripples bend the surface */
  if(abs(act-52.)<.5&&f.rr>0.){float dI=length((P0-c)*vec2(1.,hs.x/max(hs.y,1.)*.6+.4));float bp=(dI-f.rr)/(f.ra>0.?6.:3.5);float cr=exp(-bp*bp);
   if(f.ra>0.){Nf.xy+=(P0-c)/max(length(P0-c),1.)*(-2.*bp*cr)*f.ra*1.8;em2+=imE(.45)*exp(-pow((dI-f.rr)/2.2,2.))*f.ra*1.3+imE(.3)*cr*f.ra*.25;col*=1.-.4*exp(-pow((dI-f.rr+6.)/4.,2.))*min(f.ra,1.);}else em2+=imE(.33+.25*-f.ra)*cr*(-f.ra)*3.4;}
  if(f.liq>0.){float dI=length(P0-ip);float rp=sin((dI-f.rr)*.16*(.6+.4*f.ra)+tm*1.5)*exp(-max(f.rr-dI,0.)/40.);Nf.xy+=(P0-ip)/max(dI,1.)*rp*.28*f.liq;}
  if(f.sh>0.){float dI=length(P0-f.lp);for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float tj=f.rr-float(j)*14.;float bp=(dI-tj)/3.;Nf.xy+=(P0-f.lp)/max(dI,1.)*(-2.*bp*exp(-bp*bp))*.35*f.sh;}}
  float BW=plate?1.5:1.05;imRim=inner-bz;
  imSeg(q,P0,Nf,bn*(1.-f.liq),-best,BW,id+bseg*3.+brow*11.,f,Il,smoothstep(.25,2.8,second+best),blift,metal,col,em);em+=em2*(1.-.9*imLb);
  if(bfl>0.)em+=imE(.42+.3*bfl)*bfl*(exp(-(-best)/.9)*1.6+.12)*min(G4.x,1.6)*(1.-.85*imLb);
  if(f.gl2>0.)em+=(col*1.6+vec3(.9,.92,.95)*.22*(.3+.7*exp(-(-best)/1.2)))*f.gl2*(1.-.85*imLb);
  if(brow<.5)col*=1.+.14*f.ch;
  /* volume: light spills from the open band gaps onto the plates as a soft blue falloff, and tints the lacquer */
  {float gg=min(f.g,bH*.55);float dg=max(abs(abs(P0.y-c.y)-(yb+gg*.5+(P0.y>c.y?f.gB*.5:0.)))-gg*.5-(P0.y>c.y?f.gB*.5:0.),0.);float oG=smoothstep(.3,3.,gg+(P0.y>c.y?f.gB:0.))*step(.5,bH);
   float It=Il/(1.+.35*Il);float spl=It*oG*(exp(-dg/7.)*.36+exp(-dg/2.)*.32)*(1.-f.liq);em+=imE(.27)*spl;col=mix(col,col*vec3(.6,.72,1.),clamp(spl,0.,1.)*.35);
   if(f.vent>0.&&brow<.5)em+=vec3(1.,.42,.12)*f.heat*1.4*exp(-max(yb-(P0.y-c.y),0.)/(1.5+3.*H4.y))*(.7+.3*sin(P0.x*.5-tm*6.))*(1.-.85*imLb);
   if(abs(act-57.)<.5&&at>=0.&&bH>.5)em+=imMis(P0,c,hs,yb,bH,at,sd,H4,G4)*(1.-.85*imLb);}
  /* the suit-up side face: a thin strip of bare metal on the leading edge of a segment still sliding in */
  if(blift>0.){float sf=exp(-(-best)/.8)*max(dot(bn,vec2(sd,0.)),0.);col=mix(col,imGold(vec3(sd*.6,-.2,.77),q.y,q.x,0.)*1.2,sf*blift);em+=imE(.4)*Il*sf*blift*.5;}
  /* fasteners at the segment ends on a tall band */
  if(plate&&brow>.5&&bH>=6.&&o4.x>.2&&f.liq<.5){float yc=c.y+(brow<1.5?-1.:1.)*(yb+bH*.5);float ys=q.y-yc;
   float n=nT;float l0=bseg<.5?x0+4.:imCut(bseg,n,x0,W,id+brow*7.);float l1=bseg+1.>n?x0+W-4.:imCut(bseg+1.,n,x0,W,id+brow*7.);
   for(int s=0;s<1;s++){if(l1-l0<16.)break;float xs=(mod(bseg+brow,2.)<.5?l0+3.4:l1-3.4)+(yc-c.y)*sl;vec2 dq=vec2(q.x-xs,ys);float r=length(dq);float m=1.-smoothstep(.75,1.1,r);float rec=1.-smoothstep(1.05,1.5,r);
    col=mix(col,col*.3,rec*(1.-m));float hh=h21(vec2(bseg+float(s),id));vec2 s2=vec2(cos(hh*3.),sin(hh*3.));vec3 hd=vec3(.34,.35,.37)*(.6-.5*dq.y)+vec3(.5)*pow(max(0.,1.-length(dq-vec2(-.3,-.35))*1.4),3.)*o1.w;
    hd*=1.-.75*(1.-smoothstep(.1,.28,abs(dot(dq,vec2(-s2.y,s2.x)))))*step(r,.7);col=mix(col,hd,m);}}
  /* cooling vents: horizontal slats in the bottom band rotate open in banks; lit top edges, dark undersides, glow between them */
  if(f.vent>0.&&brow>1.5&&false){float nv=floor(H4.x+.5)+2.;float span=min(W-8.,nv*13.);float gw2=span/nv;float x1=c.x-span*.5;float kk=floor((q.x-x1)/gw2);
   if(kk>=0.&&kk<nv&&-best>.6){float gx=q.x-x1-(kk+.5)*gw2;float inG=1.-smoothstep(gw2*.5-1.6,gw2*.5-.9,abs(gx));
    float o=clamp(f.vent*1.3-.12*abs(kk-(nv-1.)*.5)/max(nv,1.)*2.,0.,1.);o=o*o*(3.-2.*o);
    float y0b=c.y+yb+.9,h=max(bH-1.8,2.);float ns=max(2.,floor(h/2.4));float v=clamp((q.y-y0b)/h,0.,.999)*ns;float fr=fract(v);float gap=.62*o;
    float inS=step(fr,1.-gap);float top=exp(-fr/.12);float und=smoothstep(1.-gap-.25,1.-gap,fr)*inS;
    vec3 sc=imMetal(normalize(vec3(0.,-.7*(1.-o)+.5*o,.6)),0.)*1.6+vec3(.25)*top*o1.w*(.4+.6*o);sc*=1.-.7*und;
    float dep=(1.-inS)*sin(clamp((fr-(1.-gap))/max(gap,.01),0.,1.)*PI);float flick=.85+.15*sin(tm*7.+kk*2.3+floor(v)*1.7);
    vec3 ge=imE(.3+.1*H4.y)*dep*(1.2+1.2*H4.y)*St*o*flick;
    float m=inG*step(.0,q.y-y0b+.3)*step(q.y-y0b,h+.3);
    col=mix(col,mix(imGun(.05),sc,inS),m);em=mix(em,ge+imE(.3)*top*inS*o*.25*St,m);
    col=mix(col,imGun(.02),(1.-inG)*step(abs(gx),gw2*.5)*m*0.);}}
 }else{
  col=cC;em=eC;}
 if(best>-aw&&best<aw){float a=smoothstep(-aw,aw,-best);col=mix(cC,col,a);em=mix(eC,em,a);}
 /* the scan: a low raking light crosses the relief; bevels that face it flare, flat lacquer barely changes */
 if(f.rk>-5.){/* scan: one soft band of raking light crosses the face with a short fading trail; bevels, screws and lacquer catch it */
  float ux=(p.x-c.x)/hs.x;float sv=(ux-f.rk)*f.run;float L=exp(-pow(sv/.2,2.))+exp(min(sv,0.)/.3)*step(sv,0.)*.35*smoothstep(-1.6,-.2,sv);
  float b=best<0.?clamp(1.-(-best)/1.6,0.,1.):0.;float k=St*(.04+.96*H4.y)*(plate?1.:1.5)*(1.-.85*imLb);
  if(best<0.)em+=(col*2.4+vec3(.5,.56,.66)*(.05+.4*b))*L*k;else em+=imE(.3)*L*k*.06;}
 /* power surge and hologram: light runs inside the seams */
 if(f.hl>0.)imHolo(p-c,f.hl,max(-best,0.),at,H4.y,col,em);
 imFace(p,c,hi,inner,bz,best,ip,id,f,E,G4,H4,plate,col,em);
}

/* cooling vents on a round part: radial louvres across the lower half */
void imVentR(vec2 q,float r,float ang,float r0,float r1,IMF f,vec4 H4,vec4 G4,inout vec3 col,inout vec3 em){if(f.vent<=0.)return;
 float nv=floor(H4.x+.5)+2.;float a=ang-PI*.5;if(abs(a)>1.35)return;float pitch=2.7/nv;float rm2=(r0+r1)*.5;float as=a;float k=floor((as+1.35)/pitch);float ac=-1.35+(k+.5)*pitch;
 float tk=clamp(f.vent*1.25-.08*abs(k-(nv-1.)*.5),0.,1.);float w=pitch*.62*tk*rm2;float dx=(as-ac)*rm2;float inR=smoothstep(r0,r0+.6,r)*smoothstep(r1,r1-.6,r);
 float m=(1.-smoothstep(w*.5-.3,w*.5+.2,abs(dx)))*inR;float dep=clamp(1.-abs(dx)/(w*.5+.01),0.,1.);
 col=mix(col,imGun(.08),m);em=mix(em,imE(.3+.12*H4.y)*dep*(1.4+1.6*H4.y)*min(G4.x,1.6)*tk,m);
 float lip=exp(-pow((dx-w*.5-.45)/.4,2.))*tk*inR;col=mix(col,vec3(.42,.44,.47)*o1.w+vec3(.05),lip*.85);col*=1.-.6*exp(-pow((dx+w*.5+.35)/.4,2.))*tk*inR;}
/* round icon button: six lacquer sectors on a dark cavity, a gold rim, dark glass in the middle under the icon (scaled to r 19.5) */
/* whole-face effects on a ring: glass (r<14.6), sectors, gold rim (r>18.6) */
void imFaceR(vec2 q,float r,float ang,float best,float id,IMF f,vec4 E,vec4 G4,vec4 H4,inout vec3 col,inout vec3 em){
 float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;if(at<0.)return;float St=min(G4.x,1.6),Rc=G4.y;float zone=r<14.6?0.:r<18.6?1.:2.;
 float seamL=zone>.5&&zone<1.5?exp(-abs(best)/.55):0.;float bev=zone>.5&&zone<1.5&&best<0.?clamp(1.+best/1.6,0.,1.):0.;
 /* scan: a radar line sweeps once round over glass and rim; sector edges and screws light up behind it and fade */
 if(abs(act-56.)<.5){float tS=.7*H4.x;float ph=at/tS;float dim=smoothstep(0.,.06,at)*(1.-smoothstep(1.,1.4,ph));col*=1.-.45*dim;em*=1.-.5*dim;
  float as=-PI*.5+sd*TAU*min(ph,1.);float dA=mod((as-ang)*sd,TAU);float dl=min(dA,TAU-dA)*max(r,2.);float live=step(ph,1.);
  float core=exp(-pow(dl/.8,2.))*live;float trail=exp(-dA/.55)*live;float age=dA/TAU*tS;float fade=exp(-age/.16)*step(0.,ph);
  float cont=clamp(seamL*1.2+bev*.35+smoothstep(.3,.5,imLum(col))*1.2+(zone>1.5?.5:0.),0.,1.);
  imFE+=(imE(.66)*core*2.4*(1.-.7*imLb)+imE(.42)*trail*(zone<.5?.55:.25)*(1.-.5*imLb)+imE(.48)*cont*fade*(1.-step(ph,0.))*1.1*(.3+.7*H4.y)*step(.5,zone))*St;}
 /* surge: the sector seams charge with a flicker, then a branching bolt crosses the glass rim to rim */
 else if(abs(act-59.)<.5){float tb=.25*H4.x;float t2=at-tb;
  if(t2<0.){float u=at/tb;float fl=.7+.3*sin(at*83.+id)*sin(at*41.);imFE+=imE(.36+.3*u)*seamL*u*u*1.9*fl*St+imE(.3)*exp(-abs(r-14.6)/.8)*u*u*.8*fl*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-pow((t2-.1)/.03,2.))*.8;float a1=-PI*.15;vec2 A=vec2(cos(a1),sin(a1))*-17.*sd,B=-A;vec2 bo=imBolt(q,A,B,id+3.);
   vec2 b2=imBolt(q,mix(A,B,.5),vec2(cos(1.9),sin(1.9))*16.5,id+17.);bo=max(bo,b2*.8);vec3 hot=mix(imE(.95),imE(.5),imLb);
   imFE+=(hot*bo.x*2.4+imE(.45)*bo.y*.9)*dk*St+imE(.38)*(seamL+exp(-abs(r-14.6)/.8)*.6)*(exp(-t2/.45)*1.3+dk*.6)*St;}}
 /* iris vents: glow in the glass round the opening blades */
 else if(abs(act-60.)<.5&&f.vent>0.){imFE+=imE(.3+.08*H4.y)*f.vent*(exp(-max(14.6-r,0.)/1.2)*step(r,14.6)*.7)*(.8+.6*H4.y)*St;}
 /* glint: an arc of studio light sweeps round the rim and over the glass */
 else if(abs(act-62.)<.5){float ga=-PI*.85+sd*TAU*.95*smoothstep(0.,.6,at);float dA=abs(mod(ang-ga+PI,TAU)-PI);float dl=dA*max(r,3.);float k=(1.-smoothstep(.75,.92,at))*St;
  float band=exp(-pow(dl/(5.*H4.x),2.))*k;float sharp=exp(-pow(dl/1.,2.))*k;
  vec2 fh=h22(floor(q*1.3)+id*5.);float fk=step(.9,fh.x)*(.6+.4*sin(tm*12.+fh.y*30.));
  if(zone>.5)imFE+=col*band*2.8+vec3(.75,.78,.82)*band*.3+vec3(.95)*sharp*(zone>1.5?1.2:.8)+vec3(1.,.97,.92)*fk*band*1.4*H4.y;
  else imFE+=vec3(.55,.62,.75)*exp(-pow(dl/(3.5*H4.x),2.))*k*.35*smoothstep(4.,13.,r)+imE(.45)*sharp*.3*smoothstep(4.,13.,r);}
}
void imRing(vec2 q,vec2 px,float id,float hov,IMF f,vec4 E,vec4 G4,vec4 H4,out vec3 col,out vec3 em,out float cov,out float inner){
 col=vec3(0.);em=vec3(0.);float r=length(q);float ang=atan(q.y,q.x);float act=E.x,at=E.y,sd=E.z>=0.?1.:-1.;
 float bd=r-19.5;cov=clamp(.5-bd,0.,1.);inner=-bd;if(bd>1.)return;
 float Il=f.I*.65*(1.+f.lk*.3);vec2 nr=q/max(r,1.);float open=smoothstep(0.,2.4,f.g*.6);
 if(r>18.6){float tb=clamp((r-18.6)/.9,0.,1.);vec3 N=normalize(vec3(nr*(.25+tb*tb*1.3),1.));col=imGold(N,ang*19.,r,f.gb*.6);
  col=mix(col,vec3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(q*1.4+id,tb)*.85);float lip=smoothstep(18.95,18.6,r);col*=1.-.5*lip;em=imE(.4)*(Il/(1.+.5*Il))*lip*.08+imE(.36)*f.sh*smoothstep(19.4,18.7,r)*.9*imLat;
  if(f.heat>0.)em+=vec3(1.,.42,.12)*f.heat*.5*smoothstep(.2,1.,q.y/19.5);imFaceR(q,r,ang,-1.,id,f,E,G4,H4,col,em);return;}
 /* six sectors; each moves out along its bisector */
 float sg=TAU/6.;float best=1e4,second=1e4,bk=0.,blift=0.,bfl=0.;vec2 bn=vec2(0.),bq=q;
 for(int k=0;k<6;k++){float fk=float(k);float ac=-PI+(fk+.5)*sg;vec2 bi=vec2(cos(ac),sin(ac));float sh=min(f.g*.85,1.8)+f.vent*(.5+.3*H4.y);float lf=0.;float qrot=0.;float sfl=0.;
  if(f.asmT>=0.){float un=fract(fk/6.+(sd>0.?0.:.5));float tl=.12+un*.5*H4.x*.2/H4.y;float a=clamp((f.asmT-tl+.18)/.18,0.,1.);float ar=1.-a;if(a<.001)continue;sh+=ar*ar*9.;lf=ar;qrot=ar*ar*.9*sd;sfl=f.asmT>tl?exp(-(f.asmT-tl)/.07):0.;}
  vec2 qs=q-bi*sh;if(qrot!=0.){float cr=cos(qrot),sr=sin(qrot);qs=mat2(cr,sr,-sr,cr)*qs;}if(f.vent>0.){float tl=f.vent*.55*sd;float cr=cos(tl),sr=sin(tl);vec2 pc=bi*16.9;qs=mat2(cr,sr,-sr,cr)*(qs-pc)+pc;}float rs=length(qs);float da=mod(atan(qs.y,qs.x)-ac+PI*3.,TAU)-PI;
  float dA=(abs(da)-sg*.5)*rs+.34;float dR=max(15.3+.34-rs,rs-18.45);float s=max(dA,dR);
  vec2 n;if(dA>dR){vec2 t=vec2(-sin(ac+sign(da)*sg*.5),cos(ac+sign(da)*sg*.5));n=t*sign(da);}else n=rs>16.9?qs/rs:-qs/rs;
  if(s<best){second=best;best=s;bn=n;bq=qs;bk=fk;blift=lf;bfl=sfl;}else second=min(second,s);}
 second=min(second,min(max(18.6-r,0.),max(r-14.6,0.)));
 if(r<14.6){/* dark glass over the picture, a soft dome reflection; the cavity light falls off into it */
  col=vec3(.01,.015,.022)+vec3(.6,.65,.7)*pow(max(0.,1.-length(q-vec2(-4.5,-6.5))/5.),2.)*.1*o1.w;em=imE(.3)*(Il/(1.+.5*Il))*exp(-(14.6-r)/1.1)*.18+vec3(.8,.85,.92)*f.gl2*.3*(1.-.85*imLb);
  if(f.liq>0.){vec3 Ng=normalize(vec3(q/14.6*.7+nr*sin(r*.4-tm*1.5)*.25,1.));col=mix(col,imChrome(imRef(Ng),Ng,px),f.liq*.9);}
  if(f.sh>0.){float rp=0.;for(int j=0;j<4;j++){if(float(j)>=f.ra)break;rp+=exp(-pow((r-(f.rr*.5-float(j)*7.))/1.4,2.));}em+=(imE(.3)*exp(-(14.6-r)/1.6)*.5+imE(.4)*rp*.5+imE(.27)*.06)*f.sh*(1.-.85*imLb);}
 }else if(best<.45){
  float t=clamp((length(bq)-16.9)/1.6,-1.,1.);vec3 Nf=vec3(bq/max(length(bq),1.)*t*.6+vec2(0.,-.04),1.);
  if(f.liq>0.){float dI=length(q);Nf.xy+=nr*sin(dI*.35-tm*1.5)*.3*f.liq;}
  vec3 em2=vec3(0.);if(abs(act-52.)<.5&&f.rr>0.){float bp=f.ra>0.?(r-f.rr*.55)/3.:(r-(18.6-3.5*(-f.ra)))/1.2;float cr=exp(-bp*bp);
   if(f.ra>0.){Nf.xy+=nr*(-2.*bp*cr)*f.ra*1.4;em2+=imE(.45)*exp(-pow((r-f.rr*.55)/1.3,2.))*f.ra*1.4+imE(.3)*cr*f.ra*.3;}else em2+=imE(.33+.25*-f.ra)*cr*(-f.ra)*3.4;}
  if(f.sh>0.){for(int j=0;j<4;j++){if(float(j)>=f.ra)break;float bp=(r-(f.rr*.5-float(j)*7.))/2.;Nf.xy+=nr*(-2.*bp*exp(-bp*bp))*.4*f.sh;}}
  imRim=(18.6-r)*1.6;imSeg(bq*1.3,px,Nf,bn,-best,1.1,id+bk,f,Il,smoothstep(.25,2.8,second+best),blift,false,col,em);em+=em2;
  if(bfl>0.){em+=imE(.42+.3*bfl)*bfl*(exp(-(-best)/.7)*1.6+.12)*min(G4.x,1.6);imFE+=imE(.6)*bfl*exp(-abs(best)/.6)*2.4*min(G4.x,1.6);col+=imGold(vec3(nr*.6,.77),r,ang,0.)*bfl*exp(-(18.45-length(bq))/.7)*1.2;}
  if(f.gl2>0.)em+=(col*1.8+vec3(.9,.92,.95)*.3*(.3+.7*exp(-(-best)/.8)))*f.gl2;
  {float It=Il/(1.+.35*Il);float oR=smoothstep(.3,2.5,f.g*.85);float spl=It*oR*(exp(-(-best)/3.)*.2+exp(-(-best)/1.2)*.22);em+=imE(.27)*spl;col=mix(col,col*vec3(.6,.72,1.),clamp(spl,0.,1.)*.35);}
  col*=1.+.1*hov;
  if(mod(bk,2.)<.5){vec2 sp=vec2(cos(-PI+(bk+.5)*sg),sin(-PI+(bk+.5)*sg))*16.9;vec2 dq=bq-sp;float rr=length(dq);float m=1.-smoothstep(.65,1.,rr);col=mix(col,col*.35,(1.-smoothstep(.95,1.35,rr))*(1.-m));col=mix(col,vec3(.36,.37,.39)*(.75-.4*dq.y),m);}
  if(blift>0.){float sf=exp(-(-best)/.8);col=mix(col,imGold(vec3(nr*.6,.77),r,ang,0.),sf*blift);}
  if(best>-.45){vec3 cC,eC;imCav(q*1.2,max(best,0.),max(second,0.),Il,f,id,cC,eC);float a=smoothstep(-.45,.45,-best);col=mix(cC,col,a);em=mix(eC,em,a);}
 }else{imCav(q*1.2,best,second,Il,f,id,col,em);
}
  /* thruster on a ring: a tapered jet runs round the channel between the sectors and the glass, spilling onto both */
  if(f.jet>0.){float a0=PI*.5;float da=mod((ang-a0)*sd+TAU,TAU);float L=TAU*.85*(.25+.6*H4.y)*(1.-exp(-at/.1));float u=min(da/max(L,.001),1.);float nd=floor(H4.x+.5)+1.;float on2=step(da,L)*smoothstep(0.,.15,da);
   float w=.7+1.1*sqrt(u)*(1.-.6*smoothstep(.6,1.,u));float band=exp(-pow((r-15.)/w,2.));float dia=pow(abs(cos(u*PI*nd*1.5)),12.)*(1.-.6*u);
   float core=exp(-pow((r-15.)/(w*.35),2.))*pow(1.-u,1.4);float halo=exp(-abs(r-15.)/2.4)*(1.-u);
   em+=(imE(.3+.08*(1.-u))*band*1.6+imE(.78+.2*(1.-u))*core*1.6+imE(.85)*dia*band*1.3+imE(.28)*halo*.35)*f.jet*on2*(1.-.85*imLb);
   /* the nozzle: a lit bell at the bottom of the ring */
   float nz=exp(-length(q-vec2(0.,15.))/1.6)*smoothstep(0.,.1,f.jet);em+=imE(.85)*nz*1.2*f.jet;}
 if(f.hl>0.){imHolo(q*.8,f.hl,r<14.6?3.:max(-best,0.),at,H4.y,col,em);if(r<14.6)em+=imE(.3)*f.hl*exp(-pow((r-14.)/1.,2.))*.8;}
 imFaceR(q,r,ang,r<14.6?1.:best,id,f,E,G4,H4,col,em);
}

/* the arc reactor: housing with fasteners, a ring of ten coils, a ring of light and a glass lens with a soft core */
/* play disc versions of thruster, glint, surge, unibeam and vents (disc units: lens <20.8, coils 26.6-33.4, housing 33.4-36.6, gold 36.6-38) */
vec3 imDiscFx(vec2 q,float r,float ang,float act,float at,float sd,float St,vec4 H4,IMF f,float id,inout vec3 col){
 vec3 a=vec3(0.);float cs=TAU/10.;float kk=floor((ang+PI)/cs);float am=ang+PI-(kk+.5)*cs;float gapD=(cs*.5-abs(am))*max(r,1.);
 float cb=smoothstep(26.2,27.,r)*(1.-smoothstep(33.,33.8,r));float lens=1.-smoothstep(20.,21.,r);float gold=smoothstep(36.3,36.8,r)*(1.-smoothstep(37.7,38.2,r));float hz=smoothstep(33.2,33.8,r)*(1.-smoothstep(36.4,36.9,r));
 if(abs(act-54.)<.5){
  /* thruster: a plume runs round the coil channel, venting from the gaps between the coils, with shock diamonds; the copper behind it glows with heat */
  float e=smoothstep(0.,.06,at)*(1.-smoothstep(.72,.98,at));float H=PI*.5+sd*TAU*(.1+1.1*smoothstep(0.,.92,at));
  float bh=mod((H-ang)*sd+TAU*4.,TAU);float Lp=TAU*(.06+.58*H4.y)*(1.-exp(-at/.1));float u=bh/max(Lp,.01);float on2=step(u,1.);
  float w=(.8+2.*sqrt(min(u,1.)))*(1.-.45*smoothstep(.6,1.,u))*(.55+.15*H4.x)*(.6+.4*H4.y);float dr=r-30.;
  float body=exp(-pow(dr/w,2.))*pow(max(1.-u,0.),.7);float core=exp(-pow(dr/(w*.32),2.))*pow(max(1.-u,0.),1.5);float nd=floor(H4.x+.5)+2.;
  float dia=pow(abs(cos(u*PI*nd)),14.)*exp(-pow(dr/(w*.55),2.))*(1.-.6*u)*step(.05,u);
  float vent=exp(-pow(gapD/.9,2.))*exp(-pow(dr/2.6,2.))*(1.-u);float head=exp(-bh*bh/.012)*exp(-pow(dr/2.,2.));
  float heat=exp(-bh/max(Lp*1.2,.2))*smoothstep(0.,.15,at)*(1.-smoothstep(.85,1.4,at));
  a+=(imE(.3+.08*(1.-u))*body*1.5+imE(.74+.2*(1.-u))*core*1.9+imE(.85)*dia*2.4+imE(.62)*vent*1.4)*on2*e*St+imE(.9)*head*2.2*e*St+vec3(1.,.42,.12)*heat*cb*.45*St;}
 else if(abs(act-62.)<.5){
  /* glint: one arc of studio light sweeps round the gold housing, with a soft streak over the edge of the lens */
  float ga=-PI*.85+sd*TAU*.95*smoothstep(0.,.6,at);float dA=abs(mod(ang-ga+PI,TAU)-PI);float k=(1.-smoothstep(.75,.92,at))*St*smoothstep(0.,.04,at);
  float dl=dA*max(r,3.);float band=exp(-pow(dl/(5.*pow(H4.x,2.5)),2.));float sharp=exp(-pow(dl/(1.3*H4.x),2.));
  vec2 dg=vec2(cos(ga),sin(ga));float st=exp(-pow((dot(q,dg)-14.5)/(1.5*H4.x*H4.x),2.))*lens*smoothstep(9.,14.,r);
  col+=(vec3(1.,.84,.58)*band*1.6*gold+vec3(1.,.97,.9)*sharp*1.8*gold+vec3(.7,.74,.8)*band*.9*hz+vec3(.9,.93,1.)*sharp*.6*hz+vec3(.78,.84,.92)*st*.3*(.4+.6*H4.y)+vec3(1.,.95,.85)*step(.93,h21(floor(q*1.4)+id))*(.6+.4*sin(tm*12.+q.x))*band*(gold+hz)*1.3*H4.y)*k;}
 else if(abs(act-59.)<.5){
  /* surge: the coils charge one after another, then arcs jump between neighbouring coils, then an afterglow */
  float tb=.25*H4.x;float t2=at-tb;float ord=mod((kk-7.)*sd+20.,10.);
  if(t2<0.){float u=at/tb;float lit=smoothstep(ord/10.,ord/10.+.06,u);float fl=.7+.3*sin(at*83.+kk*2.3)*sin(at*41.+kk);a+=imE(.3+.12*u)*cb*lit*(.55+.5*u)*fl*St;}
  else{float dk=exp(-t2/.07)*1.7+exp(-pow((t2-.1)/.03,2.))*.8;vec2 bo=vec2(0.);
   for(int j=0;j<5;j++){float a0=-PI+(float(j)*2.+.5+mod(id,2.))*cs;vec2 A=vec2(cos(a0),sin(a0))*30.,B=vec2(cos(a0+cs),sin(a0+cs))*30.;bo=max(bo,imBolt(q,A,B,id+float(j)*7.));}
   a+=(imE(.95)*bo.x*2.2+imE(.45)*bo.y*.9)*dk*St*(.25+.75*H4.y)+imE(.32)*cb*(exp(-t2/.25)*.4+dk*.25)*St+imE(.33)*hz*exp(-t2/.3)*.2*St;}}
 else if(abs(act-53.)<.5){
  /* unibeam: the lens flares, a horizontal streak is held inside the housing, and blue light falls on the copper */
  float env=smoothstep(0.,.05,at)*exp(-max(at-.3,0.)/.22)*St;float cb2=1.+1.8*exp(-pow((at-.17)/.08,2.));
  float fl=exp(-pow((r-18.)/2.4,2.))*lens*1.1+exp(-pow((r-20.3)/.7,2.))*.9;
  float sx=abs(q.x);float sL=20.+16.*min(H4.y,1.);float strk=exp(-pow(q.y/1.,2.))*(1.-smoothstep(sL-3.,sL,sx))*smoothstep(11.,17.,sx)*(.4+.6*H4.y);float halo=exp(-pow(q.y/3.2,2.))*(1.-smoothstep(sL-6.,sL,sx))*smoothstep(10.,18.,sx);
  a+=(imE(.5)*fl*cb2+imE(.78)*strk*1.8*cb2+imE(.45)*halo*.45+imE(.36)*cb*.16*H4.x*(.7+.3*cb2))*env;}
 else if(abs(act-60.)<.5&&f.vent>0.){
  /* vents: the housing opens as louvres, with blue glow and heat shimmer between them */
  float o=f.vent;float n=16.+8.*floor(H4.x-2.5);float u=fract((ang+PI)/TAU*n);float hw=.5-.36*o;float x=(u-.5)/hw;float slat=1.-smoothstep(.9,1.05,abs(x));
  float tl=exp(-pow((abs(x)-.92)/.12,2.))*step(0.,x*sd);vec3 sc=imGun(.3)*(1.+1.4*clamp(x*sd,0.,1.))+vec3(.5,.52,.56)*tl*.35*o1.w;
  float hb=smoothstep(33.6,34.2,r)*(1.-smoothstep(36.,36.5,r));col=mix(col,mix(imGun(.15),sc,slat),hb*smoothstep(0.,.15,o));
  float sh=1.+.35*H4.y*sin(r*2.3-tm*7.+ang*5.);a+=imE(.3+.08*H4.y)*(1.-slat)*hb*o*1.7*(.8+.6*H4.y)*sh*St+imE(.55)*tl*hb*o*.6*St+imE(.32)*cb*o*.25*St+vec3(1.,.42,.12)*f.heat*cb*.3;}
 /* keep the play icon readable: soft-limit what is added over the lens centre */
 float lc=1.-smoothstep(13.,18.,r);float ll=dot(a,vec3(.2126,.7152,.0722));a*=mix(1.,.08/(.08+ll),lc);
 return a;}
void imDisc(vec2 q,float id,float hov,IMF f,vec4 E,vec4 G4,vec4 H4,float surge,float chase,float outM,float sweep,out vec3 col,out vec3 em,out float cov,out float inner){
 col=vec3(0.);em=vec3(0.);float r=length(q);float ang=atan(q.y,q.x);float bd=r-38.;cov=clamp(.5-bd,0.,1.);inner=-bd;if(bd>1.)return;
 float out_=o3.x*(.22+.78*o5.z)*outM*(1.+.3*hov)+surge*.7;float hum=.92+.08*sin(tm*3.93);out_*=hum;vec2 nr=q/max(r,1.);float I=f.I*.3;
 float sg=TAU/8.;float k=floor((ang+PI)/sg);float ac=-PI+(k+.5)*sg;vec2 bi=vec2(cos(ac),sin(ac));float sh=hov*.6;
 if(f.asmT>=0.){float un=fract(k/8.+(E.z>0.?0.:.5));float tl=.12+un*.5*H4.x*.2/H4.y;sh+=(1.-clamp((f.asmT-tl+.18)/.18,0.,1.))*2.;}
 vec2 qs=q-bi*sh;float rs=length(qs);
 if(rs>33.4&&r>26.6){
  float ed=min(abs(qs.x*sin(ac-sg*.5)-qs.y*cos(ac-sg*.5)),abs(qs.x*sin(ac+sg*.5)-qs.y*cos(ac+sg*.5)));
  if(rs>36.6&&rs<38.){float tb=clamp((rs-36.6)/1.4,0.,1.);vec3 N=normalize(vec3(nr*(.2+tb*tb*1.2),1.));col=imGold(N,ang*38.,rs,f.gb*.5)*1.15;col=mix(col,vec3(.62,.6,.56)*(.6+.5*clamp(-N.y,0.,1.)),imWear(q*1.2+id,tb)*.8);col*=1.-.4*smoothstep(36.9,36.6,rs);col*=1.+.25*hov;}
  else if(rs<=36.6){float t=clamp((rs-35.)/1.6,-1.,1.);vec3 N=normalize(vec3(nr*t*.8,1.));float mach=.86+.1*sin(rs*9.)+.06*n2(vec2(ang*60.,rs));
   col=vec3(.2,.21,.23)*mach*(.45+.7*clamp(dot(N,normalize(IML))*.85+.15,0.,1.))+vec3(.6)*pow(max(-N.y,0.),3.)*.25*o1.w;
   vec2 fq=qs-bi*35.;float fr=length(fq);float m=1.-smoothstep(.8,1.15,fr);col=mix(col,col*.35,(1.-smoothstep(1.1,1.5,fr))*(1.-m));col=mix(col,vec3(.46,.47,.5)*(.7-.35*fq.y),m);
   col*=1.+.15*hov;col=mix(col,vec3(.05)+texture2D(filmB,clamp((q*.5+vec2(0.,-8.))/res+vec2(.5),0.,1.)).rgb*.3+vec3(1.)*pow(max(0.,sin(q.y*.4+q.x*.1-tm*3.)),16.)*.4,f.liq*.8);imVentR(q,r,ang,33.8,36.3,f,H4,G4,col,em);}
  else col=imGun(.4);
  if(ed<.34){col=imGun(.3);em+=imGap(.04+I*.12);}
  if(sh>.05&&rs<=33.4){col=imGun(.3);em+=imGap(.08+I*.2)*.8;}
 }else if(r>33.4||(rs<=33.4&&r>32.8)){col=imGun(.3);em+=imGap(I+out_*.12);}
 else if(r>26.6){
  /* ten coils: wound copper blocks, light leaking between them; a surge runs round them */
  float cs=TAU/10.;float kk=floor((ang+PI)/cs);float am=ang+PI-(kk+.5)*cs;float gw=abs(am)*r;float half_=cs*.5*r;
  float blk=1.-smoothstep(half_-1.,half_-.45,gw);float t=clamp((r-29.7)/3.1,-1.,1.);vec3 N=normalize(vec3(nr*t*.7,1.));
  vec3 cu=mix(o2.rgb,vec3(.7,.36,.17),.55);float wind=.72+.28*smoothstep(-.4,.7,sin(am*r*7.5));
  vec3 cc=cu*(.18+.55*clamp(dot(N,normalize(IML))*.85+.15,0.,1.))*wind+vec3(.9,.7,.5)*pow(max(-N.y,0.),3.)*.3*o1.w;
  float chd=mod(kk*cs-chase+PI*3.,TAU)-PI;float ch=exp(-chd*chd/(.15+.7*imSpin))*(1.+2.2*imSpin);float lv=out_*(.55+.45*imBr(kk*.7))+ch*(.35+surge)*(.4+.6*o5.z)+I*.5+.3*imSpin;
  /* press surge: a bright head runs round the coils (sweep: angle travelled, <0 off) */
  if(sweep>0.){float da=mod(ang+PI*.5+TAU*2.,TAU);float hd=sweep-da;float tail=hd>0.?exp(-hd/1.4):0.;float head=exp(-hd*hd/.05);lv+=(tail*.9+head*2.2)*min(G4.x,1.6)*step(0.,sweep-da+.3);}
  if(sweep<-.001){float da=mod(-(ang+PI*.5)+TAU*2.,TAU);lv*=mix(1.,.2,smoothstep(-.3,.3,-sweep-da));}
  col=mix(imGun(.25),cc,blk);em+=imE(.27+.12*min(lv,1.5))*(1.-blk)*lv*.6+imE(.32)*lv*exp(-(half_-gw)/.8)*blk*.35+imE(.4)*ch*blk*.18*o5.z;
 }else if(r>25.8){col=imGun(.35)*(1.+.5*clamp(-q.y/r,0.,1.));em+=imE(.35)*out_*.08;}
 else if(r>21.6){
  float b=1.-pow(abs(r-23.7)/2.1,2.);float lv=out_*(.85+.15*n2(vec2(ang*3.+tm*.3,1.)));col=vec3(.05,.06,.075);
  em+=imE(.34+.3*min(lv,1.3)*b*b)*b*lv*1.05+imE(.3)*lv*.2;
 }else if(r>20.8){col=imGun(.3);em+=imE(.35)*out_*.15;}
 else{
  vec3 N=normalize(vec3(q/20.8*.55,1.));col=vec3(.01,.016,.026)*(1.+.4*clamp(N.y,0.,1.));
  float ring=exp(-(20.8-r)/3.2);float core=exp(-r/6.5);float st=1.-smoothstep(.2,.5,abs(r-12.5));
  col+=vec3(.06,.07,.08)*st*(.6+.4*clamp(-q.y/12.,-1.,1.));
  em+=imE(.38+.2*out_)*ring*out_*.6+imE(.33+.25*min(out_,1.3))*core*out_*.55+imE(.35)*st*out_*.12;
  col+=vec3(.75,.8,.85)*pow(max(0.,1.-length((q-vec2(-6.5,-9.))*vec2(1.,1.6))/7.),2.)*.16*o1.w;}
}

void imMain(vec2 px){
 imSK=o3.y<1.?o3.y:1.+(o3.y-1.)*3.;
 vec2 uv0=px/res;
 float scr=smoothstep(res.y-360.,res.y-20.,px.y);scr=scr*scr*(3.-2.*scr);float shade=1.-.84*scr;
 float sy=sk.y,x0=sk.x,x1=sk.x+sk.z,pX=sk.w;
 float light=0.,haze=0.,shadow=0.;vec2 dspF=vec2(0.);vec3 mCol=vec3(0.),mEm=vec3(0.),addE=vec3(0.);float mCov=0.,mIn=0.;float vapA=0.;
 vec2 PX=px;
 /* containers: one machined gunmetal shell with a gold lip and a few seams */
 for(int j=0;j<4;j++){vec4 Q=cR[j];if(Q.z<=0.)continue;vec2 hs=Q.zw*.5,c=Q.xy+hs;vec2 ad=abs(px-c)-hs;if(ad.x>30.||ad.y>30.)continue;float d=sdRR(px,c,hs,cP[j].x);
  shadow=max(shadow,exp(-max(d,0.)/5.)*.4*step(0.,d));
  if(d<1.){IMF f=imNone();f.I=(.05+.07*imBr(float(j)))*imSK*cP[j].w+cP[j].z*.35;
   if(rm<.5){float gp=fract(tm/9.+float(j)*.37);float gx=(px.x-c.x)/(hs.x+30.)+(px.y-c.y)/(hs.x+30.)*3.;f.gb=exp(-pow((gx+1.3-2.6*smoothstep(0.,.14,gp))/.08,2.))*step(gp,.15)*.35*o4.w*cP[j].w;}
   vec3 col,em;float cov,inn;imPlate(px,c,hs,cP[j].x,1.6,0.,0.,min(floor(hs.x*2./190.*(.4+1.2*o4.x)),5.),float(j)*13.+5.,0.,f,vec4(-1.,-1.,1.,0.),vec4(1.),vec4(1.),c,false,true,col,em,cov,inn);
   mCol=col;mEm=em;mCov=cov;mIn=inn;}}
 /* controls */
 for(int i=0;i<16;i++){vec4 R=bR[i];if(R.z<=0.)continue;vec2 hs=R.zw*.5,c=R.xy+hs;vec2 ad=abs(PX-c)-hs;if(ad.x>40.||ad.y>40.)continue;
  vec4 A=bA[i],B=bB[i],C=bC[i],D=bD[i],E=bE[i];float kind=B.w;if(kind>3.5&&kind<4.5)continue;
  vec4 G4=bG[i],H4=bH[i],I4=bI[i];float St=min(G4.x,1.6),Rc=G4.y,Gl=G4.z;float hf=A.y,lev=A.w;float act=E.x,at=E.y;bool on=at>=0.;float sd=E.z>=0.?1.:-1.;
  bool isI=kind>.5&&kind<1.5;bool isD=kind>1.5&&kind<2.5;bool circ=isI||isD;float rad=isI?hs.x-3.5:hs.x;
  float ds=circ?length(PX-c)-rad:sdRR(PX,c,hs,A.x);vec2 ip=circ?c:R.xy+B.xy;if(!circ&&B.y<=0.)ip.y=c.y;
  float mg=kind<.5?11.:kind>2.5?4.5:7.;float cm=(1.-smoothstep(mg*.4,mg,ds))*smoothstep(sy+5.,sy+11.,PX.y);
  float inF=1.-smoothstep(-1.,.5,ds);imLb=imLab(PX,bF[i]);imLbR=bF[i].z>bF[i].x+1.?imLab(vec2(clamp(PX.x,bF[i].x,bF[i].z),PX.y),bF[i]):0.;
  float gsc=kind<.5?1.:kind>2.5?(R.w>50.?.8:.62):.62;
  imCi=circ?1.:0.;IMF f=imFx(PX,c,circ?vec2(rad):hs,ip,E,G4,H4,hf,lev,float(i)*1.7+1.,gsc);f.I+=C.w*.25*imSK;
  if(!circ&&kind<.5)shadow=max(shadow,exp(-max(ds-1.-hf*1.5,0.)/(3.5+3.*hf))*(.32+.25*hf)*step(0.,ds));
  vec3 col=vec3(0.),em=vec3(0.);float cov=0.,inner=0.;imFE=vec3(0.);
  if(on&&(abs(act-56.)<.5||abs(act-55.)<.5||abs(act-57.)<.5))imLC=max(imLC,smoothstep(0.,.35,imLb)*inF);
  if(on&&(abs(act-53.)<.5||abs(act-54.)<.5||abs(act-59.)<.5||abs(act-60.)<.5||abs(act-62.)<.5)){float w=imLabW(PX,bF[i])*(1.-smoothstep(-3.,1.,ds));if(abs(act-54.)<.5&&kind>2.5&&R.w>50.)w*=1.-smoothstep(c.y+hs.y-10.,c.y+hs.y-8.,PX.y);if(w>imLS){imLS=w;imLH=abs(act-62.)<.5?vec3(1.,.62,.58):fxCol(imE(.5),I4);}}
  /* band height and cut count: tall enough to clear the label */
  float bH=kind<.5?max(5.,hs.y-2.2-11.):max(3.6,min(6.,hs.y-1.2-(R.w>50.?15.5:10.)));
  if(kind<.5){imPlate(PX,c,hs,A.x,2.2,bH,clamp(floor(hs.x*2./40.*(.45+1.1*o4.x)),1.,5.),0.,float(i)*7.3,hf,f,E,G4,H4,ip,true,false,col,em,cov,inner);
   if(cov>0.){mCol=col;mEm=fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4);mCov=cov;mIn=inner;}}
  else if(kind<1.5){float scl=19.5/max(hs.x-3.5,4.);vec2 q=(PX-c)*scl;IMF f2=f;if(f2.jet>0.)f2.gB=min(f2.gB,.6);f2.g*=scl;f2.cd*=scl;imRing(q,PX,float(i)*3.1,hf,f2,E,G4,H4,col,em,cov,inner);inner/=scl;
   if(cov>0.){mCol=col;mEm=fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4);mCov=cov;mIn=inner;}}
  else if(kind<2.5){float scl=38./hs.x;vec2 q=(PX-c)*scl;IMF f2=f;f2.g*=scl;
   float pl=o5.w;float sw=on?at*TAU*1.6*(pl>.5?1.:-1.):-1.;float surge=o6.x*min(St,1.6)*pl+(on?smoothstep(0.,.08,at)*exp(-at/.4)*.35*min(St,1.6)*pl:0.);
   bool dfx=on&&(abs(act-53.)<.5||abs(act-54.)<.5||abs(act-59.)<.5||abs(act-60.)<.5||abs(act-62.)<.5);if(dfx)f2.vent=0.;
   imSpin=A.z;imDisc(q,float(i),hf,f2,E,G4,H4,surge,C.y,C.z,on?(pl>.5?min(sw,TAU*1.3):-min(at*TAU*2.4,TAU*1.1)-.01):-1.,col,em,cov,inner);inner/=scl;
   if(dfx&&cov>0.){float dr=length(q);em+=imDiscFx(q,dr,atan(q.y,q.x),act,at,sd,St,H4,f,float(i),col);}
   light+=o3.x*(.22+.78*o5.z)*C.z*.2*exp(-max(ds,0.)/24.)+surge*.25*exp(-max(ds,0.)/26.);
   if(cov>0.){mCol=col;mEm=fxCol(em,I4);mCov=cov;mIn=inner;}}
  else if(kind<3.5){/* flush cell cut into the container */
   float d=sdRR(PX,c,hs,A.x);if(d<1.&&mCov>.01){imPlate(PX,c,hs-vec2(.5),max(A.x-.5,1.),.9,bH,R.z>110.?2.:R.z>60.?1.:1.,0.,float(i)*7.3,hf,f,E,G4,H4,ip,false,false,col,em,cov,inner);
    mCol=mix(mCol,col,cov);mEm=mix(mEm,fxCol(em,I4)*(1.-.8*imLb)+fxCol(imFE,I4),cov);}}
  else{
   /* volume: an armoured rail with a conduit, and a small emitter knob */
   float L0=R.x+6.,L1=R.x+R.z-6.;float kx=mix(L0,L1,clamp(D.x,0.,1.));float dy=PX.y-c.y;float env=smoothstep(0.,.05,at)*exp(-at/.9)*1.5*min(1.,St*1.25)*step(0.,at);float dr=D.z;
   float d=sdRR(PX,vec2((L0+L1)*.5,c.y),vec2((L1-L0)*.5+1.,4.2),3.);float fillM=smoothstep(kx+1.,kx-1.,PX.x);float vv=clamp(dy/4.2,-1.,1.);
   vec3 Nv=normalize(vec3(0.,vv*.9,1.));vec3 vc=imMetal(Nv,0.)*1.3;vc=mix(vc,o2.rgb*o2.rgb*.6+vec3(.3)*pow(max(-vv,0.),4.)*o1.w,smoothstep(3.4,4.,abs(dy)));
   float inC=1.-smoothstep(1.2,1.7,abs(dy));vc=mix(vc,vec3(.008,.011,.016),inC);
   float Ev=fillM*(.28+.25*D.x+.2*hf+.35*dr)*(.85+.15*sin((PX.x-tm*30.*o3.z)/7.))*(lev>0.?1.:.4);vec3 ve=vec3(0.);
   if(abs(act-80.)<.5){float fr=mix(L0,kx,clamp(at/.3,0.,1.));Ev+=(fillM*env*St*.6+env*St*exp(-pow((PX.x-fr)/5.,2.))*fillM*2.2)*Gl*Gl;
    float pw=fract((PX.x-L0)/9.-tm*1.6*o3.z);Ev*=1.+.5*pow(pw,6.)*fillM;}
   ve=(imE(.38+.4*min(Ev,1.4))*exp(-dy*dy/.7)*1.2+imE(.34)*inC*.4)*Ev;
   if(abs(act-81.)<.5){/* power cells: eight sealed cells with gold contacts, lit one by one up to the level */
    float nc=8.;float cw=(L1-L0)/nc;float ci=floor((PX.x-L0)/cw);float cx2=L0+(ci+.5)*cw;float qx=PX.x-cx2;float cdd=sdRR(vec2(qx,dy),vec2(0.),vec2(cw*.5-1.2,3.),1.2);
    float cm2=clamp(.5-cdd,0.,1.)*step(0.,ci)*step(ci,nc-1.);float lit=step(cx2,kx+.5)*(.45+(on?St*.8*Gl*Gl*exp(-max(at-ci*.04,0.)/.45)*step(ci*.04,at):0.));
    float cap=smoothstep(cw*.5-2.6,cw*.5-1.9,abs(qx));vec3 cellC=mix(vec3(.02,.025,.032),o2.rgb*o2.rgb*.8*(.6+.5*(-dy/3.)),cap);
    float gl2=exp(-pow(dy/2.,2.))*(1.-cap)*(1.-smoothstep(cw*.5-3.,cw*.5-1.6,abs(qx)));
    vc=mix(vc,cellC,cm2);ve=mix(ve,imE(.36+.35*lit)*lit*gl2*1.5+imE(.3)*.03,cm2);}
   if(abs(act-82.)<.5&&rm<.5){/* thruster: the knob is a nozzle; a jet with shock diamonds trails back along the rail and heats it */
    float thr=H4.x;float mv=max(dr,env*.9);float al=kx-PX.x-4.5;float L=(30.+40.*thr)*min(mv*1.3,1.);float u=clamp(al/max(L,1.),0.,1.);float msk=smoothstep(-1.,1.,al)*(1.-smoothstep(L*.65,L,al))*smoothstep(L0-1.,L0+6.,PX.x);
    float w=1.3+4.*sqrt(u)*(1.-.35*smoothstep(.7,1.,u));float body=exp(-pow(dy/w,2.))*msk;float core=exp(-pow(dy/(.6+.7*u),2.))*msk*pow(1.-u,1.1);
    float sp=7.+3.*u;float dph=fract(al/sp+.5)-.5;float dia=exp(-pow(dph*sp/1.3,2.))*exp(-pow(dy/(w*.45),2.))*msk*(1.-.55*u)*step(4.,al);
    addE+=(imE(.3+.1*(1.-u))*body*1.6*(1.-u*.6)+imE(.8+.15*(1.-u))*core*2.+imE(.92)*dia*2.4)*mv*St*max(Gl*Gl,.5);haze=max(haze,body*mv*.9);
    addE+=imE(.88)*exp(-length(vec2(PX.x-kx+4.5,dy*.8))/2.4)*mv*2.*St;
    ve+=vec3(1.,.42,.12)*exp(-max(al,0.)/(12.+20.*thr))*step(0.,al)*mv*.35*smoothstep(1.,3.,abs(dy));}
   float kr=5.;float kd=length(PX-vec2(kx,c.y));float kc=clamp(kr+.5-kd,0.,1.);float ny=(PX.y-c.y)/kr;
   vec3 kcol=mix(vec3(.2,.21,.23)*(.5+.6*(-ny)),o2.rgb*(.5+.6*(-ny)),smoothstep(3.6,4.4,kd));float core=1.-smoothstep(1.6,2.4,kd);float rg=1.-smoothstep(.25,.6,abs(kd-3.1));
   vec3 kem=imE(.5+.15*hf+.2*dr+.3*env)*core*1.3+imE(.4)*rg*(.3+.5*dr+.5*env);vc=mix(vc,kcol*(1.-core)+vec3(.02)*core,kc);ve=mix(ve,kem,kc);
   addE+=imE(.45)*exp(-max(kd-kr,0.)/3.)*(1.-kc)*(.05+.25*dr+.35*env)*Gl;
   float cv=max(clamp(.5-d,0.,1.),kc);ve=fxCol(ve,I4);if(mCov<.01){mCol=vc;mEm=ve;mCov=cv;mIn=-min(d,kd-kr);}else{mCol=mix(mCol,vc,cv);mEm=mix(mEm,ve,cv);mCov=max(mCov,cv);}
  }
  /* light that leaves the face: from the seams and rim only, small, and kept inside the containment margin */
  if(kind<3.5&&!isD)light+=f.I*.03*exp(-max(ds,0.)/10.)*Gl*cm;
  if(on&&kind<3.5){
   vec3 eA=vec3(0.);
   if(abs(act-52.)<.5){float tc=.28*H4.x;float t2=at-tc;if(t2>0.){float Rr=t2*240.*(.4+.6*Rc);float dI=circ?length(PX-c):max(ds,0.)+min(hs.x,hs.y);float ra=1.6*St*exp(-t2/.35)*H4.y;
     float bp=(dI-Rr*(circ?.55*rad/19.5:1.))/4.;float crest=exp(-bp*bp);vec2 nd=normalize(PX-c+.001);dspF+=nd*(-2.*bp*crest)*ra*.8*cm*step(0.,ds);}}
   else if(abs(act-53.)<.5){
    /* unibeam: a white source on the top seam and a long anamorphic streak along it, with a cold reflection in the lacquer */
    float env=smoothstep(0.,.05,at)*exp(-max(at-.3,0.)/.22);float hy=circ?c.y-rad*.86:c.y-hs.y+(kind<.5?2.2:.9)+bH;vec2 ec=vec2(c.x,hy);float dI=length((PX-ec)*vec2(1.,1.4));
    float Lh=(circ?rad:hs.x)*1.2*(.6+.4*H4.y);float big=clamp((circ?rad:hs.y)/20.,.55,1.2);float hw=circ?rad:hs.x;float ctn=(1.-smoothstep(-1.,3.,ds))*(1.-smoothstep(hw*.75,hw+3.,abs(PX.x-ec.x)));
    float cb=1.+1.8*exp(-pow((at-.17)/.08,2.));eA+=(imE(.97)*exp(-dI/(1.6*H4.y*big))*2.4*cb*env*St+imE(.7)*exp(-dI/(4.5*H4.y*big))*.6*env*St)*(1.-smoothstep(-1.,3.,ds));
    eA+=(imE(.88)*exp(-pow((PX.y-hy)/(.45+.25*big),2.))*exp(-abs(PX.x-ec.x)/Lh)*1.9*env*St+imE(.5)*exp(-pow((PX.y-hy)/(1.8*big),2.))*exp(-abs(PX.x-ec.x)/(Lh*.7))*.45*env*St)*ctn;
    light+=env*.12*Gl*exp(-max(ds,0.)/6.)*cm;}
   else if(abs(act-54.)<.5){
    /* thruster: a tight jet with shock diamonds runs along the opened bottom channel and leaves the far end */
    if(!circ){float env=f.jet;float gBc=min(f.gB,bH*.75);float hy=c.y+hs.y-(kind<.5?2.2:.9)-bH+gBc*.5-.32-bH*.22;float xs=sd>0.?R.x+(kind<.5?5.:3.):R.x+R.z-(kind<.5?5.:3.);float al=(PX.x-xs)*sd;float pp=PX.y-hy;
     float L=(R.z-(kind<.5?14.:9.))*min(.1+.75*H4.y,1.)*(1.-exp(-at/.08));float u=clamp(al/max(L,1.),0.,1.);float nd=floor(H4.x+.5)+1.;
     /* tapered: narrow at the nozzle throat, swelling, then thinning at the tail */
     float w=max(gBc*.5,.5)*(.45+.75*sqrt(u))*(1.-.55*smoothstep(.65,1.,u))*(.85+.3*H4.y)*2.3;
     /* panel cell: a full jet in the bottom band under the label */
     bool pc=kind>2.5&&R.w>50.;if(pc){hy=c.y+hs.y-5.6;pp=PX.y-hy;L=(R.z-8.)*min(.3+.65*H4.y,1.)*(1.-exp(-at/.08));u=clamp(al/max(L,1.),0.,1.);w=1.9*(.4+.8*sqrt(u))*(1.-.55*smoothstep(.65,1.,u))*(.85+.3*H4.y);}
     float mask=smoothstep(-.5,1.5,al)*(1.-smoothstep(L*.8,L,al));float body=exp(-pow(pp/w,2.))*mask;float core=exp(-pow(pp/(w*.32),2.))*mask*pow(1.-u,1.6);
     float dia=pow(abs(cos(u*PI*nd+.4)),14.)*exp(-pow(pp/(w*.55),2.))*mask*(1.-.6*u)*step(.06,u);
     eA+=(imE(.3+.08*(1.-u))*body*1.5*(1.-.5*u)+imE(.72+.25*(1.-u))*core*1.7+imE(.85)*dia*2.6)*env*St*(.5+.5*H4.y)*(pc?1.6:1.);haze=max(haze,body*env*.5);
     if(pc)eA+=imE(.9)*exp(-dot(vec2(al-1.,pp),vec2(al-1.,pp))/2.2)*env*St*1.8+imE(.4)*exp(-abs(pp)/2.5)*mask*(1.-u)*env*St*.25;
     /* the nozzle: a short machined bell in the channel mouth */
     vec2 nq=vec2(al-1.2,pp);float nb=sdRR(nq,vec2(0.),vec2(1.8,max(gBc*.5,.6)+.5-nq.x*.12),.6);float ncov=clamp(.5-nb,0.,1.)*step(.3,env)*smoothstep(.3,.6,env);
     float rim=exp(-abs(nb)/.35);mCol=mix(mCol,imMetal(normalize(vec3(0.,-nq.y*.5,1.)),0.)*1.4+vec3(.25)*rim*o1.w,ncov);mEm=mix(mEm,imE(.62)*exp(-pow(pp/(max(gBc*.5,.6)*.6),2.))*smoothstep(1.,3.,al)*env*1.1,ncov);}}
   else if(abs(act-55.)<.5){
    /* target lock: four brushed-gold clamps that follow the corner radius just inside the bezel; they slide in, bite and flash once */
    float fly=clamp(at/.32,0.,1.);float e2=1.-pow(1.-fly,3.);float lk=at-.32;float bite=lk>0.?-.7*exp(-lk/.05)*sin(min(lk/.05,3.14)):0.;
    float np=floor(H4.y+.5);float vis=smoothstep(0.,.06,at)*(1.-smoothstep(1.05+.2*np,1.35+.2*np,at));
    float flash=0.;for(int j=0;j<3;j++){if(float(j)>=np)break;float lj=lk-float(j)*.22;if(lj>0.)flash+=exp(-lj/.09);}float wh=lk>0.?exp(-lk/.035)+exp(-max(lk-.1,0.)/.035)*step(.1,lk):0.;
    float th=(kind<.5?2.6:1.9)*(.55+.45*H4.x);float off=(1.-e2)*(kind<.5?7.:4.)+bite;float d;vec2 gn;float al;
    if(!circ){vec2 q=PX-c;float bzw=kind<.5?2.2:.9;float ins=bzw+.5;vec2 hi=hs-vec2(ins);float ri=max(A.x-ins,1.);
     /* slide: the clamp travels diagonally out of its corner while arriving */
     vec2 sq2=sign(q);vec2 qq=q-sq2*off*.7;float dO=sdRR(qq,vec2(0.),hi,ri);float band=abs(dO+th*.5)-th*.5;
     float La=min(min(hs.x,hs.y)*.6,ri+5.)*(.35+.65*H4.x);vec2 aq=abs(qq);float corner=max(hi.x-La-aq.x,hi.y-La-aq.y);
     d=max(band,corner);gn=-imGr(qq,vec2(0.),hi,ri);al=aq.x+aq.y;
     float ed=-(dO+th);/* distance to the inner edge */ d-=.0;
     float ccv=clamp(.5-d,0.,1.)*vis;float inner=exp(-max(-(dO+th),0.)/.45)*step(-(dO+th),1.5);
     vec3 Nc=normalize(vec3(-gn*clamp((dO+th*.5)/(th*.5),-1.,1.)*.9,1.));vec3 ccol=imGold(Nc,al*3.,dO*2.,0.)*2.1+imE(.5)*.06;
     mCol=mix(mCol,ccol,ccv);mEm=mix(mEm,fxCol(imE(.38+.4*min(flash,1.))*(exp(-max(-(dO+th),0.)/.5)*(.35+2.2*flash))*St,I4)+imE(.97)*wh*1.6*St,ccv*smoothstep(-.4,.3,-(dO+th*.5)));mCov=max(mCov,ccv);
     {vec2 tp=hi-vec2(ri*.3+3.);float tk=exp(-length(abs(q)-tp)/.7)*step(0.,lk)*smoothstep(0.,.04,lk)*vis;mEm+=fxCol(imE(.6)*tk*2.2*St,I4)*(1.-ccv);}
     /* the bite: a shadow under each clamp on the lacquer, and a short flash of light along the inner edge on the plate */
     mCol*=1.-.45*exp(-max(d,0.)/1.)*vis*(1.-ccv)*step(dO,0.);
     mEm+=fxCol(imE(.4)*exp(-max(-(dO+th),0.)/2.2)*step(dO+th,0.)*step(corner,2.)*flash*.9*St,I4)*(1.-.85*imLb)*(1.-ccv);}
    else{vec2 q=PX-c;float r=length(q);float an=atan(q.y,q.x)+(1.-e2)*.7;float ak=mod(an+PI*.25,PI*.5)-PI*.25;float La=min(rad*.6,10.)*(.35+.65*H4.x);
     float rr=mix(rad+2.+th*.5+(1.-e2)*5.,rad*.94-th*.5,lk>0.?smoothstep(0.,.05,lk):0.)+bite*.5;float band=abs(r-rr)-th*.5;d=max(band,abs(ak)*r-La*.5);
     float ccv=clamp(.5-d,0.,1.)*vis;vec3 Nc=normalize(vec3(q/max(r,1.)*clamp((r-rr)/(th*.5),-1.,1.)*.9,1.));vec3 ccol=imGold(Nc,an*20.,r,0.)*2.1+imE(.5)*.06;
     float ie=exp(-max(r-(rr-th*.5),0.)/.5);
     mCol=mix(mCol,ccol,ccv);mEm=mix(mEm,fxCol(imE(.38+.4*min(flash,1.))*ie*(.35+2.2*flash)*St,I4)+imE(.97)*wh*1.6*St,ccv);mCov=max(mCov,ccv);
     mCol*=1.-.45*exp(-max(d,0.)/1.)*vis*(1.-ccv)*step(r,rad);
     mEm+=fxCol(imE(.4)*exp(-max(rr-th*.5-r,0.)/2.)*step(r,rr)*step(abs(ak)*r,La*.6)*flash*.9*St,I4)*(1.-.85*imLb)*(1.-ccv);}}
   else if(abs(act-60.)<.5&&!circ){
    float v=smoothstep(0.,.25,at)*(1.-smoothstep(1.,1.5,at));float above=c.y+hs.y*.3-PX.y;float wv=exp(-max(ds,0.)/5.)*step(-hs.y*.6,above)*(1.-smoothstep(0.,mg,ds));
    haze=max(haze,v*wv*.8*H4.y*(.3+.7*min(G4.w,2.))*(1.-imLb));}
   if(abs(act-54.)<.5){float jl=dot(eA,vec3(.2126,.7152,.0722));eA*=1./(1.+jl*.35);}
   addE+=fxCol(eA*cm*(.25+.75*Gl)*(1.-(abs(act-54.)<.5?.3:.9)*imLb),I4);
  }
 }
 /* the timeline: an armoured rail. Lacquer plates above and below a glass conduit; the played part is charged and carries slow pulses */
 vec3 sCol=vec3(0.),sEm=vec3(0.);float sCov=0.;
 float dI=abs(ptr.z),dDir=ptr.z>=0.?1.:-1.;
 if(abs(px.y-sy)<40.&&px.x>x0-30.&&px.x<x1+30.){
  float dy=px.y-sy;float hx=tr.x+(tr.y-tr.x)*(1.-pow(1.-clamp(tr.z/.5,0.,1.),3.));float act=tr.w*(1.-smoothstep(.35,.75,tr.z));float fx=o6.w;float spd=clamp(abs(kn.y)/220.,0.,1.);float drg=max(dI,spd*.8);
  float inside=step(x0-2.,px.x)*step(px.x,x1+2.);float RH=8.4;float railD=sdRR(px,vec2((x0+x1)*.5,sy),vec2(sk.z*.5+2.,RH),3.5);sCov=clamp(.5-railD,0.,1.);
  float pl=smoothstep(pX+1.5,pX-1.5,px.x);float chg=o5.y<.5?pl:pl*exp(-max(pX-px.x,0.)/140.);
  float pulse=pow(.5+.5*sin((px.x-tm*36.*o3.z)/11.),8.);
  /* plates: 22 px, offset like brickwork, a bevel on every edge */
  float top=step(dy,0.);float P=22.;float off=top>.5?0.:P*.5;float pi=floor((px.x-x0+off)/P);float pxl=mod(px.x-x0+off,P);float pc=x0-off+(pi+.5)*P;
  float lift=0.,part=0.;
  if(abs(fx-73.)<.5){float wv=dI*exp(-pow((pc-pX)/(20.+14.*sq.w*2.),2.));float lw=sq.y>=0.?exp(-pow((pc-pX-(sq.y*160.)*sign(pc-pX))/18.,2.))*smoothstep(0.,.05,sq.y)*(1.-smoothstep(.3,.55,sq.y)):0.;float wt=dI*step(pc,pX)*exp(-(pX-pc)/220.)*pow(.5+.5*sin((pc-pX)*.09+tm*9.),3.)*.7;lift=max(max(wv,lw),wt)*(.6+.4*sq.w*2.)*min(sq.z,1.5);}
  if(abs(fx-71.)<.5){float al=(pX-pc)*dDir;part=dI*smoothstep(-6.,6.,al)*exp(-max(al,0.)/(60.+120.*spd))*min(sq.z,1.5);
   if(sq.y>=0.)part=max(part,exp(-pow((abs(pc-pX)-sq.y*170.)/16.,2.))*(1.-smoothstep(.15,.5,sq.y))*smoothstep(0.,.04,sq.y)*min(sq.z,1.5));}
  float ady=abs(dy)-part*1.3;float ex=min(pxl,P-pxl)-.45-part*.8;float th73=min(lift,1.3);float ey=lift>0.?(RH-3.)*.5*cos(th73)-abs(ady-(2.2+RH)*.5)-.15:min(ady-2.6,RH-.4-ady);float e=min(ex,ey);
  float plt=step(0.,e);float cw=2.5;float inC=1.-smoothstep(cw-.3,cw+.3,abs(dy));
  float b=clamp(1.-e/1.1,0.,1.);b*=b;vec2 bn=ex<ey?vec2(pxl<P*.5?-1.:1.,0.):vec2(0.,(ady-2.6<RH-.4-ady)?-sign(dy):sign(dy));
  float vb=dy/RH;vec3 N=normalize(vec3(bn*b*1.6+vec2(0.,vb*.5),1.));
  vec3 lq=imLacq(vec2(px.x+pi*31.,px.y),px,N,pi+top*40.,0.,0.,0.);lq*=.35+.65*smoothstep(pX+6.,pX-40.,px.x);
  lq=mix(lq,vec3(.6,.58,.54)*(.6+.4*(dy<0.?1.:.3)),imWear(px*1.3+pi,b*.9)*.6);lq+=vec3(1.)*.13*exp(-e/.28)*max(dot(bn,normalize(IML.xy)),0.)*o1.w;
  float outer=smoothstep(RH-1.4,RH-.8,abs(dy));vec3 gd=imGold(normalize(vec3(0.,sign(dy)*.8,1.)),px.x,abs(dy),0.);
  if(lift>0.){float sn=sin(th73);lq*=1.+1.5*sn;lq+=vec3(1.,.6,.55)*pow(sn,3.)*.3*o1.w;}vec3 cav=imGun(.3)*(1.-.6*min(lift,1.));vec3 rc=mix(cav,lq,plt);rc=mix(rc,gd,outer);
  /* the conduit: dark glass, charged where played */
  float lip=(1.-smoothstep(0.,.5,abs(abs(dy)-cw-.2)))*(1.-inC);rc=mix(rc,vec3(.01,.014,.022),inC);rc+=vec3(.14,.15,.17)*lip*(dy<0.?1.:.4)*o1.w;
  float E=chg*(.45+.3*pulse+.2*exp(-(pX-px.x)/80.))*(o4.y>0.?1.:.6)*(.5+.5*o3.x);
  float sg=trHeat(px.x)*sq.z;float pk=exp(-pow((px.x-hx)/(14.+18.*sq.w*2.),2.))*act*sq.z*(abs(fx-70.)<.5?1.6:.7);
  E=max(E,max(sg*1.3,pk*2.4));E+=(1.-chg)*.035;
  /* charge run: a bright head runs ahead of the emitter while dragging */
  if(abs(fx-70.)<.5){float al=(px.x-pX)*dDir;E+=dI*(exp(-max(al,0.)/(10.+30.*spd))*step(-2.,al)*1.6+chg*(.5+.9*pow(.5+.5*sin((px.x*dDir-tm*260.)/10.),6.)))*min(sq.z,1.5)*(.6+.4*sq.w*2.);}
  float rowM=smoothstep(2.4,2.9,ady)*(1.-smoothstep((2.2+RH)*.5-.5,(2.2+RH)*.5,ady))*smoothstep(-.2,.3,ex);float seamI=(chg*(.22+.3*pulse)*imSK+(1.-chg)*.02)*(o4.y>0.?1.:.5)+lift*1.6*rowM+part*1.3;
  vec3 seamE=imE(.27+.04*min(seamI,2.))*(seamI/(1.+.35*seamI))*1.5*(1.-plt)*(1.-inC)*(1.-outer)+imE(.35+.2*seamI)*seamI*b*plt*.5;
  float core=exp(-dy*dy/.8);sEm=seamE+(imE(.38+.4*min(E,1.4))*core*1.3+imE(.34)*inC*.45)*E*inside;
  sCol=rc;
  float hr=abs(fx-70.)<.5?2.+5.*sq.w*2.:5.;addE+=imE(.5)*exp(-length(px-vec2(hx,sy))/hr)*act*.9*(abs(fx-70.)<.5?1.4:.5)*(.5+.5*sq2.x)+imE(.3)*exp(-length((px-vec2(hx,sy))*vec2(.5,1.))/(4.+9.*sq2.x))*(act+dI*.6)*.5*sq2.x*sq.z;
  light+=(sg*.2+pk*.3)*exp(-abs(dy)/12.)*(.3+.7*sq2.x)+chg*.03*exp(-abs(dy)/12.);
  /* repulsor wake: an ion trail behind the emitter, heat shimmer over the parted plates */
  if(abs(fx-71.)<.5&&rm<.5){float al=(pX-px.x)*dDir;float L=(30.+120.*max(spd,dI*.4))*(.6+.8*sq.w*2.);float u=clamp(al/L,0.,1.);float wk=dI*exp(-pow(dy/(.9+1.8*u),2.))*smoothstep(-2.,4.,al)*(1.-smoothstep(L*.6,L,al));
   addE+=imE(.88-.35*u)*wk*1.4*(1.-u)*min(sq.z,1.6);haze=max(haze,wk*.7);}
  /* the knob: a repulsor emitter (or a small reactor) that brightens while you drag */
  vec2 q=px-vec2(kn.x,sy);float r=length(q);float R0=8.5+2.*kn.z;float kc=clamp(R0+.5-r,0.,1.);
  float kI=.72+.1*sin(tm*1.7)+.55*drg+.3*kn.z+.4*act;vec3 kcol,kem=vec3(0.);float ny=q.y/R0;vec3 Nk=normalize(vec3(q/R0*.8*smoothstep(R0-2.5,R0,r),1.));
  if(o5.x<.5){float rimG=smoothstep(R0-1.6,R0-1.,r);kcol=mix(vec3(.17,.18,.2)*(.5+.6*(-ny)),imGold(Nk,atan(q.y,q.x)*R0,r,0.),rimG);
   float rings=0.;for(int j=0;j<3;j++){float rj=2.4+float(j)*1.7;rings+=1.-smoothstep(.18,.45,abs(r-rj));}kcol=mix(kcol,vec3(.02,.025,.035),rings*.8*(1.-rimG));
   float cr=exp(-r/1.7);kem=imE(.4+.35*min(kI,1.3))*rings*(1.-rimG)*kI*.7+imE(.55+.35*min(kI,1.3))*cr*kI*1.4;}
  else{float rimG=smoothstep(R0-1.4,R0-.8,r);kcol=mix(vec3(.16,.17,.19)*(.5+.6*(-ny)),imGold(Nk,atan(q.y,q.x)*R0,r,0.),rimG);float a=atan(q.y,q.x)-tm*.6*o3.z-kn.w*.2;float cs=TAU/8.;float am=mod(a,cs)-cs*.5;
   float coil=(1.-smoothstep(.5,.9,abs(r-5.2)-0.))*(1.-smoothstep(cs*.36*5.2,cs*.42*5.2,abs(am)*r));kcol=mix(kcol,mix(o2.rgb,vec3(.7,.36,.17),.5)*.45,coil);float gap=(1.-smoothstep(.5,.9,abs(r-5.2)))*(1.-coil);
   kem=imE(.4+.3*kI)*gap*kI*1.2+imE(.5+.3*min(kI,1.2))*exp(-r/1.9)*kI*1.1+imE(.45)*(1.-smoothstep(.2,.5,abs(r-3.4)))*kI*.6;}
  kcol+=vec3(.7)*pow(max(0.,1.-length(q-vec2(-2.5,-3.))/2.6),3.)*.25*o1.w;
  sCol=mix(sCol,kcol,kc);sEm=mix(sEm,kem,kc);sCov=max(sCov,kc);
  /* target track: a reticle of four curved brackets closes on the emitter while you drag and bites when you land; three range ticks either side */
  if(abs(fx-72.)<.5&&rm<.5){float land=sq.y>=0.?1.-smoothstep(.45,.75,sq.y):0.;float vis=max(dI,land)*min(sq.z,1.5);
   float cl=sq.y>=0.?smoothstep(0.,.16,sq.y):dI*.35;float rad=R0+2.+4.5*(1.-cl)*(.6+.4*sq.w*2.);float fl=sq.y>=0.?exp(-max(sq.y-.16,0.)/.09)*smoothstep(.1,.16,sq.y):0.;
   float a=atan(q.y,q.x)+(1.-cl)*.5;float am=mod(a,PI*.5)-PI*.25;float arc=(1.-smoothstep(.35,.85,abs(r-rad)))*(1.-smoothstep(.36,.46,abs(am)));
   float tip=(1.-smoothstep(.3,.7,abs(abs(am)-.41)*r))*(1.-smoothstep(0.,1.6,rad-r))*step(r,rad+.5);
   float tk=0.;for(int k=0;k<3;k++){float xo=R0+5.+float(k)*5.5;float dx=abs(abs(px.x-pX)-xo);tk+=(1.-smoothstep(.3,.65,dx))*step(3.,abs(dy))*step(abs(dy),6.5-float(k))*(1.-.25*float(k));}
   addE+=(imE(.6+.3*fl)*(arc+tip*.8)*(1.1+2.*fl)+imE(.7)*tk*1.2*(.5+.5*cl))*vis;}
  addE+=imE(.5+.2*drg)*exp(-max(r-R0,0.)/(3.+4.*drg))*(1.-kc)*(.1+.45*drg+.4*act)*o3.x*(1.-step(12.,abs(dy)));
  light+=drg*.15*exp(-r/24.);
  /* landing */
  if(sq.y>=0.&&rm<.5){float at=sq.y;
   if(abs(sq.x-70.)<.5){float run=at*320.;addE+=imE(.9)*exp(-r/4.)*exp(-at/.12)*1.4*sq.z;sEm+=imE(.75)*exp(-pow((abs(q.x)-run)/6.,2.))*exp(-at/.3)*core*2.2*sq.z*inside;}
   if(abs(sq.x-71.)<.5){/* lands as light: a soft bloom over the rail and the plates kick open round it */
    float bl=exp(-length(q*vec2(1.,2.2))/(7.+14.*sq.w*2.))*(exp(-at/.1)*1.8+exp(-at/.4)*.5)*sq.z;addE+=imE(.85)*bl*(1.-step(12.,abs(dy)));
    sEm+=imGap(exp(-at/.3)*1.6*sq.z)*exp(-abs(q.x)/24.)*(1.-plt)*(1.-inC)*(1.-outer);}
   if(abs(sq.x-73.)<.5)sEm+=imE(.7)*exp(-pow(dy/2.,2.))*exp(-abs(q.x)/30.)*exp(-max(at-.3,0.)/.12)*step(.28,at)*1.2*sq.z;}
 }
 /* composite */
 vec2 uv=uv0+dspF/res;if(haze>.002&&rm<.5){vec2 hq=px/vec2(5.,7.)+vec2(0.,tm*2.2);uv+=(vec2(n2(hq),n2(hq+7.3))-.5)*haze*3./res;}
 vec3 col=texture2D(film,uv).rgb*shade;
 col*=1.-shadow*.55;
 col+=col*LC.rgb*light*.9+LC.rgb*light*.03;
 col=mix(col,vec3(.75,.8,.85)*(.5+.5*shade),vapA);
 if(mCov>0.){vec3 bc=mCol*(1.+LC.rgb*light*.25)+mEm;col=mix(col,bc,mCov);}
 if(sCov>0.)col=mix(col,sCol,sCov);col+=sEm*sCov+addE;
 if(imLC>.001){vec3 lc=max(col,0.);float Lr=dot(lc*lc,vec3(.2126,.7152,.0722));float cap=.14;if(Lr>cap)col=mix(col,lc*sqrt(cap/Lr),imLC);}
 if(imLS>.001){vec3 W=vec3(.2126,.7152,.0722);vec3 lc=max(col,0.);float Lr=dot(lc*lc,W);float k0=.05,cp=.16;if(Lr>k0){float Ln=k0+(Lr-k0)*(cp-k0)/((cp-k0)+(Lr-k0));float sc=sqrt(Ln/Lr);vec3 cc=lc*sc;
  float mx=max(cc.r,max(cc.g,cc.b)),mn=min(cc.r,min(cc.g,cc.b));float sat=(mx-mn)/max(mx,1e-4);float hL=max(dot(imLH*imLH,W),1e-5);vec3 hc=imLH*sqrt(Ln/hL);
  cc=mix(cc,hc,(1.-smoothstep(.35,.85,sat))*smoothstep(0.,.25,1.-sc));col=mix(col,cc,imLS);}}
 col+=(h21(px+fract(tm*7.))-.5)/180.;
 gl_FragColor=vec4(col,1.);
}
