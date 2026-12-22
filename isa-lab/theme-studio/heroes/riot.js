/* ---------- RIOT & RUIN: a loud poster torn open over scarred timber ---------- */
/* Poster: paper stock, three inks laid over each other a little out of register. Timber: sawtooth growth rings, light from top left.
   te is the distance from the tear (+ timber, - poster) and tm the same as a mask, so every effect treats the two halves differently. */
SH.riot = `
#define PAP vec3(.95,.92,.85)
#define FW vec3(.89,.725,.51)
#define YEL vec3(1.,.79,.17)
#define TUR vec3(.12,.66,.66)
float QT=0.;vec2 SN=vec2(0.);float LB=0.; /* how quiet the face is, 1 asleep; across the ink: 0 on the spine, 1 at the edge */
float smn(float a,float b,float k){float h=max(k-abs(a-b),0.)/k;return min(a,b)-h*h*k*.25;}
/* 0 to 1 in n uneven jumps: stick, then slip */
float ss(float x,float n,float s){x=clamp(x,0.,1.)*n;float i=min(floor(x),n-1.),f=x-i;float w=.12+.5*h1(vec2(i,s));return (i+smoothstep(w,min(w+.3,1.),f)*(1.+.12*sin(f*PI)))/n;}
/* wears away in patches; k 0 whole, 1 gone */
float wear(vec2 v,float k){float n=ns(v*.33+S)*.65+ns(v*1.3)*.35;return smoothstep(k*1.25-.25,k*1.25-.12,n);}
/* one halftone screen: dots, then a chequer, then holes */
float scr(vec2 v,float a,float g,float c){vec2 u=rot(a)*v*(2.*PI/g);float s=.5+.25*(cos(u.x)+cos(u.y));return mix(fl((1.07-1.14*c-s)*g*.6),clamp(c,0.,1.),.72*QT);}
vec3 rest(vec3 c){float l=dot(c,vec3(.3,.59,.11));return mix(c,l*vec3(1.02,1.,.98),.50*QT)*(1.-.42*QT)*(1.-.16*QT*l);}
vec3 kes(float h){return h<.4?C*.94:h<.7?YEL:TUR;}
/* the poster, one coverage per plate; o1 o2 o3 are the slips of the three plates, g the screen, dry how starved the rollers are */
vec3 poster(vec2 v,vec2 o1,vec2 o2,vec2 o3,float g,float dry){
 float z=min(H.y,30.),hx=min(H.x,62.);vec2 cc=vec2((h1(vec2(S,2.))-.5)*hx*1.1,z*1.05);float r=z*1.12;vec2 nb=vec2(.83,.56);float b0=(h1(vec2(S,6.))-.5)*hx*.7;
 float br=.085*sin(T*.45+S)*G.x;
 vec2 a=v+o1;float c1=length(a-cc)-r,y=clamp(a.y/H.y*.5+.5,0.,1.),b1=abs(dot(a,nb)-b0+hx*.95)-3.4;
 float tk=max(fl(-c1+.3)*fl(-b1),fl(c1)*scr(a,.26,g,(.05+.40*y+br)*G.y));
 a=v+o2;float c2=length(a-cc)-r,b2=min(abs(dot(a,nb)-b0+hx*.95)-3.4,abs(dot(a,nb)-b0+hx*.95-7.)-1.1);y=clamp(a.y/H.y*.5+.5,0.,1.);
 float pk=max(max(fl(c2),fl(b2)),scr(a,1.31,g,clamp((.06+.62*y*y+br)*G.y,0.,.9)));
 a=v+o3;float c3=length(a-cc)-r;y=clamp(a.y/H.y*.5+.5,0.,1.);float yk=scr(a,0.,g,clamp((c3<0.?.16+.6*(1.-y):.14)*G.y,0.,.9));
 float st=1.-dry*smoothstep(.42,.75,ns(vec2(v.x*.02+S,(v.y+O.y)*.36)))*(.55+.45*ns(v*vec2(.25,1.6)));
 float mo=.9+.1*ns(v*.55);tk*=mix(1.,st,.8)*mo;pk*=st;
 vec3 c=PAP*(.9+.1*ns(v*1.7));c*=mix(vec3(1.),B*1.1,tk);c*=mix(vec3(1.),C,pk);c*=mix(vec3(1.),YEL,yk*.85);
 return c+C*pk*tk*.24+B*tk*.12;}
/* timber: rgb and, in w, how high the grain stands */
vec4 bark(vec2 v){vec2 w=v+O*.73;float f=w.y*.15+fbm(vec2(w.x*.017,w.y*.06)+S)*5.2+ns(vec2(w.x*.09,w.y*.5))*.3;
 float s=fract(f),id=floor(f);float up=smoothstep(1.,.86,s)*s;
 float fi=ns(w*vec2(.10,2.6)),po=smoothstep(.70,.80,ns(w*vec2(.22,1.9)+7.));
 vec3 c=mix(vec3(.37,.225,.13),vec3(.115,.06,.035),pow(up,2.2)*clamp(.35+.6*G.y,0.,1.));c*=.72+.42*fi;c*=.86+.28*h1(vec2(id,3.));
 c+=vec3(.16,.11,.07)*smoothstep(.14,.0,s)*G.y;c*=1.-.6*po*min(G.y,1.3);
 float sp=ns(vec2(w.x*.028,w.y*.21+4.))-.60;c*=1.-.8*bell(sp,.012)*step(.45,ns(vec2(w.x*.03,9.)));
 return vec4(c*(1.06-.22*v.y/H.y),up);}
/* two edges that do not agree: print stops at s=0, the paper runs on 0 to 5 u, then hairs. al runs along the tear */
vec3 rip(vec3 top,vec3 un,float s,vec2 v,float al,float wd,float lt,float sd){
 float w=wd*(5.6*smoothstep(.42,.92,ns(vec2(al*.15,sd)))+1.3*ns(vec2(al*.75,sd+5.))+.25);float e=s-w;
 float ha=pow(ns(vec2(al*2.3+s*.6,sd+8.)),6.)*5.*min(wd,2.);
 vec3 c=un*(1.-(.30+.42*lt)*exp(-max(e,0.)/(1.2+2.4*lt)));
 vec3 pp=PAP*(.80+.22*ns(v*vec2(1.5,1.1)+3.))*(1.-.22*clamp(e/w+1.,0.,1.)*lt)*(1.-.30*exp(-max(s,0.)/.5));
 c=mix(c,pp*.96,fl(e-ha)*.6);c=mix(c,pp,fl(e));return mix(c,top*(1.+.16*exp(min(s,0.)/1.6)*(1.-lt*.4)),fl(s));}
/* furrows: V cut, near wall dark, far wall pale, a broken lip standing up */
void gou(inout vec3 c,vec2 v,float n,float a,float heal,float tm,float z,float st,float gl){
 vec2 g=rot(-.42)*v/z;float L=H.y*1.2/z+4.;vec3 lp=mix(PAP,FW,tm);
 for(int i=0;i<7;i++){float k=float(i);if(k>=n)break;vec2 h=h2(vec2(k,S+1.)),j=h2(vec2(k+9.,S+4.));
  float y=g.y/(L*(.70+.42*j.x))+(j.y-.5)*.5;if(abs(y)>1.||y>-1.+2.1*clamp((a-h.y*.07)/.09,0.,1.))continue;
  float x=g.x-(k-(n-1.)*.5)*7.9-(h.x-.5)*5.4-g.y*(h.y-.5)*.26-sin(y*2.3+h.x*6.)*.9-(ns(vec2(g.y*.5,k*7.+S))-.5)*.8;if(abs(x)>9.)continue;
  float w=(1.5+2.8*j.x*j.x)*pow(1.-y*y,.45)*(1.-.5*smoothstep(-.2,1.,y))*(.75+.5*ns(vec2(g.y*.4,k+S)));w*=mix(1.,smoothstep(.32,.5,ns(vec2(g.y*.45,k*3.+S))),smoothstep(.1,.8,y));w*=1.-heal;if(w<.12)continue;
  float q=x/w,sk=ns(vec2(x*2.4+k*5.,g.y*.13));
  vec3 f=mix(vec3(.15,.078,.04)*(.6+.8*sk),FW*(.66+.46*sk)*(.82+.2*q),smoothstep(.02,.40,q+(sk-.5)*.5));f*=1.-.55*bell(q+.08,.16);
  f=mix(f,PAP*(q<0.?.55:.95),(1.-tm)*smoothstep(.66,.8,abs(q)));f=mix(f,C*(.5+.4*sk),clamp(bell(q+.12,.36)*gl*exp(-a*.9)*(.75-.45*tm),0.,1.));
  float lw=(.10+2.3*pow(ns(vec2(g.y*.42,k*3.+S+3.*sign(x))),3.2))*(1.-heal);
  c*=1.-.5*st*exp(-max(x-w-lw,0.)/1.5)*step(0.,x);
  c=mix(c,lp*(x<0.?1.:.55)*(.78+.3*ns(g*vec2(1.6,.8))),fl((abs(x)-w-lw)*z)*st);c=mix(c,f,fl((abs(x)-w)*z)*min(st*1.15,1.));}}
/* thrown ink: a body, arms that thin and end in a bead, loose drops */
float splat(vec2 u,float r,float am){float s=length(u*vec2(1.,1.12))-r*.8,nr=s;SN=u/(r*.8);
 for(int i=0;i<11;i++){vec2 h=h2(vec2(float(i),S+5.));float an=(float(i)+h.x*1.1)*.5712;vec2 e=vec2(cos(an),sin(an));float L=r*(.8+am*(.12+.95*h.y*h.y)),b=r*(.05+.12*h.x)+.4,t=clamp(dot(u,e),0.,L);
  float wa=mix(r*.26,b*.5,t/L),qa=length(u-e*t)-wa,qb=length(u-e*L)-b;if(qa<nr){nr=qa;SN=(u-e*t)/wa;}if(qb<nr){nr=qb;SN=(u-e*L)/b;}
  s=smn(s,qa,r*.16);s=min(s,qb);if(h.y>.4)s=min(s,length(u-e*(L+b*2.+r*.25*h.x))-b*.6);}
 return s+(ns(u*.45+S)-.5)*1.5;}
/* wet ink: solid colour, a heavy lower edge, one tight glint on the side of the light */
vec3 wet(vec2 u,float s){float m=length(SN),a=dot(SN/max(m,.01),vec2(-.62,-.78));vec3 k=mix(C,C*C,.30)*(.90+.12*ns(u*.21));
 k*=1.-.30*smoothstep(.2,1.,m)*smoothstep(.3,-.8,a);k*=1.+.10*smoothstep(.0,1.,a)*m;k*=1.-.30*smoothstep(-1.1,0.,s);
 float g=smoothstep(.20,.10,abs(m-.76+.10*ns(u*.6)))*smoothstep(.72,.86,a)*smoothstep(-.4,-.8,s)*smoothstep(.22,.32,ns(u*.42+S))*(1.-smoothstep(.35,.8,LB));
 return mix(k,vec3(1.,.97,.93),min(1.,D.z*(g+.22*bell(m-.6,.35)*smoothstep(.3,1.,a))));}
/* a scrap of the face, and the hole it leaves: round, square or a strip, always torn */
float pc(vec2 b,float ty,float s,float sd){float n=(ns(b*.85+sd*7.)-.5)*1.9*min(s*.30,1.);if(ty<.3)return length(b*vec2(1.,1.25))-s+n;
 if(ty<.72){b.x+=b.y*.35;return max(abs(b.x)-s*1.15,abs(b.y+b.x*.15)-s*.74)+n;}return max(abs(b.x)-s*1.9,abs(b.y+b.x*b.x*.05)-s*.46)+n*.4;}
/* ink thrown past the edge falls back at once; what hangs below ends round */
float air(float d){return p.y>H.y*.6?max(d-6.5,0.)*1.1:max(d,0.)*mix(.55,5.,smoothstep(.08,.30,A));}
void put(inout vec3 c,inout vec4 o,vec3 k,float m){c=mix(c,k,m);o=mix(o,vec4(k,1.),m);}
vec4 over(vec4 a,vec4 o,float d){o*=(1.-fl(d))*smoothstep(11.5,9.,d);return a*(1.-o.a)+o;}
/* a die-cut sticker */
float cut(vec2 u,float r,float k,float sd){if(k<.5){float n=floor(9.+4.*h1(vec2(sd,1.))),t=atan(u.y,u.x)/(2.*PI)*n+n,i=mod(floor(t),n),f=1.-abs(fract(t)-.5)*2.;return (length(u)-r*mix(.70,.98+.30*h1(vec2(i,sd)),f))*.8;}
 return k<1.5?bx(u,vec2(1.42,.58)*r,2.5):length(u*vec2(1.,1.06))-r*.84;}
vec3 inkd(vec2 u,float r,float k,float hh){vec3 f=k<.5?kes(hh):k<1.5?(hh<.5?C*.94:mix(YEL,C,.45)):YEL;if(k<.5)return mix(f,mix(f*.45,C*.6,.35),scr(u,.4,4.2,clamp(.12+.5*length(u)/r,0.,.7)));if(k<1.5)return mix(f*.94,hh<.5?B*.8:C*.5,fl(abs(mod(u.x+u.y*.5,8.)-4.)-1.9));return mix(f*.92,mix(C,B,.25),fl(-u.y-sin(u.x*.5)*1.2+r*.16));}
void lay(inout vec3 c,vec2 u,float r,float k,float hh,float sd,float pe,float st,float gz){ /* pe: how far it has peeled, 0 to 1 */
 vec2 n=normalize(vec2(.8,.6));float f=r*(1.62-3.3*pe),t=dot(u,n)-f;float dd=cut(u,r,k,sd);
 if(t<0.){float lift=.8+2.2*pe;c*=1.-.45*st*exp(-max(cut(u-vec2(.6,.9)*lift,r,k,sd),0.)/(1.+lift));
  vec3 s=mix(PAP*.97,inkd(u,r,k,hh),fl(dd+1.9));s*=1.+.10*ns(u*.5)-.05;s+=gz*.42*bell(dot(u,vec2(.86,-.5))+r*.45,2.6)*smoothstep(r*1.3,r*.4,length(u));s*=1.-.35*exp(t/2.2)*step(.01,pe);c=mix(c,s,fl(dd)*st);
  float bd=cut(u-2.*t*n,r,k,sd);if(pe>.01){c*=1.-.35*st*exp(-max(bd,0.)/2.)*fl(t);c=mix(c,PAP*(.60+.36*smoothstep(0.,-5.,t))*(.93+.1*ns(u*2.))*mix(vec3(1.),mix(PAP,C,.35)*.8,fl(abs(mod(u.x+u.y,7.)-3.5)-.5)),fl(bd)*st);}}
 else c*=1.-.3*st*exp(-t/1.8)*step(cut(u-t*n,r,k,sd),0.)*step(.01,pe)*step(pe,.99);}
/* one thread, twisted, with its two holes */
void thr(inout vec3 c,vec2 v,vec2 a,vec2 b,float w,float on,vec3 tc){if(on<=0.)return;vec2 e=b-a;float L=length(e);e/=L;vec2 q=v-a;float t=dot(q,e),x=dot(q,vec2(-e.y,e.x));float m=sg(v,a,b);
 c*=1.-.5*on*exp(-max(sg(v-vec2(.7,1.),a,b)-w,0.)/1.1);c=mix(c,vec3(.04,.02,.02),max(fl(length(v-a)-w*1.35),fl(length(v-b)-w*1.35))*on);
 c=mix(c,tc*(.86+.16*sin(t*2.7+x*2.2))*(1.-.22*x/w),fl(m-w)*on);}
float wb(vec2 v,float sc){vec2 kc=vec2(H.x*.45*(h1(vec2(S,4.))>.5?1.:-1.),2.);float r=length((v-kc)*vec2(.42,1.))+fbm(v*.055+S)*11.;float s=fract(r*sc/5.2);return smoothstep(.12,.2,s)*smoothstep(.98,.74,s)*(1.-.8*smoothstep(.66,.74,ns(v*vec2(.16,1.3)+S)));}
/* dry felt: streaks fixed across the nib, long along the stroke, coming and going */
float felt(float x,float al){float dr=ns(vec2(al*.13,S+3.))+.35*smoothstep(80.,92.,al);return .9*smoothstep(.93-.36*dr,1.01-.36*dr,ns(vec2(x*1.05+20.,al*.12+S)));}
void main(){
 float d=shape(p);vec3 add=vec3(0.),col;vec4 ov=vec4(0.);float qt=clamp(1.-.3*G.x-.1*G.x*G.x,0.,1.);vec2 q=mp();float dp=length(p-P),st=min(D.x,1.);
 if(K>3.5){ /* rail: a torn paper strip over timber */
  float x=p.x+H.x,at=Q.x,dk=x-at;QT=qt*(1.-max(max(V,Q.w),Q.z>=0.?1.-smoothstep(1.1,1.7,Q.z):0.));float tr=bx(p,vec2(H.x,4.6),2.);float on=step(x,at);vec4 bk=bark(p*1.4);col=mix(vec3(dot(bk.rgb,vec3(.4))),bk.rgb,.75)*.40;
  float ro=abs(p.y)-3.1-(ns(vec2(x*.16,1.+step(0.,p.y)*5.))-.5)*1.6-(ns(vec2(x*.8,3.+step(0.,p.y)*5.))-.5)*.9;
  float e=Q.z>=0.?exp(-Q.z*1.5)*D.x:0.;float lo=min(Q.y,at),hi=max(Q.y,at);vec3 ps=poster(p*1.6,vec2(0.),vec2(.7,.4),vec2(-.5,.5),4.6,0.);
  float w=2.2*pow(ns(vec2(x*.3,step(0.,p.y)*7.)),2.);vec3 sp=mix(col*(1.-.5*exp(-max(ro-w,0.)/1.)),PAP*(.85+.15*ns(p*1.6)),fl(ro-w));sp=mix(sp,ps*1.12,fl(ro));
  if(F>1.5&&Q.z>=0.&&Q.z<1.7){ /* bites out of the strip, one for every scrap in the air */
   float hh=9.;for(int i=0;i<10;i++){vec2 r=h2(vec2(float(i),S+3.)),j=h2(vec2(float(i),S+13.));vec2 b=vec2(dk+7.+min(40.*D.y,at*.45)*r.x*r.x,p.y-(r.y-.5)*6.4);if(abs(b.x)>9.)continue;hh=min(hh,pc(rot(j.y*6.)*b,j.x,2.5+2.*r.y,j.y));}
   hh+=6.*smoothstep(1.,1.6,Q.z);sp=mix(sp,PAP*(.8+.2*ns(p*1.7)),fl(hh-.9)*st*fl(ro-w));sp=mix(sp,bk.rgb*mix(.35,.8,smoothstep(-3.,3.,p.y)),fl(hh)*st);}
  col=mix(col,sp,on);col=rest(col);
  if(F<.5&&Q.z>=0.){float hd=mix(Q.y,at,ss(Q.z/.34,4.,S));float in_=step(min(Q.y,hd),x)*step(x,max(Q.y,hd));float sl=min(abs(hd-Q.y)*.55,46.),a0=abs(x-Q.y),a1=abs(x-hd);float hw=3.1*D.y*(.35+1.*ns(vec2(x*.11,S)))*clamp(1.6-Q.z*1.2,0.,1.)*pow(clamp(a0/max(sl,1.),0.,1.),.75)*clamp(a1/9.,0.,1.);float s=abs(p.y+(ns(vec2(x*.07,S+4.))-.5)*3.)-hw;float wo=.3+1.3*ns(vec2(x*.5,step(0.,p.y)*5.));
   col=mix(col,PAP*(.8+.2*ns(p*1.7)),fl(s-wo*min(hw*.8,1.))*in_*step(.12,hw));vec3 un=bk.rgb*mix(.4,.75,smoothstep(-2.,2.,p.y));un=mix(un,C*.7,.4*D.z*exp(-Q.z*1.6));col=mix(col,un,fl(s)*in_);}
  if(F>.5&&F<1.5){float al=abs(dk),k=max(e,Q.w);float bk2=step(0.,-dk*sign(at-Q.y+.01));float h=5.4*D.y*k*exp(-al/70.)*bk2;float s=abs(p.y)-h*(.35+1.1*ns(vec2(x*.10,step(0.,p.y)*4.+S)));col=mix(col,C*(.72+.3*ns(vec2(x*.06,p.y*1.4))),fl(s)*.94);col+=.35*D.z*bell(s+1.5,.6)*step(p.y,0.)*k*step(0.,h-.5);
   float c0=floor(x/9.);vec2 r=h2(vec2(c0,S));float dl=(5.+9.*r.x*r.x*D.y)*k*exp(-al/80.)*bk2*step(.35,r.y);float dx=abs(mod(x,9.)-3.-3.*r.x);float dr=min(max(dx-.7,abs(p.y-dl*.5)-dl*.5),length(vec2(dx,p.y-dl))-1.2);add+=C*.9*fl(dr)*step(1.,dl);}
  if(F>1.5&&Q.z>=0.&&Q.z<1.5){for(int i=0;i<18;i++){vec2 r=h2(vec2(float(i),S+3.)),j=h2(vec2(float(i),S+13.));float up=j.x<.72||i<9?-1.:1.,t=Q.z,go=1.-exp(-t*(13.+8.*r.y));
    vec2 c=vec2(-7.-min(40.*D.y,at*.45)*r.x*r.x+(h1(vec2(float(i),S+23.))-.36)*92.*D.y*(1.-exp(-t*5.)),(r.y-.5)*6.4+up*(5.5+7.*j.y)*go+(up<0.?34.:4.)*t*t*(.5+r.x));vec2 b=vec2(dk,p.y)-c;if(dot(b,b)>50.)continue;
    float fp=cos(t*(7.+6.*r.x)+float(i)*1.9);b=rot(j.y*6.+t*(5.+8.*r.y)*(r.x-.5)*2.)*b;b.y/=max(abs(fp),.5);float m=pc(b,j.x,2.5+2.*r.y,j.y);float o=(1.-smoothstep(.95,1.4,t))*min(D.x,1.)*smoothstep(14.5,11.5,abs(c.y));
    vec3 k=fp>-.4?(j.y<.38?C:j.y<.62?B*1.25+.05:j.y<.82?YEL:PAP):PAP*.8;put(col,ov,PAP*.96,fl(m-.3)*o);put(col,ov,k*(.75+.25*abs(fp)),fl(m+.25)*o);}}
  vec2 kp=vec2(dk,p.y);float ra=8.6+Q.w*1.5+e*1.2;float ks=length(kp)-ra-(ns(kp*.55+rot(at*.02)*vec2(3.,0.))-.5)*3.;vec3 kn=C*(.86-.10*kp.y/ra)*(.92+.14*ns(kp*1.4));
  kn=mix(kn,B*.6+C*.12,fl(abs(length(kp)-4.7)-.55)*step(.25,ns(kp*.7+4.)));kn=mix(kn,PAP,fl(length(kp)-2.1));kn=mix(kn,rest(kn),.6);kn+=.25*bell(length(kp-vec2(-2.6,-3.4))-1.,1.2)*G.z*.6;
  add*=1.-fl(ks);col=mix(col,vec3(.05,.03,.03),.5*exp(-max(ks,0.)/1.5));col=mix(col,PAP*.96,fl(ks));col=mix(col,kn,fl(ks+1.5));
  ov*=1.-fl(ks);gl_FragColor=over(done(col,add,min(tr,ks)),ov,min(tr,ks));return;}

 /* wakes under the pointer and for as long as a press lasts */
 float en=is(6.)?1.2:is(5.)?1.7:is(0.)||is(7.)?1.8:is(3.)?1.9:2.05,aw=max(V,A<0.?0.:smoothstep(-.02,.05,A)*(1.-smoothstep(en-.45,en,A)));QT=qt*(1.-aw);
 LB=K>.5?smoothstep(18.,9.,length(p)):smoothstep(18.,7.,abs(p.y))*smoothstep(3.,20.,H.x-abs(p.x));
 float E1=E.x,E2=E.y;vec2 v=p;float shk=0.;
 if(is(7.))shk=exp(-pow((A-.27)/.07,2.));if(is(8.))shk=.35*exp(-pow((A-.62)/.05,2.));if(is(9.))shk=.4*exp(-pow((A-.44)/.05,2.));
 v+=vec2(sin(T*70.),cos(T*83.))*shk*1.6*st;
 /* where the tear runs */
 float side=h1(vec2(S,4.))>.5?1.:-1.;float tx=(K>.5?H.x*(.10+.35*(h1(vec2(S,8.))-.5)):H.x*(.18+.4*(h1(vec2(S,8.))-.5)));
 if(K>2.5)tx=0.;
 float spin=T*.25*W+(A>=0.?ez(A/.7)*PI*2.:0.);vec2 r0=K>2.5?rot(spin)*v:v;
 float al=r0.y-r0.x*.35,js=K>.5?.62:1.;
 float jag=((ns(vec2(al*.10,S))-.5)*13.+(ns(vec2(al*.33,S+3.))-.5)*6.*ns(vec2(al*.12,S+6.)))*js+(ns(vec2(al*1.05,S+3.))-.5)*3.4*ns(vec2(al*.21,S+2.))+(ns(vec2(al*2.9,S))-.5)*.7;
 float fr=(r0.x+r0.y*.4-tx)*side*.928,te=fr-jag*side+G.x*(1.-aw)*1.3*sin(T*.6+al*.13),wd=1.+(1.-aw)*G.x*.45*sin(T*.8+al*.21+2.),tens=0.;vec2 fn=K>2.5?vec2(0.):vec2(.928,.371)*side;
 float far=(K>.5?H.x+H.y*.4:H.x+H.y*.4)*.928-tx*side*.928+2.;

 vec3 po,ba;vec2 o1=vec2(0.),o2=vec2(.7,.45),o3=vec2(-.6,.5);float gs=4.7,dry=0.,mis=0.;
 if(is(6.)){ /* misprint: every plate loses its place; the timber turns out to be printed too */
  float sp=floor(A*13.),j=1.-ss((A-.34)/.62,4.,S);mis=j;float k=j*7.5*D.y*(.72+.5*h1(vec2(sp,3.)));vec2 w1=h2(vec2(sp,1.))-.5,w2=h2(vec2(sp,2.))-.5;float hv=min(H.y/22.,1.2);
  o1+=(vec2(-.62,.28)+w1*.5)*k*hv;o2+=(vec2(.9,-.42)+w2*.6)*k*hv;o3+=(vec2(.1,.85)+w1.yx*.5)*k*hv;gs=mix(4.7,5.4*E1,min(j*3.,1.));dry=j*E2*st;}
 if(is(8.)){ /* tug of war: the line itself is dragged both ways, in jerks */
  float n=floor(E2+.5),lag=.10*ns(vec2(al*.16,S+7.));float a1=ss((A-lag*.5)/.46,n,S),a2=ss((A-.62-lag)/.36,max(n-1.,1.),S+2.),a3=ss((A-1.18-lag)/.5,max(n-1.,1.),S+4.);
  float am=(K>.5?H.x*.60:H.x*.50)*E1*D.y;te+=am*(a1-1.75*a2+.75*a3);fr=te;float mo=max(a1*(1.-a1),a2*(1.-a2))*4.;tens=(1.-a3)*smoothstep(0.,.06,A)*st;wd=1.+.7*tens+.6*mo*tens;}
 float wk=0.,flap=0.,fd=0.;
 if(is(9.)){ /* woodblock: the sheet goes over the timber (flap edge), then folds back at fd */
  float sl=ez((A-.36)/.08)*step(.36,A);flap=far*sl;fd=A<.62?far+4.:mix(far+4.,0.,ss((A-.62)/.42,4.,S));wk=1.-smoothstep(1.55,1.95,A);if(A<.62&&A>.36)te=te-(far+14.)*sl;}
 float gy=G.y;po=poster(v,o1,o2,o3,gs,dry);vec4 bk=bark(v);ba=bk.rgb;
 if(is(6.)){float L=dot(ba,vec3(.4,.4,.2));vec2 a=v+o1*.6;vec3 pr=PAP;pr*=mix(vec3(1.),mix(B,vec3(.1,.07,.08),.5),scr(v+o1*.6,.26,gs,clamp(1.08-L*1.2,0.,.93))*(1.-dry*.5));pr*=mix(vec3(1.),C,scr(v+o2*.6,1.31,gs,.72));pr*=mix(vec3(1.),YEL,scr(v+o3*.6,0.,gs,.6));ba=mix(ba,pr+ba*.35,min(mis*2.,1.)*st);}
 if(tens>0.){float fo=ns(vec2(al*.42+fr*.05,S+1.))-.5;po*=1.+tens*1.3*fo*exp(min(te,0.)/16.);ba*=1.-tens*.85*smoothstep(.62,.70,ns(vec2(al*.55,fr*.045+S)))*exp(-max(te,0.)/13.);}
 float lt=K>2.5?.7:side>0.?1.:.25;float tm=smoothstep(-.3,.3,te);
 col=rip(po,ba,te,v,al,wd,lt,S+9.);if(tens>0.)col+=C*tens*D.z*.42*exp(-abs(te-3.)/3.5)*tm;
 col+=smoothstep(.1,-1.1,p.y/H.y+.2)*.05*G.z;
 /* the worn edge: paper deckle on one side, a chipped bevel on the other */
 float lg=clamp(-(p.x/H.x*.45+p.y/H.y),-1.,1.),wo=.35+1.5*ns(vec2(p.x+p.y,p.x-p.y)*.23+S);
 vec3 ew=mix(PAP*(.72+.22*lg),lg>0.?vec3(.52,.34,.2):vec3(.045,.025,.015),tm);col=mix(col,ew,fl(-d-wo*1.15*G.w)*(tm>.5?.35+.4*abs(lg):.82)*step(.01,G.w));

 if(is(0.)){vec2 c=vec2(K>.5?0.:clamp(P.x,-H.x*.55,H.x*.55),0.),u=v-c;if(M>.5)u.x=-u.x;float he=smoothstep(.85*E2,min(1.65*E2,1.76),A);gou(col,u,floor(E1+.5),A,he,tm,D.y,st,D.x*D.z);
  for(int i=0;i<7;i++){vec2 r=h2(vec2(float(i),S+21.));vec2 k=c+vec2((r.x-.5)*50.+30.*A,H.y*.6+8.-60.*A*(r.y+.3)+150.*A*A);vec2 b=rot(A*14.+r.x*9.)*(p-k);float m=fl(max(abs(b.x)-1.3-2.*r.y,abs(b.y)-.55))*env(A,.04,.3,.45)*st;if(d>0.)add+=mix(PAP,FW,step(.4,r.x))*m;else col=mix(col,mix(PAP,FW,step(.4,r.x)),m);}}
 if(is(1.)){ /* ink bomb: gloss on the paper, soaked along the grain on the timber */
  vec2 u=v-P*vec2(1.,.7);float r=min(H.y*.80,23.)*D.y*(.82+.18*smoothstep(0.,.035,A));float s=splat(u,r,E1);if(d<0.)s-=tm*(bk.w-.38)*(1.+4.5*ez(A/.9))*smoothstep(0.,-4.,d);
  float lo=length(u);float dr=99.;vec2 dn=vec2(0.);for(int i=0;i<5;i++){vec2 h=h2(vec2(float(i),S+31.));float x0=(float(i)-2.+(h.x-.5)*.9)*r*.52,y0=r*.62*sqrt(max(1.-x0*x0/(r*r),.0)),L=(8.+30.*h.y*h.y*h.y+9.*h.x)*E2*ss((A-.05)/(.45+.6*h.x),3.,h.x*9.),w=.8+.8*h.x;vec2 c=u-vec2(x0,y0);float q1=smn(max(abs(c.x)-w*(1.+.5*exp(-max(c.y,0.)/2.)),abs(c.y-L*.5)-L*.5),length(c-vec2(0.,L))-w*1.5,1.);if(q1<dr){dr=q1;dn=c.y>L-w?(c-vec2(0.,L))/(w*1.5):vec2(c.x/w,0.);}}
  if(dr<s&&dr<.5)SN=dn;s=smn(s,dr,1.2);s+=air(d);float o=wear(v*vec2(mix(1.,.35,tm),1.),smoothstep(1.35,1.98,A))*st;
  col+=C*D.z*.26*o*exp(-max(s,0.)/6.);col*=1.-.55*o*exp(-max(s,0.)/1.4);put(col,ov,wet(u,s)*(1.-.22*tm*(1.-bk.w)*smoothstep(-6.,-1.,s)),fl(s)*o);}
 if(is(2.)){float n=floor(E1+.5);for(int i=0;i<5;i++){float s=float(i);if(s>=n)break;float t=A-s*.12;if(t<0.)break;vec2 h=h2(vec2(s,S+2.)),j=h2(vec2(s,S+12.));float sg_=mod(s,2.)<.5?-1.:1.;
   vec2 c=i==0?P*.8:vec2(sg_*(.30+.5*h.x)*H.x*(K>.5?.8:1.),(h.y-.5)*1.1*H.y);float k=mod(s+floor(S*3.),3.);float r=min(H.y*.66,16.5)*D.y*(.8+.35*j.x)*(1.+1.1*exp(-t*26.)-.09*exp(-pow((t-.12)/.04,2.)));
   float an=((j.y-.5)*1.1+.18*sg_)*E2;float pe=ss((t-.85-.12*h.x+.32*step(0.,(c.x-tx)*side))/.42,4.,s);if(pe<.995)lay(col,rot(an)*(v-c),r,k,fract(s*.41+h1(vec2(S,1.))),s+S,pe*.98,st,D.z*(1.+1.6*exp(-t*9.)));}}
 if(is(3.)){ /* scribble: one breath of leaning loops and a slash back. A flat nib held at one angle: broad across it, hairline along it, streaks where felt is dry */
  float bo=mod(floor(A*8.),4.),go=pow(clamp(A/.72,0.,1.),.8);go=clamp(go+.035*sin(go*19.),0.,1.)*92.;float sm=step(.5,K),lp=mix(2.1+1.1*E1,1.15+.5*E1,sm),zy=min(H.y,26.)*mix(.70,.74,sm)*D.y,ww=mix(5.6,4.4,sm)*E2;
  vec2 nb=vec2(.72,-.69)*ww,u=v;if(M>.5)u.x=-u.x;u+=(vec2(ns(u*.13+bo*7.),ns(u*.13+bo*7.+40.))-.5)*1.3;float m=9.,un=-99.,al=0.,f=0.,tot=0.;vec2 pv=vec2(0.),ce=vec2(0.);
  for(int i=0;i<=92;i++){float s=float(i),t=s/76.;vec2 c;if(t<=1.){float th=t*lp*2.*PI+2.5,li=t*lp;float rr=mix(.78+.36*ns(vec2(li*.9,S+5.)),.95,sm*.7);c=vec2(mix(mix(-.68,-.10,sm),mix(.80,.12,sm),t+.03*sin(t*9.+S))*H.x+cos(th)*zy*mix(.66,.86,sm)*rr,sin(th)*zy*rr+(ns(vec2(li*.8,S))-.5)*7.*(1.-sm));c.x-=c.y*.42;ce=c;}
   else{float k=(s-76.)/16.;vec2 c1=vec2(H.x*.92,zy*1.25),c2=vec2(-H.x*.80,zy*(.62+.3*h1(vec2(S,9.))));c=mix(mix(ce,c1,k),mix(c1,c2,k),k);}
   if(i>0){if(s>go+1.)break;vec2 b=mix(pv,c,clamp(go-s+1.,0.,1.)),e=(b-pv)*.5,w=u-(b+pv)*.5;float L=max(length(e),.01);e/=L;float cr=abs(e.x*nb.y-e.y*nb.x),x=e.x*w.y-e.y*w.x,y=dot(w,e);
    float dd=max(max(abs(x)-cr,(abs(w.x*nb.y-w.y*nb.x)-cr*L)/ww),abs(y)-L-abs(dot(nb,e)))-.65;
    if(dd<.6){if(s-un>6.){if(un>0.)tot+=fl(m)*(1.-felt(f,al));m=9.;}un=s;}if(dd<m&&s-un<.5){m=dd;f=x/(cr+.65)*ww;al=s+y/L*.5;}}pv=c;}
  tot+=fl(m+(ns(v*1.3)-.5)*.5)*(1.-felt(f,al));
  float o=wear(v,smoothstep(1.35,1.88,A))*st;vec3 k=C*(.80+.17*min(D.z,2.))*(1.-.16*tm*(1.-bk.w));k=mix(k,k*mix(C,vec3(.6),.35)*.92,clamp(tot-1.,0.,1.)*.72);k*=1.-.30*clamp(tot-2.,0.,1.);
  float gr=o*smoothstep(0.,.16,A);col=mix(col,vec3(dot(col,vec3(.3,.5,.2)))*vec3(.8,.92,1.),.45*gr)*(1.-.42*gr); /* the face steps back so the ink reads on its own colour too */
  col=mix(col,mix(k,col*k*1.3,.08),min(tot,1.)*o);}
 if(is(4.)){ /* stitch-up: the face splits, single bars go in, each one draws it shut */
  float n=floor(E1+.5),u=clamp((q.x+H.x)/(2.*H.x),0.,1.),dn=(A-.30)/.75,op=ez(A/.10);float y=v.y-(ns(vec2(v.x*.07,S))-.5)*9.-(ns(vec2(v.x*.35,S))-.5)*2.5;float cl=smoothstep(u+.02,u+.16,dn*1.2);
  float w0=min(H.y*.40,11.)*D.y*(.45+.75*ns(vec2(v.x*.11,S+2.)))*smoothstep(0.,.14,u)*smoothstep(1.,.86,u);float w=w0*op*(1.-cl);float o=1.-smoothstep(1.75,2.15,A);
  float s=w-abs(y)+(ns(vec2(v.x*.9,sign(y)*3.+S))-.5)*1.3;vec3 un=mix(ba*.75,vec3(.05,.02,.015),tm)*(.45+.55*smoothstep(-w,w*.6,y));un+=C*D.z*.55*bell(y-w*.25,w*.45+.1);
  float seam=bell(y,.7)*cl*o;col*=1.-.65*seam;col*=1.+.22*cl*o*clamp(-y/2.5,-1.,1.)*exp(-abs(y)/4.);if(w>.3)col=mix(col,rip(col,un,s,v,v.x+sign(y)*40.,.42,.6,S+3.),st);
  float id0=floor(u*n);for(int k=-1;k<2;k++){float id=id0+float(k);if(id<0.||id>=n)continue;vec2 h=h2(vec2(id,S+7.));float ux=(id+.5+(h.x-.5)*.45)/n;float on=step(ux*.92,dn)*o*st;if(on<=0.)continue;float x0=(ux*2.-1.)*H.x*(M>.5?-1.:1.),pl=smoothstep(ux+.02,ux+.16,dn*1.2);float hh=(5.4+2.4*h.y)*E2+w0*.75*(1.-pl);
   float yy=(ns(vec2(x0*.07,S))-.5)*9.+(ns(vec2(x0*.35,S))-.5)*2.5;vec2 a=vec2(x0-1.6*(h.y-.2),yy-hh*(.8+.4*h.x)),b=vec2(x0+2.4*(h.x-.3),yy+hh);vec3 tc=mix(PAP,C,.10);thr(col,v,a,b,1.05,on,tc);
   if(h.y>.35){vec2 kn=mix(a,b,h.x>.5?.26:.72);vec2 z=v-kn;col=mix(col,tc*(.75+.25*sin(z.x*3.+z.y*4.)),fl(length(z*vec2(.8,1.1))-1.6)*on);thr(col,v,kn,kn+vec2(3.2*(h.x-.3)+1.,2.6),.38,on,tc);}}}
 if(is(5.)){ /* confetti pop: every scrap in the air has its own hole, same shape, same size; they come off in clumps */
  float o=1.-smoothstep(1.2,1.65,A),hh=20.,z0=min(H.y/25.,1.)*.25+.75;vec2 hn=vec2(0.);float ca=S*2.4;
  for(int n=0;n<2;n++){if(n==1){hh+=9.*smoothstep(1.1,1.6,A);vec3 un=mix(ba*(.34+.6*smoothstep(-.6,.9,dot(hn,vec2(.5,.8)))),FW*(.55+.45*ns(v*vec2(.3,2.6)))*(.55+.45*smoothstep(-.7,.3,hn.y)),tm);un+=C*D.z*.50*exp(-A*1.6)*smoothstep(.9,.0,length(hn-vec2(.2,.35)));col=rip(col,un,-hh,v,v.x+v.y*1.4,.60*(1.-.6*tm),.75,S+5.);}
  for(int i=0;i<26;i++){float s=float(i);if(s>=E1*13.)break;vec2 r=h2(vec2(s,S+11.)),j=h2(vec2(s,S+19.));float cl=mod(s,3.),t=A-.004-cl*.035-r.y*.02;if(t<0.)continue;
   vec2 hc=P+(cl<.5?vec2(0.):vec2(cos(ca+cl*2.6),sin(ca+cl*2.6))*vec2(H.x*(cl<1.5?.45:.72),H.y*.62)*min(D.y,1.3))+vec2(cos(s*2.4),sin(s*2.4))*vec2(1.25,.9)*(1.+9.5*r.x)*z0*D.y;
   float sz=(1.3+4.*pow(j.x,2.)+(s<2.5?2.6:0.))*z0,ty=fract(j.y+s*.38),wdn=step(0.,(hc.x+hc.y*.4-tx)*side);if(wdn>.5)ty=.72+.28*ty;mat2 ro=rot(wdn>.5?(j.y-.5)*.7:j.y*6.);
   if(n==0){vec2 b=v-hc;if(dot(b,b)<110.){float q1=pc(ro*b,ty,sz,j.y)+(1.-st)*6.;if(q1<hh)hn=b/sz;hh=smn(hh,q1,1.);}continue;}
   float an=(r.x-.5)*4.6-PI*.5;vec2 k=hc+vec2(cos(an),sin(an))*(H.x*.55+15.)*(.3+r.y)*D.y*(1.-exp(-t*5.5))+vec2(sin(t*7.+s)*2.,58.*t*t*E2*.7),b=p-k;if(dot(b,b)>110.)continue;
   float fp=cos(t*(8.+5.*r.x)+s*1.9);b=rot(t*(3.+5.*r.y)*(r.x<.5?-1.:1.))*ro*b;b.y/=max(abs(fp),.42);float m=pc(b,ty,max(sz,1.7),j.y)+9.*smoothstep(6.5,9.5,shape(k));
   vec3 kc=wdn>.5?FW*(.70+.35*ns(b*vec2(.4,2.6))):fp>-.45?(j.y<.42?C:j.y<.72?B*1.3+.04:YEL):PAP*.84;kc*=.74+.26*abs(fp);col*=1.-.4*o*st*exp(-max(m-.5,0.)/1.3)*step(0.,m);put(col,ov,wdn>.5?FW*.55:PAP*.95,fl(m-.6)*o*st);put(col,ov,kc,fl(m+.2)*o*st);}}
  col+=(C*.42+.06)*D.z*exp(-dp*dp/420.)*exp(-A*8.);}
 if(is(6.)){float g1=fl(shape(p+o1*.9)),g2=fl(shape(p+o2*.9)),g3=fl(shape(p+o3*.9));vec3 gh=(B*1.5*g1+C*g2+YEL*g3)*.62*mis*D.z*st*(.35+.65*scr(p+o2,1.31,gs,.62));add+=gh*step(0.,d);}
 if(is(7.)){ /* brawl: ink from the poster, gouges from the timber, and the wall gives way where they meet */
  float o=1.-smoothstep(1.35,1.8,A);vec2 a0=vec2(-side*H.x*.62,-H.y*.1);vec2 u=v-a0;float r=min(H.y*.72,20.)*D.y*(K>.5?.8:1.);float s=splat(u,r,1.1)+30.*step(A,.03);s-=tm*(bk.w-.4)*3.*step(d,0.);s+=air(d);
  float io=wear(v,1.-o)*st;col*=1.-.5*io*exp(-max(s,0.)/1.4);put(col,ov,wet(u,s),fl(s)*io);
  if(A>.09)gou(col,(v-vec2(side*H.x*(K>.5?.34:.52),0.))*vec2(side,1.),4.,A-.09,1.-o,tm,D.y*(K>.5?.72:.95),st,D.z*.8);
  if(A>.22){float an=atan(v.y,v.x),ph=an/(2.*PI)*11.+13.+.62*sin(an*2.+S)+.40*sin(an*3.+S*2.7),i=mod(floor(ph),11.),f=1.-abs(fract(ph)-.5)*2.;float gr=ez((A-.22)/.05)*(1.-ss((A-.95)/.6,4.,S));float R0=min(H.y*.92,25.)*D.y*gr;float sp=R0*mix(.34+.26*h1(vec2(i,S+2.)),.46+.95*pow(h1(vec2(i,S)),1.6),pow(f,1.7));
   float hs=sp-length(v*vec2(K>.5?1.:.78,1.))+(ns(v*.36+S)-.5)*5.+(ns(v*1.1)-.5)*1.6;if(gr>.05){float dep=clamp(hs/9.,0.,1.);vec4 b2=bark(v.yx*1.1+9.);vec3 un=b2.rgb*(1.15-.75*dep);float cr=abs(fract(ph*.5+(ns(v*.3)-.5)*.35)-.5)*length(v)*1.1;un=mix(un,vec3(.03,.015,.01),fl(cr-.75*(1.-dep*.3))*.9);un=mix(un,FW*.85,.55*fl(abs(cr-1.4)-.45)*step(.4,ns(v*.4+3.)));un+=C*D.z*.55*exp(-(A-.22)*9.)*dep;col=rip(col,un,hs,v,ph*5.,.62,.7,S+2.);}}
  float lb=bx(p,K>.5?vec2(12.,10.):vec2(H.x-9.,10.),4.)+(ns(p*vec2(.22,.5)+S)-.5)*3.+.5; /* the label's own ground: no pale ink in here */
  float lp=atan(p.y*1.6,p.x)*9.+ns(vec2(floor(A*13.),1.))*9.,li=floor(lp),le=length(p/H);float sl=smoothstep(.0,.10,(le-(.72+.3*h1(vec2(li,S+floor(A*13.)))))*.5-abs(fract(lp)-.5)*.35+.06*E2);col=mix(col,mix(FW*.72,vec3(.05,.025,.02),1.-tm),sl*env(A,.18,.42,.62)*min(E2,1.2)*.85*step(.5,h1(vec2(li,3.))+.18*E2)*st*smoothstep(-1.,2.,lb));
  float ft=smoothstep(.19,.225,A)*(1.-smoothstep(.24,.40,A))*st;if(ft>0.&&E1>0.){ /* the bang: a hard printed star, gone in a tenth of a second */
   float ph=atan(v.y,v.x)/(2.*PI)*13.+13.+.4*sin(atan(v.y,v.x)*2.+S),i=mod(floor(ph),13.),f=1.-abs(fract(ph)-.5)*2.;float R0=mix(H.y,min(H.x,H.y*1.7),.6)*(.45+.55*E1)*ft*D.y,le2=length(v*vec2(K>.5?1.:.72,1.));
   float q1=le2-R0*mix(.50,.85+.55*h1(vec2(i,S+6.)),f*f),q2=le2-R0*mix(.36,.62+.40*h1(vec2(i,S+6.)),f*f);float ex=K>.5?15.:H.x-1.,mb=(length(v*vec2(1.,ex/15.))-ex*(.80+.34*f))*mix(15./ex,1.,.25)+(ns(v*.4+S)-.5)*2.;mb=max(mb,abs(v.x)-ex)+14.*(1.-smoothstep(.2,.6,ft));q1=min(q1,mb);col=mix(col,vec3(.06,.02,.04),fl(q1-1.1));col=mix(col,mix(YEL,PAP,.45*min(D.z,1.5)),fl(q1));col=mix(col,C*.92,fl(max(min(min(q2,mb),lb),q1)));}}
 if(is(8.)){for(int i=0;i<7;i++){vec2 r=h2(vec2(float(i),S+41.));float t=A-.05-.13*r.x*5.;if(t<0.||t>.55)continue;vec2 k=vec2(tx*.6+(r.y-.5)*24.-side*20.*t*(1.+r.x),(r.x-.5)*H.y*1.6-34.*t+130.*t*t);vec2 b=rot(t*11.*(r.y-.4)+r.x*6.)*(p-k);float m=fl(max(abs(b.x)-2.6*(.5+r.x)-b.y*.6,abs(b.y)-1.6))*st*smoothstep(.55,.4,t);vec3 kc=r.y<.5?PAP:r.x<.5?FW:B*1.4;col=mix(col,kc,m);if(d>0.)add+=kc*m*.9;}}
 if(is(9.)){ /* the block is inked, the sheet slaps down, lifts in jerks and brings the print away, back to front */
  float sc=1./E2,ld=clamp(E1,0.,2.);float ov=(D.y-.5)*13.,rl=far-(far+ov+4.)*ez(A/.30);float ink=smoothstep(rl-1.,rl+1.,fr)*(A<.36?smoothstep(-.4,.4,te+ov):tm*(fr>fd?mix(.5,.12,smoothstep(1.,1.6,A)):0.));float pt=wb(v,sc);
  vec3 ci=C*(.70+.25*ns(v*.5));if(ink>0.){col=mix(col,col*.55,(1.-pt)*ink*st);col=mix(col,ci,pt*ink*min(ld,1.)*st*wk);col+=D.z*.30*pt*ink*ns(v*vec2(.2,1.2)+3.)*step(A,.36);}
  if(A<.34){float rw=2.6*sqrt(D.y),rb=abs(fr-rl)-rw;col*=1.-.5*exp(-max(rb,0.)/2.);col=mix(col,C*(.95-.5*pow(abs(fr-rl)/rw,2.))*(.8+.3*ns(vec2(al*.8,A*60.))),fl(rb)*st*.96);}
  if(A>.36&&A<.62){float pr=wb(v,sc)*smoothstep(.4,.6,A)*step(0.,fr);col*=1.-.42*pr*st;col=mix(col,C*.62,pr*.35*ld*st);}
  if(A>=.62&&wk>0.){float t=fr-fd;
   if(t<0.){col=mix(col,poster(v,o1,o2,o3,gs,0.)*(1.-.3*wb(v,sc)*st),step(0.,fr));vec2 bp=v-2.*t*fn;if(K>2.5)bp=v+rot(-spin)*vec2(1.,.4)*(-2.*t*.928*side);
    float Le=far*(.4+.6*D.y)*(1.-ss((A-1.45)/.5,4.,S+3.));float e=(fd-t)-Le+(ns(vec2(al*.25,S))-.5)*5.+(ns(vec2(al*1.1,S))-.5)*2.;vec3 kr=mix(vec3(.50,.39,.28),B,.38)*(.78+.3*ns(v*vec2(1.3,1.)));kr*=1.-.45*exp(t/3.);kr+=.10*bell(t+4.,2.);float pb=wb(bp,sc)*smoothstep(1.22-.62*min(ld,1.)-.12*ld,1.32-.62*min(ld,1.)-.12*ld,ns(v*1.9)*.5+.5);kr=mix(kr,C*(.80+.2*ns(v*.6)),pb*min(ld,1.)*st);kr+=D.z*.10*pb*ns(v*.7);
    float fo=step(.5,Le);col*=1.-.5*fo*exp(-max(e,0.)/3.)*st;col=mix(col,rip(kr,col,e,v,al+30.,.8,.4,S+6.),fo*st);}
   else col*=1.-.5*exp(-t/2.5)*step(.1,fd)*st;}}
 if(is(10.)){ /* bad bandage */
  float o=1.-smoothstep(1.75,2.1,A),sn=.82;vec2 c=vec2(K>.5?0.:clamp(P.x*.6,-H.x*.3,H.x*.3),K>2.5?-H.y*.66:0.);vec2 u=v-c;if(M>.5)u.x=-u.x;vec2 g=rot(.30)*u;float y=g.y/(H.y*1.25);
  float opn=ez(A/.07)*(1.-.55*ez((A-.24)/.1)*step(.24,A))+E2*.75*ss((A-sn)/.22,2.,S)*step(sn,A);opn*=1.-ss((A-1.4)/.35,3.,S);float w=min(H.y*.24,6.4)*D.y*opn*pow(max(1.-y*y,0.),.6)*(.6+.8*ns(vec2(g.y*.2,S+2.)));float gx=g.x-(ns(vec2(g.y*.16,S))-.5)*7.-(ns(vec2(g.y*.7,S))-.5)*2.;
  float s=w-abs(gx)+(ns(vec2(g.y*.9,sign(gx)*4.))-.5)*1.4;if(w>.25){vec3 un=mix(ba*.7,vec3(.05,.02,.015),tm)*(.4+.6*smoothstep(-w,w,gx));un+=C*D.z*.6*bell(gx-w*.2,w*.5+.1);col=mix(col,rip(col,un,s,v,g.y+sign(gx)*40.,.5,.7,S+4.),st);}
  float ta=A-.18;if(ta>0.){float sz=E1*D.y,k=1.+.9*exp(-ta*28.)-.07*exp(-pow((ta-.1)/.035,2.));vec2 hb=vec2(min(H.x*.62,31.),K>2.5?7.:K>.5?H.y*.54:min(H.y*.42,10.))*sz*k;float an=-.30+.10*smoothstep(sn,sn+.1,A)+.05*sin((A-sn)*30.)*exp(-max(A-sn,0.)*6.)*step(sn,A);vec2 b=rot(an)*(u-vec2(0.,1.));
   float lf=ss((A-sn)/.2,3.,S+1.)*step(sn,A)*(.34+.07*sin(A*17.)*exp(-(A-sn)*2.))*min(E2,1.5)+smoothstep(1.5,2.05,A)*2.3;vec2 n=normalize(vec2(.88,-.48));float f=dot(hb,abs(n))*(1.02-lf),t=dot(b,n)-f;float ed=(ns(vec2(b.y*1.4,sign(b.x)*5.))-.5)*1.6*step(hb.x-3.,abs(b.x));float bd=bx(b,hb,1.5)+ed;
   if(t<0.){col*=1.-.5*st*exp(-max(bx(b-vec2(.8,1.4),hb,1.5),0.)/2.);vec3 so=mix(YEL,C,.55),k1=mix(so,C*.62,scr(b,.5,4.2,clamp(.04+.5*(b.x/hb.x*.5+.5),0.,.5)));k1=mix(k1,B*.75,fl(abs(abs(b.y)-hb.y+2.4)-.45)*step(.3,ns(b*.8))*step(K,.5));k1*=.86+.2*ns(b*vec2(.5,2.4));k1*=1.-.28*bell(gx-2.,w+2.);k1+=.16*D.z*bell(b.y+hb.y*.55,1.6);k1=mix(PAP*.95,k1,fl(bd+1.2));k1*=1.-.4*exp(t/2.5)*step(.01,lf);col=mix(col,k1,fl(bd)*st);
    float b2=bx(b-2.*t*n,hb,1.5);if(lf>.01){col*=1.-.4*st*exp(-max(b2,0.)/2.);col=mix(col,PAP*vec3(.72,.66,.58)*(.75+.35*smoothstep(0.,-6.,t)),fl(b2)*st);}}
   for(int i=0;i<4;i++){float k0=float(i);vec2 h=h2(vec2(k0,S+17.));vec2 sgx=vec2(mod(k0,2.)<.5?-1.:1.,k0<1.5?-1.:1.);float on=step(.30+.07*k0,A)*o*st;vec2 a=sgx*hb*vec2(.80,.52)+(h-.5)*2.4;float an2=(h.x-.5)*1.3+.2;vec2 e=vec2(cos(an2),sin(an2))*(3.4+1.6*h.y);
    if(i==1){float t2=A-sn;if(t2>0.){a+=vec2(40.*t2,-60.*t2+190.*t2*t2);float r=t2*16.;e=rot(r)*e;on*=step(t2,.45);}}
    on*=step(A,1.52+.08*k0);if(i==1&&A>sn){float m=fl(sg(b,a-e,a)-.8)*on;col=mix(col,PAP,m);if(d>0.)add+=PAP*m;}else thr(col,b,a-e,a+e,.85,on,PAP);}}}

 col=rest(col);
 /* the label has to win: highlights are held down where it sits, whatever the effect does */
 float L=dot(col,vec3(.3,.59,.11)),lb=LB;if(is(7.))lb*=mix(1.,smoothstep(12.,6.,abs(p.y))*(K>.5?smoothstep(13.,7.,abs(p.x)):smoothstep(H.x*.75,H.x*.5,abs(p.x))),smoothstep(.19,.21,A)*(1.-smoothstep(.36,.42,A)));float dk=1.-lb*mix(.24,is(1.)||is(3.)||is(5.)||is(7.)?.18:.08,A<0.?0.:aw);col*=dk;L*=dk;float lim=.33+(is(0.)||is(2.)||is(6.)||is(8.)?.05*aw:0.)+(is(9.)?-.08:is(4.)?.40:is(10.)?.08:0.)*env(A,.1,1.5,2.);if(L>lim){float k=mix(1.,(lim+(L-lim)*.18)/L,lb);col*=k*mix(vec3(1.18,.94,.9),vec3(1.),k);}
 if(K>2.5){float r=length(p)-H.x*.46-(ns(p*.35+S)-.5)*2.4;col*=1.-.45*exp(-max(r-1.,0.)/2.5);col=mix(col,PAP*(.80+.18*ns(p*1.5)),fl(r-.5-1.5*ns(p*.45+4.)));col=mix(col,vec3(.075,.045,.035)*(.6+.8*ns(p*vec2(.12,1.8))),fl(r));}
 col*=1.+V*.18;col+=C*V*.05;add+=C*V*exp(-abs(d+.5)/1.4)*.18*D.z*(.4+.6*ns(p*.4+S));
 gl_FragColor=over(done(col,add,d),ov,d);}`;
