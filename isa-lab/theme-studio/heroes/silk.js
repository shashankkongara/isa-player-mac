/* ---------- SILKSTRIDER: near-black lacquer strung with living silk and dew ----------
   Order matters: 1 find the drop this pixel is in, 2 bend the pixel's position through it, 3 draw everything at the bent
   position (so a drop shows an upside-down, squeezed copy of whatever is behind it, for free), 4 shade the drop itself. */
SH.silk = `
#define SK vec3(.93,.92,1.)
vec4 DR;float CA,GL;            /* the drop in front: place inside it, radius, cover | light under drops | light of woken drops */
float WS;                       /* which gap of the web we are in */
void put(vec2 v,float r,float o){r=max(r,.01);float l=length(v),c=clamp((r-l)*X+.5,0.,1.)*min(o*r*X,1.)*step(.02,o);if(c>DR.w)DR=vec4(v/r,r,c);CA+=o*bell(length(v-vec2(.3,1.25)*r),r*.6)*min(r*.5,1.);}
/* a line of half width w across which d is measured: never under one pixel wide, dimmed instead */
float th(float d,float w){float h=max(w,.55/X);return clamp((h-abs(d))*X+.5,0.,1.)*w/h;}
/* the drop: rim dark, light from above gathered at the bottom, one hard highlight, one soft return */
void wet(inout vec3 col,inout vec3 add){
 vec2 n=DR.xy;float l=length(n);vec3 s=(col+add)*1.25+C*.05;s*=1.-.8*smoothstep(.55,1.,l);
 s+=mix(C,vec3(1.),.2)*(.4+.6*(A>=0.?D.z:1.))*(.72*smoothstep(-.15,.95,n.y)*(1.-smoothstep(.72,1.02,l)));
 s+=vec3(1.)*(1.5*smoothstep(.3,.12,length(n+vec2(.34,.42)))+.35*smoothstep(.2,.05,length(n-vec2(.3,.5))));
 col=mix(col,s,DR.w);add*=1.-DR.w;}
/* ---- the resting strands: hung low so they pass under the words ---- */
float st(float i,float u){
 float a=mix(-.85,.35,h1(vec2(i,S)))*H.y,b=mix(-.85,.35,h1(vec2(S,i+4.)))*H.y,m=(i<2.5?mix(.46,.84,h1(vec2(i+2.,S*1.7))):mix(-.75,.8,h1(vec2(i+9.,S*1.3))))*H.y;
 float tt=is(1.)?1.-.72*exp(-A*1.7):1.;return mix(a,b,u)*mix(.45,1.,tt)+(1.-tt)*.6*(m-.1*H.y)+tt*4.*u*(1.-u)*(m-.5*(a+b))+sin(clamp(u,0.,1.)*PI)*(.5*G.x*sin(T*.8+i*2.+S)+V*.8*sin(T*8.+i*1.9)*sin(u*9.+i));}
float tri(float x,float k){x=mod(x+1.,2.)-1.;float a=abs(x);return sign(x)*min(a/k,(1.-a)/(1.-k));}
float pk(){return clamp(P.x/(2.*H.x)+.5,.16,.84);}
/* the swinging bead: its angle, a lazy first reach and a quicker return; where it is now */
vec3 SB;float mx4;
float ang(float t){t=max(t-.05,0.);float q=t*4.4*E.x;return -cos(q+.28*sin(q))*mx4*exp(-t*.45)*(M>.5?-1.:1.);}
/* what the press does to a strand's height */
float mv(float i,float u){
 if(is(1.)){float cy=3.6*E.y*(1.+.13*i),k=pk()+(mod(i,2.)-.5)*.12,c=2.*A*cy;return 19.*D.y*min(1.,H.y/26.)*mix(.8,1.,D.x)*(mod(i,2.)<1.?1.:-.8)*pow(.71,A*4.*(1.+.12*i))*.5*(tri(u-c,k)+tri(u+c,k));}
 if(is(8.)){float x=abs(u-pk())*2.*H.x-A*(26.+H.x*.5)*E.x;return 3.4*D.y*D.x*min(1.,H.x/50.)*bell(x,13.)*sin(x*.3+i)*exp(-A*1.1)*smoothstep(0.,.1,u)*smoothstep(1.,.9,u);}
 if(is(4.)){float x=u*2.*H.x-H.x-SB.x,q=(SB.x+H.x)/(2.*H.x),dy=st(i,q)-SB.y;return 5.*SB.z*sign(dy)*bell(x,9.)*smoothstep(8.,1.,abs(dy));}
 return 0.;}
/* where the icon and the words sit: 1 inside, 0 outside */
float lbl(vec2 v){return smoothstep(2.,-1.5,bx(v,K<.5?vec2(H.x*.9,12.):vec2(min(H.x*.6,13.)),3.));}
/* ---- a web: c from the hub, n lines, gp between turns. Gives distance to a line, to a turn, and the turn's radius ---- */
vec3 web(vec2 c,float n,float gp,float s){
 float r=length(c),a=atan(c.y,c.x)/(2.*PI)*n+n,lo=-1e3,hi=1e3;
 for(int k=-1;k<3;k++){float i=floor(a)+float(k),g=i+.62*(h1(vec2(mod(i,n),s))-.5);if(g<=a&&g>lo){lo=g;WS=mod(i,n);}if(g>a)hi=min(hi,g);}
 float q=2.*PI/n,w=(hi-lo)*q*.5,m=(a-lo)*q-w;              /* turns are straight between two lines, slack by a hair */
 float rr=r*cos(m)/cos(min(w,1.3))*(1.+.035*(1.-m*m/(w*w)));
 rr+=gp*.3*sin(WS*2.4+s)*(1.-m*m/(w*w))*.3-gp*(WS+(a-lo)/(hi-lo))/n;
 return vec3(min(abs(sin((a-lo)*q)),abs(sin((hi-a)*q)))*r,mod(rr,gp)-gp*.5,rr);}
/* ---- the face: lacquer over a dark weave, or silk wound on a spool ---- */
vec3 face(vec2 v,float d,vec2 bend){
 vec2 e=vec2(.5,0.);vec2 n=normalize(vec2(shape(v+e)-shape(v-e),shape(v+e.yx)-shape(v-e.yx))+.0001);float dv=shape(v);
 vec2 L=normalize(vec2(clamp((600.-O.x)*.0011,-.55,.55)+V*.25,-1.));
 vec3 c=B*(.46+.48*smoothstep(-.3,1.1,v.y/H.y));
 float fine=smoothstep(.9,1.7,X),ws=X<1.5?.5:1.;vec2 w=v*2.094*ws;
 float ov=sin(w.x*.5+PI*.5*mod(floor(v.y*ws/1.5),4.)),wv=(.5+.5*ov)*(.55+.45*cos(w.y*2.));
 float sh=bell(dot(v,vec2(.8,.6))-H.x*.55*sin(T*.16+S*1.7)-V*6.,H.x*.45+7.);
 c+=(B*.9+C*.05)*(wv-.35)*G.y*(.085+.45*sh*(.5+.5*G.x)+.22*V);
 if(K>2.5){ /* play: fine silk wound on a spool, lit like brushed metal */
  float k=is(F)?exp(-A*1.6)*smoothstep(0.,.08,A):0.,r=length(v),a=atan(v.y,v.x),sp=T*.35*W+A*step(0.,A)*k*5.,hub=H.x*.45;
  float la=ns(vec2(r*.55,S)),co=.5+.5*sin(r*3.3+a*2.+sp*2.),cr=.5+.5*sin(a*46.+r*1.3-sp*9.)*fine;
  float g=pow(abs(cos(a+1.05+.35*la+.12*sin(sp))),34.),g2=pow(abs(cos(a+.72+.5*la)),7.);
  vec3 s=mix(B*.5,SK*.16,.6)*(.45+.55*co)*(.7+.6*la)+(SK*g*.75*G.z+mix(C,SK,.25)*g2*.26)*(.35+.65*co)*(.6+.55*cr*G.y);
  s*=1.+k*.9;s*=smoothstep(hub-.4,hub+2.5,r);s*=1.-.6*smoothstep(H.x-8.,H.x-5.,r);
  c=mix(mix(c*.55,s,smoothstep(hub-.6,hub+.4,r)),c,smoothstep(H.x-5.4,H.x-4.6,r));
  float ar=pow(.5+.5*cos(a+2.2-sp*.25),5.);c+=mix(C,SK,.4)*th(r-hub+.2,.45)*(.12+ar*(.7+k)*D.z);}
 /* one narrow reflection, hard on its upper side */
 float y=dv+4.6+bend.y*1.6;float f=smoothstep(-1.9,-.1,y)*smoothstep(.75,.15,y)*pow(max(dot(n,L),0.),K>1.5?7.:3.);
 if(K<1.5)f*=bell(v.x-L.x*H.x*.8-bend.x*4.,H.x*.52);
 c+=mix(SK,B*2.,.25)*f*.58*G.z;
 if(K<2.5)c+=(B*.46+SK*.035)*smoothstep(-.05,-1.,v.y/H.y+.16*(v.x-bend.x*6.)/H.x+.05*sin(v.x*.07+S))*smoothstep(-1.5,-5.,dv)*G.z;   /* the room, broad and soft in the lacquer */
 c+=(SK*.16+B*.4)*bell(dv+.5,.55)*pow(max(dot(n,L),0.),2.)*G.z+B*.5*bell(dv+.6,.8)*max(-dot(n,L),0.);
 return c;}
void main(){
 float d=shape(p);vec3 add=vec3(0.),col;float ha=X;DR=vec4(0.);CA=GL=0.;
 if(K>3.5){ /* ---- rail: one taut silk line in a lacquer groove, beaded with dew ---- */
  float x=p.x+H.x,at=Q.x,dk=x-at,t=Q.z,w=t>=0.?exp(-t*2.2)*D.x:0.,un=clamp((x-at)/max(2.*H.x-at,1.),0.,1.);
  float back=bx(p,vec2(H.x,5.),5.),gp=17.,id=floor(x/gp),h=h1(vec2(id,S)),cx=(id+.25+.5*h)*gp,o=cx<at-9.?1.:0.;
  float rb=(h1(vec2(id+3.,S))<.38?0.:.8+1.7*h1(vec2(S,id)))*o;
  if(F>.5&&F<1.5){float t0=abs(cx-at)/420.;float b=t>=0.?smoothstep(t0,t0+.13,t)*exp(-max(t-t0,0.)*.9):0.;rb=max(rb,o*.8)+o*(b*D.x+Q.w*exp(-abs(cx-at)/80.))*2.7*D.y;GL+=b*o*bell(length(vec2(x-cx,p.y)),4.2);}
  float am=(F<.5?6.:1.6)*D.y,ad=abs(dk),s0=1.;vec2 yy;
  for(int i=0;i<2;i++){float xx=i==0?x:x+.7,a=abs(xx-at);float k=t>=0.?a-t*430.:0.,l=(26.+t*60.)*D.y;
   float kink=max(1.-abs(k)/l,0.),sw=sin(xx*.045)*sin(t*30.);
   float yv=w*am*(-kink*(F<.5?1.:.4)+.55*sw*step(k,0.)*exp(-a/(190.*D.y)))*smoothstep(0.,8.,a);
   float ds=clamp((xx-at)/max(2.*H.x-at,1.),0.,1.);float sag=xx<at?0.:4.*ds*(1.-ds)*2.6;yv+=sag*(1.-min(w,1.));if(i==0)yy.x=yv;else yy.y=yv;}
  put(vec2(x-cx,p.y-yy.x-rb*.3),rb,o);float dd=length(vec2(dk,p.y))-8.5;put(vec2(dk,p.y),8.5+Q.w*1.5,1.);
  vec2 v=vec2(x,p.y);if(DR.w>.5)v-=DR.xy*DR.z*(1.7+.9*dot(DR.xy,DR.xy));
  float sl=(yy.y-yy.x)/.7,dy=(v.y-(DR.w>.5?0.:yy.x))/sqrt(1.+sl*sl),on=DR.w>.5&&abs(dk)<9.5?smoothstep(8.,-8.,v.x-at):step(v.x,at),ry=smoothstep(.6,-.6,back);
  col=B*(.16+.16*smoothstep(-5.,5.,p.y));col+=B*1.5*bell(back+.7,.6)*(.15+.6*step(0.,p.y)*ns(vec2(x*.02,S)))+SK*.10*smoothstep(-1.4,-.4,-abs(p.y+3.1))*bell(fract(x/520.+.1)-.5,.22)*G.z;
  col*=1.-.55*bell(dy-1.3,1.2)*(1.-on);
  float gl=pow(ns(vec2(v.x*.028-T*.10,S)),5.)*3.,fb=.9+.1*sin(v.x*2.1+dy*3.)*smoothstep(1.,2.,ha);
  add+=mix(SK,mix(SK,C,.7),ns(vec2(v.x*.02,S+4.)))*th(dy,mix(.62,.95,on))*mix(.74+.2*ns(vec2(v.x*.05,S+9.)),.55*fb+gl,on)*ry;
  add+=C*bell(dy,2.6)*on*(.05+.22*gl)*D.z*ry+SK*th(dy,.6)*w*bell(ad-t*430.,16.)*1.5*ry;
 if(F>1.5&&t>=0.){ /* net: a hammock of threads tied to the line at uneven points either side; it gives under the drop, then lets go */
   float sd=dk<0.?-1.:1.,y=p.y-yy.x,Ln=(dk<0.?(y<0.?33.:56.):(y<0.?82.:47.))*D.y,q=ad/Ln,go=ez(t/.32),off=smoothstep(1.,1.75,t),sp=1.+.22*sin(t*21.)*exp(-t*4.5),mx=smoothstep(-9.,9.,dk);
   float hu=mix(12.5,9.5,mx),hd=mix(8.,12.5,mx),h=(y<0.?hu:hd)*sp*min(D.y,1.15),pr=pow(max(1.-q,0.),1.55)*h+.02,e=y/pr,in_=step(q,go)*step(q,.995),dk_=1.-off;
   float fr=th((abs(e)-1.)*pr,.44),s1=th((abs(e)-(y<0.?.46:.60))*pr,.32)*.7;
   float wq=pow(max(ad-5.,0.)+1.7*(1.-e*e)*sign(1.-q),.72)*.62+(dk<0.?.3:0.),ri=floor(wq),hh=h1(vec2(ri+sd*20.,S)),dw=max(.45*pow(max(ad-4.,1.),-.28),.05),ru=th((fract(wq)-.3-.4*hh)/dw,.34)*step(abs(e),1.)*step(.12,hh+.1*sd)*step(q*1.05,ez((t-.10)/.36));
   ru*=step(off*1.1,h1(vec2(ri*3.+sd,S+4.))+.03);
   vec2 b=vec2(dk,y);float gy=th(sg(b,vec2(-4.,-hu*.95),vec2(-Ln*.42,0.)),.34)*step(dk,0.)+th(sg(b,vec2(5.,hd*.95),vec2(Ln*.36,0.)),.34)*step(0.,dk)+th(sg(b,vec2(6.,-hu*.8),vec2(Ln*.62,0.)),.3)*step(0.,dk)*.8;gy*=step(q,go);
   float kn=bell(ad-Ln*.985,1.5)+(dk<0.?bell(ad-Ln*.42,1.2):bell(ad-Ln*.36,1.2)+bell(ad-Ln*.62,1.2));kn*=bell(y,1.5)*in_;
   float la=.55+.6*ns(vec2(dk*.09-t*2.,S+y*.1));vec3 nt=SK*(fr*1.05+s1+ru*.8+gy*.8)*la*in_+(SK*.9+C*.5)*kn;
   col*=1.-.35*dk_*in_*step(abs(e),1.);add+=(nt+C*.10*D.z*step(abs(e),1.)*in_*(1.-q))*step(8.6,length(vec2(dk,p.y)))*dk_*min(D.x,1.5);}
  if(DR.w>0.)wet(col,add);
  float kb=max(dd,0.);add+=C*exp(-kb/3.)*step(0.,dd)*(.10+.3*Q.w+w*.45)*D.z+C*GL*.5*D.z+C*CA*.10*(1.-DR.w)*step(back,0.);
  gl_FragColor=done(col,add,min(back,dd));return;}
 /* ---- 1 the drops ---- */
 vec2 sb=vec2(0.);float so=0.;vec2 an=vec2(0.,-H.y-(K>.5?16.:130.));float L4=H.y*.69-an.y;SB=vec3(0.);
 mx4=asin(clamp((H.x-7.)/L4,0.,.96))*clamp(.55+.45*D.y,0.,1.12);
 if(is(4.)){so=1.-smoothstep(1.45,1.9,A);float a=ang(A);sb=an+L4*vec2(sin(a),cos(a));SB=vec3(sb,so);}
 float base=K>2.5?0.:K>.5?2.:3.,ex=is(1.)?floor(E.x+.5):is(8.)?2.:is(9.)?3.:0.;if(K>2.5&&(is(1.)||is(8.)||is(9.)))ex+=2.;
 float lsp=(H.x*3.4+70.)*E.x,film=0.,brk=0.,mg=0.;
 if(is(9.)){film=smoothstep(-.03,.4,A)*(1.-smoothstep(1.9,2.4,A));brk=smoothstep(.32,.85,A);}
 float inn=ez(A/.12)*(1.-smoothstep(1.25,1.65,A));if(is(9.))inn=smoothstep(0.,.3,A)*(1.-smoothstep(1.95,2.4,A));
 for(int j=0;j<6;j++){float i=float(j);if(i>=base+ex)break;float pr=i<base?1.:inn;
  if(is(9.)){ /* a wet thread breaks into beads 4.7 radii apart, then neighbours pull together */
   float la=8.6*D.y,ph=h1(vec2(i,S+2.))*la,pair=floor((p.x+H.x+ph)/(la*2.));
   for(int k=0;k<2;k++){float sd=k==0?-1.:1.,hh=h1(vec2(pair,i+S)),jx=(h1(vec2(pair*2.+float(k),i+S+5.))-.5)*.34;
    float m=smoothstep(.85+hh*.35,1.05+hh*.35,.45+(A-.45)*min(E.y,1.5))*step(.01,E.y)*step(hh,.45+.4*E.y);
    float bxx=(pair+.5+(1.-m)*(sd*.25+jx*.5))*la*2.-H.x-ph;
    float r=la/4.7*(.72+.5*h1(vec2(pair+float(k)*7.,i)))*brk*film*(1.+m*(.34+.3*E.y))*(.45+.55*E.x);
    float y=st(i,(bxx+H.x)/(2.*H.x));r*=1.-.45*lbl(vec2(bxx,y));put(p-vec2(bxx,y+r*.3),r,pr*step(shape(vec2(bxx,y)),-r-.6));}
   if(i>=base)continue;}
  float gp=20.,id=floor((p.x+H.x)/gp),h=h1(vec2(id,i+S)),bxx=(id+.22+.56*h)*gp-H.x,u=(bxx+H.x)/(2.*H.x),z=h1(vec2(id+3.,i+S*1.3));
  float r=(z<.35?0.:.6+1.75*(z-.35)/.65*(.5+.5*h))*min(G.x*2.,1.),o=1.,wk=0.,y=st(i,u)+mv(i,u);
  if(is(1.)){float t=A-.03-.14*h;if(t>0.){float a=smoothstep(1.3,1.6,A);y=mix(y-(34.+40.*h)*t+150.*t*t,st(i,u),step(.7,t));bxx+=(z-.5)*26.*min(t,.5);o=t<.7?1.:a;}r=max(r*1.25,.9);}
  if(is(8.)){float t=A-abs(bxx-P.x)/lsp;wk=step(0.,t)*smoothstep(0.,.05,t)*exp(-max(t,0.)*1.5);r=max(r,.7*wk)*(1.+.12*sin(t*30.)*wk)+wk*1.7*E.y*D.y*(.6+.6*z);r=min(r,4.4);}
  if(is(9.))r*=1.-smoothstep(0.,.3,A)*(1.-smoothstep(2.05,2.4,A));   /* resting dew joins the mist, then returns */
  put(p-vec2(bxx,y+r*.35),r,o*pr*step(shape(vec2(bxx,y)),-r*.8-1.));
  GL+=.7*wk*bell(length(p-vec2(bxx,y)),r*.7+1.)*step(.01,r)*pr*D.x;
  float tk=pow(.5+.5*sin(T*.9+id*3.+i*1.7+S),20.);add+=vec3(1.)*bell(length(p-vec2(bxx-r*.34,y-r*.1)),1.1)*tk*.7*G.x*step(.6,r)*step(d,-2.)*(is(1.)?0.:1.);}
 if(is(3.)){ /* dewfall: swell, let go, run in stops and starts */
  float dn=1.-smoothstep(1.75,2.2,A);
  for(int l=0;l<3;l++){float g=l==0?15.:l==1?10.5:7.,fl_=float(l),id=floor(p.x/g+.37*fl_),h=h1(vec2(id,S+fl_*7.)),t=A-h*.12+.08;if(t<0.||h1(vec2(id+9.,S+fl_))>.12+.6*E.x)continue;
   float hold=.16+.42*h1(vec2(id+2.,S+fl_)),f=max(t-hold,0.)*E.y,gx=(id+.5-.37*fl_+(h1(vec2(id,fl_))-.5)*.35)*g,y0=(h1(vec2(id+5.,S+fl_))*1.25-.85)*H.y;
   float yb=y0+f*f*52.+4.5*sin(f*9.)*min(f*2.,1.)*.5,r=ez(t/hold*1.3)*(l==0?4.9:l==1?3.4:2.1)*(.75+.4*h)*D.y*(.6+.4*D.x);vec2 b=p-vec2(gx+sin(yb*.13+h*6.)*1.2,yb);b.y*=b.y<0.?mix(1.,.62,min(f*2.5,1.)):1.;
   put(b,r,dn);float ty=p.y;
   if(f>0.&&ty<yb&&ty>y0){float tx=p.x-gx-sin(ty*.13+h*6.)*1.2;float hu=clamp((ty-y0)/max(yb-y0,.1),0.,1.);float wt=r*(.12+.38*hu);float in_=.65*hu*smoothstep(wt+.3,wt-.6,abs(tx))*dn;col=vec3(0.);GL+=(.34*hu*th(tx-wt,.35)+.25*bell(length(b),r*1.15+1.))*dn*D.x;film=max(film,in_);
    float bi=floor(ty/5.5),bh=h1(vec2(bi,id+fl_));if(bh>.45)put(vec2(tx,ty-(bi+.5)*5.5),r*.34*bh,dn*step((bi+.5)*5.5,yb-r*1.4)*step(y0,(bi+.5)*5.5));}}}
 if(is(4.))put(p-sb,3.7*so*(.7+.3*D.x),1.);
 if(K>2.5){for(int i=0;i<4;i++){float f=float(i),b=f*1.72+.8*h1(vec2(f,S))+T*.05*W+(is(F)?(1.-exp(-A*2.))*1.2:0.);put(p-vec2(cos(b),sin(b))*(H.x-3.6),1.1+1.3*h1(vec2(f,3.)),1.);}}
 if(is(9.)&&DR.w>0.){float k=lbl(p-DR.xy*DR.z);DR.w*=1.-.7*k;CA*=1.-.7*lbl(p);}   /* beads behind the words step back */
 /* ---- 2 look through the drop ---- */
 vec2 v=p,bend=vec2(0.);if(DR.w>.5)v=p-DR.xy*DR.z*(1.8+1.1*dot(DR.xy,DR.xy));
 float mir=M>.5?-1.:1.,cen=smoothstep(.15,.95,length(v/H)),u=clamp((v.x+H.x)/(2.*H.x),0.,1.);
 float rip=0.,act=0.;
 if(is(6.)){ /* tremor: a height field, with its echo off the rim */
  vec2 g=v-P;float r=length(g)+7.*(ns(v*.05+S)-.5),sp=(34.+H.x*.95)*E.y,wl=(8.5+H.x*.03)*D.y;
  for(int k=0;k<4;k++){if(float(k)>=E.x-.01)break;float t=A-float(k)*.36;if(t<0.)break;float dc=exp(-t*.6)*1.3*(1.-.24*float(k)),x=r-t*sp,y=r-2.*d-t*sp;
   rip+=(sin(x*2.2/wl*1.4)*bell(x,wl*1.3)+.12*sin(y*2.2/wl*1.4)*bell(y,wl*1.5))*dc*smoothstep(0.,.06,t);act+=(bell(x,wl*1.15)+.25*bell(y,wl*1.2))*dc*smoothstep(0.,.06,t);}
  bend=g/(length(g)+2.)*rip*D.x;v+=bend*4.6*sqrt(D.y);}
 vec2 wv=v;col=face(v,d,bend);
 if(is(6.)){ /* nothing is drawn over the cloth: its own diagonal is pushed aside by the wave, and the folds catch the light */
  float ws=X<1.5?.5:1.,ph=(v.x+v.y)*1.047*ws,tw=.5+.5*sin(ph),lt=dot(bend,normalize(vec2(-.5,-.85))),cr=clamp(rip,0.,1.3)*min(D.x,1.4),up=min(act,1.2)*min(D.x,1.4);
  float ya=.72+.28*ns(vec2((v.x-v.y)*.10,(v.x+v.y)*.9)),sh=smoothstep(.12,1.,cr*.62+.5*max(lt,0.)),in_=step(d,-.5)*smoothstep(0.,-3.,d);
  col*=1.+.3*up*(tw-.45);col*=1.-.42*smoothstep(0.,.9,-rip*D.x);
  add+=(mix(B*2.2,mix(C,SK,.65),.25+.55*sh)*sh*(.52+.42*tw)*ya+mix(C,SK,.7)*pow(sh,3.)*.5*ya+C*up*.07*D.z+B*1.2*tw*up*.35)*in_*mix(.5,1.,cen);}
 if(is(3.))col+=(B*.5+C*.05)*film;
 if(is(5.)){ /* unravel: the face is wound in a few fat silk cords. They slip out by turns to either side and leave a dark gap, a frayed end and one loose thread */
  float n=floor(2.*H.y/12.+.5),rh=2.*H.y/n,r0=floor((v.y+H.y)/rh),in_=smoothstep(-.02,.10,A)*(1.-smoothstep(1.55,1.85,A));
  vec3 cd=B*(.20+.12*v.y/H.y+.05*sin(v.x*1.05)*sin(v.x*.13+S))+C*.012*D.z;float yl=0.,sd=0.;
  for(int k=-1;k<2;k++){float row=r0+float(k);if(row<0.||row>n-.5)continue;
   float h=h1(vec2(row,S)),g=h1(vec2(row+40.,S+3.)),w=fract(row*.618+.2+S*.37),s=(mod(row,2.)<1.?1.:-1.)*mir,t0=-.06+.16*w,t1=1.08+.24*h;
   float o=ez((A-t0)/(.34+.2*g))*(1.-smoothstep(t1,t1+.36,A)),sh=o*2.*H.x*min((.20+.42*w)*E.x*sqrt(D.y),1.1);
   float al=v.x-s*sh,ed=s*v.x+H.x-sh,rc=-H.y+(row+.5)*rh+o*E.y*.8*sin(al*.09+h*9.-A*6.)*exp(-max(ed,0.)/30.),hw=rh*(.5-.09*o)*(1.-.45*exp(-max(ed,0.)/3.5)*step(.01,o));
   float y=(v.y-rc)/hw,ff=ns(vec2(v.y*1.9+row*7.,S)),e=ed-5.*ff*o,on=clamp((hw-abs(v.y-rc))*X+.5,0.,1.)*smoothstep(-.5,.7,e+2.*step(o,.003));
   /* a twisted cord: round, lit from above, its plies running aslant */
   float ply=pow(abs(sin(al*.36+y*(1.15-.25*y*y)+h*6.)),.7),fi=ns(vec2(al*.12+row*5.,y*4.)),rd=sqrt(max(1.-y*y,0.)),hi=bell(y+.42,.34),sw=bell(al-H.x*(1.6*fract(A*.5+w)-.8),H.x*.35+5.),tip=bell(e-2.,6.)*o;
   vec3 c=mix(B*1.9,mix(SK,C,.35*g)*.42,.45)*(.12+1.05*rd)*(.34+.78*ply)*(.8+.3*fi)+mix(C,SK,.7)*hi*(.16+.34*sw*G.z+.5*tip)*(.15+.95*ply*ply)+SK*tip*.16*rd;
   cd*=1.-.6*(1.-on)*bell(v.y-rc-hw,2.2)*step(0.,e);cd=mix(cd,c,on);
   sd+=o*(bell(ed,13.)*bell(v.y-rc,rh*.55)*(1.-.75*on)+.5*bell(y+.5,.5)*on*bell(ed-4.,16.));   /* light the open end lets out */
   /* the loose thread it was drawn from */
   float bk=max(-ed,0.),Lt=(12.+16.*g)*o*min(E.y+.3,1.8),yy=rc+(.9+2.4*E.y*smoothstep(0.,14.,bk))*sin(bk*.30+h*9.-A*(5.+3.*g))*o,y2=.75*E.y*o;
   yl=max(yl,th((v.y-yy)/sqrt(1.+y2*y2),.5)*step(ed,1.5)*smoothstep(Lt,Lt-3.,bk)*step(.02,o));}
  cd*=mix(.72,1.,cen);col=mix(col,cd,in_*min(D.x,1.)*.97*smoothstep(-.4,-2.2,d));add+=C*sd*.24*D.z*in_*step(d,-.6);add+=mix(SK,C,.2)*yl*.75*(1.-.6*lbl(v))*min(D.x,1.5)*in_*step(d,-.6);}
 if(is(2.)){ /* cocoon: flat silk bands laid one over another */
  float Ln=H.x+H.y*.6+4.,ctr=mix(.58,1.,cen);
  for(int k=0;k<9;k++){float i=float(k),od=mod(i*4.+1.,9.),h=h1(vec2(i,S)),s=(mod(i,2.)<1.?1.:-1.)*mir,an_=(K>.5?.42:.2)+.26*h,t0=i*.032-.04;
   if(h1(vec2(i+3.,2.))>E.x*1.05)continue;
   float pg=ez((A-t0)/.34)*1.12,rl=smoothstep(1.12+(8.-i)*.03,1.5+(8.-i)*.035,A)*1.15;if(pg<=0.||rl>1.14)continue;
   vec2 dr=vec2(cos(an_),sin(an_)*s);float al=dot(v,dr)*s,ac=dot(v,vec2(-dr.y,dr.x))-(od/8.-.5)*2.05*H.y;
   float tip=-Ln+2.*Ln*pg-al,tail=al+Ln-2.*Ln*rl;float hw=(5.4+2.8*h)*sqrt(E.x)*D.y;
   ac+=.7*sin(al*.06+h*9.);ac*=1.-.16*(exp(-max(tip,0.)/7.)+exp(-max(tail,0.)/7.));   /* the loose end spreads a little */
   float f1=ns(vec2(ac*.9+i*13.,al*.05)),f2=ns(vec2(ac*2.1+i*5.,al*.04+4.)),fr=11.*f1*f1+5.*f2+1.4*abs(ac)/hw*3.;tip-=fr;tail-=fr*.9;   /* every fibre ends at its own length */
   float gap=smoothstep(-.12,.10,f2-.62*max(exp(-max(tip,0.)/5.),exp(-max(tail,0.)/5.)));hw+=.55*(ns(vec2(al*.35,i+sign(ac)*3.))-.5);float e=abs(ac)-hw,on=clamp(.5-e*X,0.,1.)*smoothstep(-.2,1.2,tip)*smoothstep(-.2,1.2,tail)*gap;
   col*=1.-.5*exp(-max(e-.0,0.)/1.6)*step(0.,tip)*step(0.,tail)*step(.5,hw);
   float fb=ns(vec2(al*.045+i*7.,ac*2.6*min(1.,.45*X+.1))),x0=al/Ln-(h-.5)*.9-.25*sin(A*1.3+i),rn=1.-pow(abs(ac)/(hw+.01),4.)*.45;
   vec3 c=mix(SK,C,clamp(E.y*.5,0.,1.)),b2=mix(B*1.5,c*.34,.45),si=b2*(.72+.45*fb)+mix(c,SK,.5)*.40*(.35+.65*D.z)*bell(x0,.13)*(.5+.7*fb)+c*.22*D.z*bell(x0-.24,.34)*(.6+.5*fb);
   col=mix(col,si*rn*ctr,on*min(.45+.5*D.x,.97));
   add+=mix(C,SK,.5)*on*bell(tip-1.,3.5)*(.10+.5*f2*f2)*D.z*step(d,-.5)*(1.-smoothstep(1.,1.12,pg));}}
 if(is(7.)){ /* loom: a shuttle lays one brocade band per pass */
  float n=floor(2.*H.y/6.+.5),rw=2.*H.y/n,r=floor((v.y+H.y)/rw),pr=A/.82*n*E.y,cur=floor(pr),f=fract(pr),s=(mod(r,2.)<1.?1.:-1.)*mir,x=(v.x*s+H.x)/(2.*H.x);
  float on=r<cur?1.:r==cur?smoothstep(f+.01,f-.01,x):0.,un=smoothstep(1.5+r*.035,1.62+r*.035,A);on*=(1.-un);
  float sz=17.*(.4+.6*D.y),aa=1./(sz*X);vec2 g=v/vec2(sz,sz*1.45)+vec2(.5,.12),ga=g-floor(g+.5),gb=g-.5-floor(g);   /* ogee cells, half dropped */
  vec2 gc=abs(ga.x)<.25+.25*cos(2.*PI*ga.y)?ga:gb;float hf=.25+.25*cos(2.*PI*gc.y),oe=hf-abs(gc.x);
  float lat=smoothstep(.052+aa,.052,oe),ly=clamp((gc.y+.27)/.54,0.,1.),lw=.23*sin(PI*pow(ly,1.35)),leaf=smoothstep(-aa,aa,lw-abs(gc.x))*smoothstep(.012,.012+aa*1.5,abs(gc.x)+.02*step(ly,.12)),vein=smoothstep(.3,.5,abs(fract(ly*4.5-abs(gc.x)*3.)-.5)*2.),pat=max(lat,leaf*(.45+.55*vein));
  float yn=.88+.12*cos(v.y*2.*PI/(rw/4.))*smoothstep(1.,1.6,X),sw=bell(v.x+v.y*.4-H.x*(2.2*fract(A*.55+.1)-1.),H.x*.3+6.),beat=r==cur-1.?1.-f:0.;
  vec3 mo=mix(C*.42,SK*.62,clamp(.12+.36*E.x,0.,.95))*(.52+.14*E.x+.8*D.z*sw*(.4+.4*E.x));
  col=mix(col,mix(B*.42+C*.025,mo,pat)*yn*mix(.7,1.,cen)*(1.+.8*beat),on*min(.4+.5*D.x,1.));
  float ry=v.y+H.y-(r+.5)*rw,xs=(x-f)*2.*H.x,live=step(r,cur)*step(cur,r)*step(cur,n-.5);
  float sp=1.8*(1.-xs*xs/64.);col=mix(col,B*.5+SK*.55*smoothstep(.8,-1.2,ry),live*step(abs(xs),8.)*clamp((sp-abs(ry))*X+.5,0.,1.));
  add+=(SK*th(ry,.45)*step(xs,-7.)*(.25+.75*exp((xs+7.)/40.))+(SK*bell(xs+1.,2.)*th(ry+.7,.4)+C*.4*D.z*exp(-abs(xs)/9.)*bell(ry,3.2)))*live*step(d,-.6)*D.x;}
 if(is(9.)){ /* mist: settles, then the beads drink it */
  float fg=fbm(v*vec2(.055,.085)+vec2(A*.35,S)),gr=.82+.36*h1(floor(v*2.));float hz=smoothstep(-.03,.3,A)*(1.-.88*smoothstep(.5,1.25,A));
  col+=mix(SK,C,.4)*hz*(.07+.32*smoothstep(.25,.8,fg))*gr*E.x*D.x*mix(.72,1.,cen);}
 /* ---- 3 silk on top of the face: the rim's loose filament, then the strands ---- */
 float n1=ns(p*.055+S),n2=ns(p*.032+S*3.+vec2(T*.06,0.)),gl=smoothstep(.60,.80,n2+V*.16),of=d+1.5+1.7*(n1-.5);
 float rg=0.;if(is(8.)){float t=abs(length(p-P)-A*lsp*.8);rg=bell(t,7.)*exp(-A*1.4)*1.6;}
 add+=mix(SK,C,.15+.8*n1)*th(of,.36)*(.10+.12*V+.80*gl+rg)*G.w*.9;
 add+=SK*th(d+1.2+7.*max(n1-.52,0.),.26)*smoothstep(.5,.6,n1)*(.16+.35*gl)*G.w;
 for(int j=0;j<6;j++){float i=float(j);if(i>=base+ex)break;float pr=i<base?1.:inn;if(is(2.))pr*=1.-.9*env(A,.3,1.2,1.7);if(is(7.))pr*=1.-.65*env(A,.4,1.4,1.8);if(is(5.))pr*=1.-.9*env(A,.2,1.4,1.8);
  float u2=u+.6/(2.*H.x),y0=st(i,u),y=y0+mv(i,u),y2=st(i,u2)+mv(i,u2),sl=(y2-y)/.6,ds=(v.y-y)/sqrt(1.+sl*sl);
  float gc=.5+.38*sin(T*.21+i*2.3+S+V*.6),k1=bell(u-gc,.055),k2=bell(u-gc-.09,.13),w=.36;
  float br=(.10+.62*k1)*mix(.35,1.,min(G.x,1.6))+.20*V+.25*V*k2;vec3 tn=mix(SK,C,.25+.65*ns(vec2(u*3.+i*5.,S)));
  vec3 lt=tn*br+C*k2*.34*G.x;
  if(is(1.)){float e=pow(.71,A*3.4);lt+=mix(tn,SK,.5)*(.75*e*(.55+.9*bell(sl-.12*sin(A*20.+i),.16)))*D.x;w=.36+.16*e;float ev=19.*D.y*min(1.,H.y/26.)*.5*pow(.71,A*4.)*min(u/pk(),(1.-u)/(1.-pk()));add+=mix(C,SK,.4)*smoothstep(ev,ev*.4,abs(v.y-y0))*.11*e*D.z*pr*step(d,-.8);add+=C*bell(ds,1.8)*e*.13*D.z*pr*step(d,-.8);}
  if(is(8.)){float dx=abs(v.x-P.x),hd=dx-A*lsp,wl=H.x+abs(P.x),bk=dx-(2.*wl-A*lsp);float q=(step(hd,0.)*exp(hd/12.)*.75+bell(hd,3.))*exp(-A*.5)+.55*step(0.,bk)*exp(-bk/9.)*step(wl/lsp,A)*exp(-A*.9);
   lt+=(SK*1.5*q+tn*.30*step(hd,0.)*exp(-A*1.3))*D.x*mix(.4,1.,cen);add+=C*bell(ds,1.7)*q*.34*D.z*pr*step(d,-.8);w=.36+.2*q;}
  if(is(9.)){float la=8.6*D.y,ph=h1(vec2(i,S+2.))*la;w=.34+film*.55*E.x*mix(1.,.5+.5*cos((v.x+H.x+ph)/la*2.*PI),min(brk*1.6,1.))*(1.-.75*brk);lt*=1.-.45*film*(1.-cen);lt+=mix(C,SK,.6)*.24*film*(1.-.5*brk);add+=C*bell(ds,2.6)*film*(.07+.09*brk)*D.z*mix(.5,1.,cen)*pr*step(d,-.8);}
  add+=lt*th(ds,w)*pr*step(d,-.8);}
 if(is(0.)){ /* snare: lines first, then the turns are laid from the outside in. The hub sits above the middle */
  float n=floor(E.x+.5),gp=6.6/E.y;vec2 hub=vec2(P.x*.9,mix(P.y,-H.y*.3,.75)),c=v-hub;float r=length(c);vec3 q=web(c,n,gp,S);float rm=length(H)+abs(P.x)*.6;
  float gow=ez(A/.2)*rm*1.05,lay=mix(rm,5.5,smoothstep(.1,.72,A)),tn=floor(q.z/gp),hs=h1(vec2(tn+WS*13.,S)),cut=smoothstep(1.2,1.75,A),kp=step(cut*1.05,h1(vec2(WS+tn*3.,S+2.))+.02);
  float a=atan(c.y,c.x),la=-.95+A*.9,f=exp(-r/(105.*D.y)),l1=pow(abs(cos(a-la)),14.),l2=pow(abs(cos(a-la-.28)),5.);
  float sp=th(q.x,.38)*step(r,gow)*step(1.4,r)*step(cut,.35+.65*h1(vec2(floor(r/7.),WS))),rs=th(q.y,.33)*step(lay,r)*step(6.2,r)*step(.07,hs)*kp;
  float ho=th(mod(r,1.7)-.85,.25)*step(r,4.6)*(1.-cut)*smoothstep(0.,.1,A);
  vec3 lt=SK*(sp*(.58+.35*bell(r-gow,16.)*3.)+rs*(.40+.95*l1)+ho*.45)+C*(rs*l2*.55+sp*.10);
  add+=lt*f*D.x*step(d,-.8)*mix(.72,1.,cen);col*=1.-.3*min(D.x,1.)*(1.-cut)*smoothstep(0.,.2,A);
  add+=(mix(C,SK,.5)*rs*bell(r-lay,5.)*.9+C*bell(r-gow,9.)*exp(-A*7.)*.35+C*bell(r,16.*D.y)*.10*(1.-cut))*D.z*step(d,-.5);}
 if(is(4.)){ /* swing line: the weight leads, the thread bellies out behind it and a loose end drags after */
  float vel=clamp((ang(A+.02)-ang(A-.02))*L4*25./(H.x*2.2+20.),-1.6,1.6),h0=-H.y-4.-an.y,tr=0.;vec2 pb=sb;
  for(int i=1;i<11;i++){float t=A-float(i)*.021*max(E.y,.01);if(t<0.)break;float a=ang(t);vec2 b=an+L4*vec2(sin(a),cos(a));float k=1.-float(i)/11.;tr=max(tr,k*k*smoothstep(3.4*k+.5,.2,sg(v,pb,b)));pb=b;}
  float on=so*step(d,-.6)*D.x,lb=length(v-sb),q=clamp((v.y-an.y-h0)/max(sb.y-an.y-h0,1.),0.,1.);
  /* the belly grows toward the weight, with a slower second bend above it */
  float lag=min(H.x*.34,17.),bl=-vel*lag*pow(q,.8)*(1.-q)*2.6+1.6*sin(q*7.-A*9.)*q*(1.-q)*(1.+abs(vel)),xt=mix(an.x,sb.x,(v.y-an.y)/(sb.y-an.y))+bl;
  float q2=min(q+.04,1.),b2=-vel*lag*pow(q2,.8)*(1.-q2)*2.6+1.6*sin(q2*7.-A*9.)*q2*(1.-q2)*(1.+abs(vel)),sl=(sb.x-an.x)/(sb.y-an.y)+(b2-bl)/max((q2-q)*(sb.y-an.y-h0),.3);
  float dt=(v.x-xt)/sqrt(1.+sl*sl),in_=step(v.y,sb.y);
  float tx=.45+.55*sin(v.x*2.094+PI*.5*mod(floor(v.y/1.5),4.))*sin(v.y*4.19);
  /* the loose end: leaves the bead downwards, swept back by its speed, curling at the tip */
  float ln=(9.+3.*abs(vel))*min(E.y,1.6),ux=0.,le=9.;vec2 pp=sb;for(int i=1;i<6;i++){float g=float(i)/5.;vec2 n=sb+vec2(-vel*ln*g*1.25+1.7*sin(g*5.-A*11.)*g,ln*g*(1.-.62*g*min(abs(vel),1.3)));float e=sg(v,pp,n);if(e<le){le=e;ux=g;}pp=n;}
  add+=(mix(SK,vec3(1.),.4)*th(dt,.75)*in_*(.72+.5*q+.35*bell(q-fract(A*1.3),.12))+mix(C,SK,.4)*bell(dt,2.6)*in_*(.08+.12*q)+SK*th(le,.36)*(.85-.55*ux)*step(.01,E.y)+mix(C,SK,.35)*tr*min(.66*E.y,1.6))*on;
  col*=1.-.35*so*bell(dt-1.6,1.3)*in_*q;
  add+=(C*bell(lb,17.*D.y)*(.28+.5*max(tx,0.)*G.y)*.6+C*exp(-max(length(p-sb)-3.7,0.)/2.6)*.45)*D.z*on*(1.-.85*DR.w);}
 /* ---- 4 the drop itself, and the light it throws below ---- */
 if(DR.w>0.)wet(col,add);
 if(is(1.)||is(9.)||is(5.)||is(4.)){float lb=smoothstep(4.,-2.,bx(p,K<.5?vec2(H.x*.84,min(H.y*.52,14.)):vec2(min(H.x*.56,14.)),7.))*smoothstep(0.,.08,A);lb*=is(4.)?.24:is(5.)?.27:.42;add*=1.-lb;col*=1.-lb*smoothstep(.16,.5,max(col.r,max(col.g,col.b)));}
 float ins=step(d,-.4);add+=(mix(C,SK,.25)*CA*.13*(A>=0.?D.z:1.)+(mix(C,SK,.35)*GL*(DR.w>.5?.45:.6))*D.z)*ins;
 col+=C*V*.03*(1.+smoothstep(-.2,1.,p.y/H.y)*2.);
 gl_FragColor=done(col,add,d);}`;
