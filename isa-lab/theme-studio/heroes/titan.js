/* ---------- TITANWRIGHT: engraved enamel in warm nickel, latched over a powered frame ----------
   Order of the picture: surface (engraved metal under coloured glass, or the iris) > what the effect removes (under, shows frame())
   > nickel (chamfers, latches, rim) > light > the label guard, which keeps the middle dark enough for white text. */
SH.titan = `
const vec2 L2=vec2(-.45,-.89); /* where the light comes from */
const vec3 LM=vec3(.3,.59,.11);
float sb; /* 0 at rest: seams cut two corners. 1 opened: they slide in and stand upright */
float gv,pid; /* engraving under this point, number of this plate (1 is the middle one) */
/* 13% overshoot, peak at tp: only things that move use it */
float spr(float t,float tp){if(t<=0.)return 0.;float w=PI/tp;return 1.-exp(-.65*w*t)*(cos(w*t)+.65*sin(w*t));}
float zz(float x,float s){float i=floor(x);return mix(h1(vec2(i,s)),h1(vec2(i+1.,s)),x-i)-.5;}
/* polished warm nickel in a studio: s is how far the face turns to the light, -1 to 1 */
vec3 nk(float s){float e=mix(.13,.33,smoothstep(-1.,-.1,s))+.15*bell(s+.62,.2)+.68*smoothstep(.0,.5,s);return mix(vec3(.855,.82,.773),vec3(.914,.925,.941),smoothstep(.45,1.,abs(s)))*e;}
/* distance to the nearest seam. Seams stay clear of the label. */
float seam(vec2 v){
 if(K>2.5){pid=1.;return 99.;}
 if(K>1.5){float r=length(v),k=H.x*.66,s=PI*2./3.,a=atan(v.y,v.x)+.5,f=floor(a/s);pid=r<k?1.:3.+f;a-=(f+.5)*s;return r<k?k-r:min(r-k,abs(abs(a)-s*.5)*r+(1.-sb)*30.);}
 float a,s;if(K>.5){s=(v.x+v.y)*.7071;a=H.x*.74;}else{s=abs(v.x+clamp(v.y,-5.,5.)*.6)-H.x+14.2;a=(abs(v.x+v.y)-H.x-H.y+18.)*.7071;s=mix(a,s,sb);pid=s>0.?1.+sign(v.x):1.;return abs(s);}
 pid=s<-a?0.:s>a?2.:1.;return abs(abs(s)-a);}
/* the machine underneath: a dark truss between two conduits; light runs in the conduits, away from the label */
vec3 frame(vec2 v,float e){
 float rd=step(1.5,K),r=length(v),y=mix(abs(v.y)-H.y*.66,r-H.x*.72,rd),x=mix(v.x,atan(v.y,v.x)*H.x*.7,rd);
 float z=abs(mod(x+S*7.,19.)-9.5)/9.5,q=(mix(v.y/(H.y*1.1),(r-H.x*.35)/(H.x*.55),rd)+.5-z);
 float st=fl(abs(q)*8.-1.5);vec3 c=vec3(.021,.027,.031)*(1.2-.5*v.y/H.y);
 c=mix(c,nk(clamp(-q*8.,-.8,.45))*.40,st);
 float cy=y/2.6;float pipe=fl(abs(y)-2.6);vec3 pc=nk(clamp(-cy*sign(v.y+.01)*mix(sign(v.y+.01),1.,0.),-.9,.5))*.42;pc*=mix(1.,1.7,step(.84,fract(x/19.+.2)));
 c=mix(c*(1.-.5*bell(y,5.)),pc,pipe);
 float pu=.55+.45*sin(x*.16-T*5.);c+=C*e*(bell(y,.75)*(.5+.8*pu)+.16*exp(-abs(y)/3.5));return c;}
/* two layers: guilloche cut in nickel, seen through coloured glass. k is how much engraving is left */
vec3 enam(vec2 v,float id,float k,out vec3 bare){
 vec2 c=K>1.5?vec2(0.):vec2((id-1.)*H.x*.55,H.y*1.9);vec2 u=v-c;float r=length(u)+.001,a=atan(u.y,u.x);vec2 n=u/r;
 float ph=(r/2.25+.17*sin(a*(K>1.5?9.:22.)))*2.*PI;k*=G.y*smoothstep(.4,2.,X);if(!is(8.))k*=mix(.22,.68,K<.5?smoothstep(-2.,9.,bx(v,vec2(H.x-9.,9.),4.)):smoothstep(9.,18.,length(v)));gv=.5+.5*cos(ph);
 float a0=(K>1.5?-2.2:-PI*.5)+.34*sin(T*.3*G.x+O.x*.021+id*1.9)+V*.3;float da=a-a0;da=mod(da+PI,2.*PI)-PI;
 float fan=bell(da,K>1.5?.5:.22)+(K>1.5?.7*bell(abs(da)-PI,.45):0.);
 float sw=bell(mod(O.x+v.x+v.y*.5+id*26.-T*110.,2100.)-200.,40.)*G.x;
 float m=.50+.13*(gv-.5)*k+.11*sin(ph)*dot(n,L2)*k+(.40*fan+.50*sw)*G.z*(.62+.38*gv*k);
 bare=vec3(.855,.82,.773)*m;
 vec3 t=pow(clamp(B*1.32+.015,0.,.74),vec3(.92+.34*(1.-gv)*k));
 return t*m*1.28*(1.10-.34*v.y/H.y);}
/* gear: x is the edge distance, y the height of the relief */
vec2 gear(vec2 v,float md,float n,float a){float r=length(v),t=atan(v.y,v.x)-a,pr=md*n*.5;float e=r-pr-md*.92*clamp(cos(t*n)*1.7,-1.,1.);e*=.8;
 float h=abs(mod(t,2.*PI/5.)-PI/5.);float hole=length(vec2(cos(h),sin(h))*r-vec2(pr*.52,0.))-pr*.2;return vec2(max(e,-hole),r/pr);}
vec3 oxide(float th){return .57+.43*cos(6.2832*th*vec3(.72,.92,1.22));}
void main(){
 float d=shape(p);vec3 add=vec3(0.),col;vec2 q=mp();float dp=length(p-P);
 if(K>3.5){ /* rail: glass power cells in a nickel channel, and a hexagonal drive nut */
  float x=p.x+H.x,at=Q.x,dk=x-at,tr=bx(p,vec2(H.x,4.7),4.7);
  float xs=x+p.y*.45,ce=mod(xs,8.)-4.,id=floor(xs/8.),on=step((id+.4)*8.,at),pk=0.,go=Q.z>=0.?1.:0.,dir=at>=Q.y?1.:-1.;
  if(go>.5){float hd=mix(Q.y,at,ez(Q.z/.5));float bh=(hd-(id+.5)*8.)*dir;pk=step(0.,bh)*exp(-bh/(44.*D.y))*exp(-Q.z*1.5)*1.7*step(abs((id+.5)*8.-Q.y-(at-Q.y)*.5),abs(at-Q.y)*.5+5.);}
  float pf=F<.5?pk:pk*.35;
  float ch=2.5+.9*min(pf,1.);float cd=bx(vec2(ce,p.y),vec2(3.35,ch),1.1);
  col=mix(nk(-p.y/4.7*L2.y*-1.)*.55,vec3(.016,.02,.023)*(1.3+p.y*.12),fl(tr+1.));
  float br=.60+.10*sin(id*.45-T*1.7)*G.x;float gls=.65+.55*bell(p.y+.6,1.7);
  vec3 lit=C*(br*gls+pf*D.x*.75)+vec3(1.,1.,.95)*bell(p.y+1.5,.5)*.22*G.z+vec3(.8)*max(pf-.65,0.)*D.x;
  vec3 off=vec3(.045,.056,.062)+vec3(.06)*bell(p.y+1.6,.5);col=mix(col,mix(off+C*pf*.5*D.x,lit,on),fl(cd)*fl(tr+1.));
  add=C*bell(p.y,5.5)*(on*.07+.22*pf*D.x)*D.z*step(0.,tr);
  if(F>.5&&F<1.5){ /* afterburner: the shock diamonds stand still behind the nut */
   float al=-dk*dir,e=max(Q.w,go*exp(-Q.z*1.6)*smoothstep(0.,.05,Q.z)*(1.-smoothstep(1.3,1.9,Q.z))),trv=abs(at-Q.y),len=min(18.+.62*trv,330.)*(.35+.65*D.y)*e+.01,u=al/len;
   float wd=5.4*(1.-.62*u)*(1.+.10*sin(al*.67));float edg=wd+(ns(vec2(al*.22-T*34.,2.))-.5)*2.2*u;
   float jet=step(5.,al)*(1.-smoothstep(.55,1.,u))*smoothstep(edg+.6,edg*.35,abs(p.y));float dm=0.,y0=5.,sp=clamp(len*.135,7.,24.),am=1.;
   for(int i=0;i<7;i++){y0+=sp;dm+=smoothstep(1.,.2,abs(al-y0)/min(sp*.42,7.)+abs(p.y)/(max(wd,.6)*.8))*am;sp*=.90;am*=.76;}
   vec3 j=C*(.55+.45*bell(p.y,2.2))*jet+vec3(1.,1.,.94)*dm*jet*.9;col=mix(col,j,clamp(jet*1.2,0.,1.)*e*min(D.x,1.));add+=j*jet*e*D.x*.8*D.z*step(0.,tr);}
  float arm=99.;
  if(F>1.5&&go>.5){ /* four jointed claws fold out of the nut's own corners, bite the channel, fold back in */
   float o=smoothstep(1.15,1.5,Q.z),e=spr(Q.z-.02,.15)*(1.-o),e2=spr(Q.z-.09,.13)*(1.-smoothstep(1.05,1.35,Q.z)),ll=mix(6.,13.,clamp((D.y-.4)/1.4,0.,1.));vec2 a=vec2(abs(dk),abs(p.y)),j=vec2(4.4,6.1);
   float t1=mix(3.05,.04,e),t2=t1-mix(-2.7,1.66,e2);vec2 el=j+ll*vec2(cos(t1),sin(t1)),ed=vec2(cos(t2),sin(t2)),tp=el+3.7*ed;
   vec2 q1=a-j,e1=el-j;float h=clamp(dot(q1,e1)/dot(e1,e1),0.,1.),a1=length(q1-e1*h)-mix(2.4,1.7,h);h=clamp(dot(a-el,ed)/3.7,0.,1.);float a2=length(a-el-ed*3.7*h)-mix(2.0,1.05,h);arm=min(a1,a2);
   float up=p.y<0.?1.:-1.;vec2 nn=a1<a2?normalize(vec2(-e1.y,e1.x)):vec2(-ed.y,ed.x);float sd=a1<a2?dot(a-j,nn)/1.8:dot(a-el,nn)/1.3;
   vec3 cc=nk(clamp(sd*up*.8+.12,-1.,.95));cc=mix(cc,vec3(.02),fl(length(a-el)-1.05));cc=mix(cc,C*(.55+.6*bell(Q.z-.24,.1))*D.x+.05,fl(length(a-el)-.6));cc+=C*bell(length(a-tp),1.6)*(.45+1.2*bell(Q.z-.24,.08))*D.x*D.z;
   col*=1.-.6*exp(-max(arm,0.)/1.6)*(1.-o);col=mix(col,vec3(.015),fl(arm-.55));col=mix(col,cc,fl(arm));add*=1.-fl(arm);
   float bt=length(a-tp);add+=C*(exp(-bt/2.6)*(.30+1.1*bell(Q.z-.24,.09))*e2)*D.x*D.z*step(0.,arm);
   float rn=abs(dk)-j.x-ll-(Q.z-.22)*210.*D.y;add+=C*bell(rn,8.)*bell(p.y,2.)*fl(tr+1.)*step(.22,Q.z)*exp(-(Q.z-.2)*3.)*D.x;}
  vec2 v=rot(at*.035)*vec2(dk,p.y);float a=atan(v.y,v.x),s6=PI/3.,f6=(floor(a/s6)+.5)*s6,ap=dot(v,vec2(cos(f6),sin(f6))),hx=ap-8.2;
  vec2 fn=vec2(cos(f6),sin(f6))*rot(at*.035);float rr=length(v);
  vec3 kc=nk(dot(fn,L2)*.9);kc=mix(kc,nk(.12+.28*bell(sin(a*1.+at*.035-.6),.35))*1.15,fl(ap-5.9));kc=mix(kc,vec3(.03),fl(rr-4.5));kc=mix(kc,C*(.62+.3*bell(length(vec2(dk,p.y+1.)),1.7))+V*.15+pk*.2,fl(rr-3.3));
  col*=mix(1.,.45,bell(max(hx,0.),2.6));col=mix(col,kc,fl(hx));add*=1.-fl(hx);add+=C*exp(-max(hx,0.)/2.6)*step(0.,hx)*(.16+Q.w*.5+V*.2)*D.z;
  gl_FragColor=done(col,add,min(min(tr,hx),arm-.5));return;}

 /* ---- shape ---- */
 float ew=.55+.45*G.w,rw=(K>2.5?4.6:K>1.5?2.5:2.2)*ew,cw=1.5*G.w;
 vec2 g=vec2(shape(p+vec2(.6,0))-shape(p-vec2(.6,0)),shape(p+vec2(0,.6))-shape(p-vec2(0,.6)))/1.2;
 float a0=atan(p.y,p.x),rr=length(p),L=length(H);
 sb=is(0.)?smoothstep(0.,.13,A)*(1.-smoothstep(.80+E.y*.45,1.02+E.y*.45,A)):is(10.)?smoothstep(0.,.07,A)*(1.-smoothstep(1.,1.3,A)):0.;
 vec2 gs=vec2(0.,0.);if(K<2.5){gs=vec2(seam(p+vec2(.5,0)),seam(p+vec2(0,.5)));}float sm=seam(p),id=pid;gs=clamp(gs-sm,-.5,.5)*2.;

 /* ---- latches: they turn exactly a quarter ---- */
 float nl=K>2.5?6.:K>1.5?3.:4.,li,lr=K<.5?2.7:K<1.5?2.2:1.8;vec2 lv;float lu,ll; /* li number, lv place in the latch, lu way round in latches, ll distance to the line that joins them */
 if(K<1.5){vec2 lp=H-(K<.5?7.1:7.4);lv=p-sign(p)*lp;li=p.y<0.?(p.x<0.?0.:1.):(p.x<0.?3.:2.);vec2 u=.5+.5*p/lp,o=abs(p)-lp;lu=o.y>o.x?(p.y<0.?u.x:3.-u.x):(p.x>0.?1.+u.y:4.-u.y);lu=mod(lu,4.);ll=abs(bx(p,lp,1.));}
 else{float s=2.*PI/nl,r0=K>2.5?H.x-rw*.52:H.x*.785,b=a0+.5+PI*4./3.+(K>2.5?.3:0.);li=mod(floor(b/s),nl);float ac=(floor(b/s)+.5)*s;lv=vec2(cos(b-ac)*rr-r0,sin(b-ac)*rr);lu=mod(b/s-.5,nl);ll=abs(rr-r0);}
 float op=0.,en=0.,trn=0.,lift=0.,lk=0.,seat=0.;
 if(is(0.)){float cl=.62+E.y*.45;trn=ez(A/.085)*(1.-ez((A-cl-.38)/.1));float a=A-.055-dp/900.;float c=clamp((A-cl)/.36,0.,1.);op=spr(a,.13)*(1.-c*c*(3.-2.*c));en=env(A,.05,cl,cl+.4);lk=bell(A-cl-.38,.07);}
 if(is(6.)||is(7.)||is(5.)){float cl=F<5.5?1.25:F<6.5?1.25+E.y*.55:1.3;trn=ez(A/.085)*(1.-ez((A-cl)/.12));}
 float ts=.075*(is(10.)?E.x:1.),tl=.1+ts*nl;
 if(is(10.)){ /* torque relay: loosened together, tightened one after another */
  float up=spr(A,.07);trn=ez(A/.06)*(1.-ez((A-.1-li*ts)/.07));float mine=id<.5?3.:id<1.5&&K<1.5?9.:id<2.5?2.:li;if(K>1.5)mine=id>2.5?li:9.;if(K>2.5)mine=9.;
  float t1=mine>8.?tl+.03:.1+mine*ts+.05;lift=up*(1.-smoothstep(t1,t1+.05,A));seat=A>tl+.05?exp(-(A-tl-.05)*4.5):0.;lk=bell(A-t1-.05,.06)+seat*.8;en=.55*lift+seat;}
 float port=0.;float gap=.45+V*.35+op*E.x*D.y*(K<.5?11.:5.4)*(id==1.?.55:1.)+lift*E.y*D.y*(K<.5?2.1:1.6);
 vec2 v=p-vec2(0.,-lift*E.y*1.2);if(id!=1.){v-=(K>1.5?p/max(rr,1.):K>.5?vec2(id-1.)*.7:vec2(id-1.,0.))*(gap-.45);}

 /* ---- surface ---- */
 vec3 bare,film=vec3(1.);float fa=0.,hot=0.,keep=1.,solid=1.;
 if(is(9.)){float t0=dp/250.,ce=.52+.30*clamp(-d/min(H.y,30.),0.,1.);hot=smoothstep(t0,t0+.2,A)*(1.-smoothstep(ce,ce+.40,A))*smoothstep(L*1.25*D.y+10.,L*1.25*D.y-14.,dp);keep=1.-hot;}
 if(K<2.5){float ig;col=enam(v,id,keep,bare);}
 else{ /* play: a seven-blade iris */
  float k=is(F)?(F<.5?op*.75*E.x*D.y:spr(A,.12)*exp(-A*2.4)*.5):0.,hole=min(H.x*(.43+.03*W+.20*k),H.x-rw-3.),tw=T*.05*W*G.x+k*.9,s=2.*PI/7.,e1=0.,e2=99.,bi=0.;vec2 bn=vec2(1,0);
  for(int i=0;i<7;i++){float a=float(i)*s+tw;vec2 n1=vec2(cos(a),sin(a)),n2=vec2(cos(a+s),sin(a+s));float u=dot(n1,p)-hole,w=hole-dot(n2,p);if(u>0.&&w>=0.){e1=u;e2=w;bi=float(i);bn=n1;}}
  col=enam(p,bi,keep,bare);float tu=1.05+.35*dot(bn,L2);col*=tu*(.40+.60*smoothstep(0.,9.,e2));bare*=tu;gs=-bn;
  col=mix(col,nk(dot(-bn,L2)),fl(e1-1.3*ew)*step(.001,e1));col=mix(col,vec3(.01),bell(e2,1.)*.8*step(.001,e1));
  float in_=e1<=0.?1.:0.;vec3 hc=frame(p,(.10+.10*W)*G.x+V*.2+k*1.2*D.x);hc*=.35+.65*smoothstep(hole*1.0,hole*.55,rr-1.5*dot(p/rr,-L2));col=mix(col,hc,in_);
  col+=C*(1.-in_)*exp(-e1/2.4)*(.07*W*G.x+.8*k*D.x)*D.z;keep*=1.-in_;solid=1.-in_*.88;}
 vec3 glass=col;
 float men=d+rw;col*=mix(.62,1.,smoothstep(0.,-3.2,men)); /* the glass thins and darkens into the rim */
 float hi=bell(men+2.1,.9)*max(dot(g,L2),0.)*.38+smoothstep(.1,-.55,(p.y+p.x*.16)/H.y)*smoothstep(-1.02,-.72,p.y/H.y)*.075;col+=vec3(.93,.97,1.)*hi*G.z*(K>2.5?.6:1.);

 float sh=1.,under=0.,fe=(.10+.05*sin(T*1.1+O.x*.01))*G.x+V*.25+en*D.x*.95;vec3 ucol=vec3(0.);
 if(is(8.)){ /* anodise bloom: the glass draws back and the bare engraved nickel takes oxide colours */
  float t0=dp/230.+.05*fbm(p*.12+S),ag=A-t0,R0=L*1.3*D.y;float back=1.05+.32*(1.-dp/L*.6);
  float cl=smoothstep(0.,.05,ag)*smoothstep(R0,R0-8.,dp)*(1.-smoothstep(back,back+.05,A));
  fa=smoothstep(0.,.12,ag)*(1.-smoothstep(1.35,1.75,A));float th=E.x*((1.15-.35*dp/L)*(1.-exp(-max(ag,0.)*2.2))+.22*(fbm(p*.055+S+vec2(T*.05,0.))-.5)*2.+.05*gv)+.32*(sin(dp/L*8.*E.y-A*3.)*.5+.5)*E.y*min(fa*2.,1.);
  film=mix(vec3(1.),mix(vec3(dot(oxide(th),LM)),oxide(th),.8)*1.05+.06,fa*min(D.x,1.3)/1.3*1.25);vec3 b=bare*(.62+.5*max(D.x-1.,0.))*(film*1.15);
  float lip=bell(ag-.035,.03)+bell(A-back-.02,.035);col=mix(col,b*(1.1-.25*p.y/H.y),cl*keep);col+=(C*.55+.25)*lip*smoothstep(R0,R0-8.,dp)*D.z*D.x*.55*keep;}
 if(is(9.)){ /* kiln memory */
  vec2 w=p*.075+S;w+=.9*vec2(ns(w*1.3+T*.5),ns(w*1.3+7.-T*.4))*(.4+.6*E.x);float f=fbm(w),fx=fbm(w+vec2(.12,0.))-f,fy=fbm(w+vec2(0.,.12))-f;
  float vn=1.-abs(2.*f-1.)*3.2,he0=(.45+.55*E.x)*D.x;vn=clamp(vn,0.,1.);vn*=vn; /* deep glass, light in the folds */
  float zn=K<.5?bx(p,vec2(H.x-15.,8.),5.):rr-11.;zn=smoothstep(8.,-6.,zn);
  hot*=solid;float m=(1.-.42*zn)*hot*(.16+.30*smoothstep(.35,.7,f)+.85*vn)*he0;vec3 mo=mix(B*.55,B*1.75+C*.05,smoothstep(.08,.46,m));mo=mix(mo,C*.95,smoothstep(.44,.74,m));mo+=vec3(1.,.95,.8)*smoothstep(.74,1.15,m)*.6;
  float sp=pow(clamp(.55-(fx*L2.x+fy*L2.y)*-7.,0.,1.),5.);mo+=vec3(.9,.95,1.)*sp*.35*G.z;col=mix(col,mo,smoothstep(0.,.35,hot));add+=C*hot*exp(-max(d,0.)/3.5)*smoothstep(-.8,.3,d)*.5*D.z*D.x*bell(dp,L*1.3*D.y);
  /* the one line that heals */
  float cx=p.x-P.x,cy=P.y*.3-H.y*.42+cx*.16+zz(p.x*.13,S)*13.+zz(p.x*.45,S+3.)*4.;float sl=.16+(zz(p.x*.13+.065,S)-zz(p.x*.13-.065,S))*13.;float cd=abs(p.y-cy)/sqrt(1.+sl*sl);
  float cp=smoothstep(.84,1.04,A)*H.x*1.9,he=smoothstep(1.32,1.88,A)*H.x*1.9,ax=abs(cx);float cz=step(ax,cp)*step(he,ax)*step(d,-rw);
  col=mix(col,vec3(.01),fl(cd-.35-.35*E.y)*cz*min(E.y,1.)*.85*solid);col+=C*(bell(cd-.25,.55)*1.25+.26*exp(-cd/3.5))*cz*solid*E.y*D.x*D.z*(1.-.6*smoothstep(.95,1.3,A));
  col+=(C+.4)*bell(length(vec2((ax-he)*.7,cd)),2.6)*step(1.32,A)*step(ax,H.x*1.8)*step(A,1.87)*min(E.y,1.5)*D.x;}
 if(is(5.)){ /* swarm rebuild: hexagonal tiles leave, turn and come home */
  float cs=(4.4+5.4*E.x)*(K>.5?.8:1.),bd=99.,wi=0.;vec2 u=p/cs+S*3.,iu=floor(u),ti=vec2(0.),l;
  for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=iu+vec2(x,y);float w=h1(g+4.7);w*=w*w*.62;vec2 c=g+.2+.6*h2(g);float q2=dot(u-c,u-c)-w;if(q2<bd){bd=q2;ti=c;wi=w;}}
  l=u-ti;float c=h1(floor(ti*7.)+S),td=length((ti-S*3.)*cs-P),t0=td/330.+(c*.6+wi*.6)*.2*E.y,t1=t0+.46+(c*.8+wi*.5)*.42*E.y;float R0=L*1.25*D.y;
  float gn=smoothstep(t0,t0+.17,A)*(1.-smoothstep(t1,t1+.19,A))*step(td,R0);float land=bell(A-t1-.19,.08)*step(td,R0),sc=1.-gn*(.18+.38*c);
  vec2 lt=rot(gn*gn*(c-.5)*2.4)*(l-vec2(sin(T*2.+c*40.),cos(T*2.3+c*40.)-.5)*.07*gn*gn)/sc,uu=ti+lt;float hx=-9.;
  for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=floor(ti)+vec2(x,y);float w=h1(g+4.7);w*=w*w*.62;vec2 e=g+.2+.6*h2(g)-ti;float le=length(e);if(le>.01)hx=max(hx,(dot(lt,e)-.5*(le*le+wi-w))/le);}
  hx=(hx*cs+.35*step(.001,gn))*sc;
  float ed=bell(hx+.7,.8)*step(.001,gn+land);float fc=clamp(-1.5*lt.y-.8*lt.x,-1.,1.);vec3 tc=col*(1.+gn*(.75*(c-.35)+.45*fc))+nk(clamp(fc*1.3,-.9,1.))*ed*.55*smoothstep(0.,.1,gn)+C*ed*(land*.5*(.35+.65*max(fc,0.))+gn*.45*max(-fc,0.))*D.z*D.x;
  under=fl(-hx)*step(.004,gn);col=tc;en+=.8*gn;fe+=.55*gn*D.x*D.z;add+=C*exp(-max(d,0.)/2.5)*smoothstep(-.8,.3,d)*.30*smoothstep(.35,.8,ns(p*.085+S+vec2(0.,T*.6)))*env(A,.08,.8,1.5)*D.z*D.x;}
 if(is(6.)){ /* heat sink: slats turn on their long axis */
  float n=floor(3.+1.35*E.x),pt=2.*(H.y-rw-1.5)/n,yy=p.y+H.y-rw-1.5,rw2=clamp(floor(yy/pt),0.,n-1.),y=yy-rw2*pt,yc=(rw2+.5)*pt-H.y+rw+1.5;
  float a=A-.03-abs(yc-P.y)/2./H.y*.16-.03*h1(vec2(rw2,S)),cl=1.+E.y*.55+.02*rw2,o=spr(a,.17)*(1.-smoothstep(cl,cl+.32,A)),oc=clamp(o,0.,1.);
  /* each slat hangs from its top edge and swings out: its lower lip rises towards us and uncovers the gap */
  float wx=(K>1.5?sqrt(max((H.x-rw-2.)*(H.x-rw-2.)-yc*yc,9.))-1.5:H.x-rw-5.)*clamp(D.y,.3,1.),gh=pt*.46*o*min(D.x,1.2),ly=pt-gh-.4;
  float ex=abs(p.x)-wx,gp=bx(vec2(p.x,y-ly-gh*.5),vec2(wx,max(gh*.5,.01)),min(gh*.5,1.9)),on=smoothstep(.02,.25,o),ins=smoothstep(1.2,0.,ex);
  float s=clamp(y/max(ly,.1),0.,1.),ti=mix(1.,.30+1.25*s*s+.10*s,oc*ins);vec3 sl=(K>2.5?mix(glass,(B*1.25+.02)*.62,oc):glass)*ti;sl+=vec3(.93,.97,1.)*.13*G.z*oc*ins*bell(s-.80,.13)*(.55+.45*ns(vec2(p.x*.05+rw2*3.,2.)));
  sl*=1.-.62*oc*ins*exp(-y/1.7)*step(.5,rw2); /* shadow of the slat above */
  float lp=y-ly,lw=1.5;sl=mix(sl,nk(.10-.62*(lp+lw*.5)/lw*1.)*1.2,fl(abs(lp+lw*.5)-lw*.5)*on*fl(ex+.6));sl=mix(sl,vec3(.97,.99,1.)*.92,fl(abs(lp+lw-.25)-.28)*on*fl(ex+1.4)*(.55+.45*bell(p.x-P.x*.5,H.x*.7)));
  col=mix(col,sl,smoothstep(0.,.05,o)*fl(d+rw));under=fl(gp)*step(.05,o);sh=1.-oc;
  /* deep in the gap a coil glows: ember where it is dim, the theme's light where it is hot */
  float dy=y-ly,xn=p.x*.055+rw2*4.7,br=(.45+.75*ns(vec2(xn-T*.35,T*.5)))*(.80+.20*sin(T*3.-rw2*1.3))*smoothstep(1.,-9.,ex),hy=abs(dy-gh*.66),coil=exp(-hy*hy/1.1)*(.86+.14*sin(p.x*2.6)),hz=exp(-hy/1.9);
  vec3 em=mix(C,vec3(1.,.30,.06),.72);fe=.05;ucol=vec3(.010,.012,.014)+(em*hz*.52*br+(C*.95+.16)*coil*smoothstep(.40,1.05,br)*1.05+em*coil*.5)*oc*D.x*D.z;ucol*=smoothstep(.2,2.4,dy)*(.35+.65*smoothstep(0.,1.4,-gp));
  col+=em*oc*br*.20*D.z*D.x*exp(-max(y,0.)/2.6)*step(.5,rw2)*ins*(1.-under); /* heat washes up the slat below */
  add+=em*oc*smoothstep(-.8,.3,d)*exp(-max(d,0.)/3.6)*.42*smoothstep(H.y*.1,-H.y,p.y)*(.25+.75*ns(vec2(p.x*.09,p.y*.10+T*2.2)))*smoothstep(1.02,.55,abs(p.x)/H.x)*D.z*D.x;}
 if(is(7.)){ /* clockwork: a sliding port over a true gear train: equal module, 16 and 14 teeth */
  float o=spr(A-.05,.14)*(1.-smoothstep(1.25,1.55,A));vec2 hw=(H-rw-3.)*vec2(1.)*o,ct=mix(P,vec2(0.),clamp(o*1.1,0.,1.));float pr=K>1.5?length(p-ct*(1.-o))-hw.x:bx(p-ct*(1.-min(o,1.)),hw,min(R-2.,min(hw.x,hw.y)));
  float sp=(M>.5?-1.:1.)*E.y*(A*1.3+.3*A*A),md=H.y*(K>1.5?.082:.088)*mix(.7,1.3,(D.y-.5)/1.3),ds=md*15.,yz=K<.5?H.y*.16:H.y*.22,dx=sqrt(ds*ds-4.*yz*yz);
  vec3 w=frame(p,.12+.5*E.x*D.x*D.z)*.8;float al=sp,sh=1.;vec2 c=vec2(-1.5*dx,-yz);if(K>.5)c=vec2(-.5*dx,-yz);
  for(int i=0;i<4;i++){if(K>.5&&i>1)break;float fi=float(i),od=mod(fi,2.),n=16.-2.*od;vec2 u=p-c;vec2 gr=gear(u,md,n,al);vec2 g2=gear(u-L2*-1.6,md,n,al);
   w*=1.-.6*smoothstep(1.5,-1.5,g2.x);float an=atan(u.y,u.x);float an2=.5+.5*cos(2.*(an-.9));vec3 gc=mix(nk(.10+.30*an2),nk(.28)*vec3(1.,.90,.72),od)*(.50+.26*an2);
   gc*=.86+.14*sin(gr.y*46.)*smoothstep(1.,2.,X);gc=mix(gc,nk(dot(u/max(length(u),.1),L2)*.8)*.85,smoothstep(-1.3,-.5,gr.x));gc=mix(gc,vec3(.05),bell(gr.y-.80,.018)*.7);
   gc=mix(gc,nk(.5),fl((gr.y-.20)*md*n*.5));gc=mix(gc,C*(.25+.75*min(E.x,1.4)*D.x),fl((gr.y-.11)*md*n*.5));w=mix(w,gc,fl(gr.x));
   float ff=od<.5?1.:-1.;vec2 nx=c+vec2(dx,ff*2.*yz);float ph=atan(ff*2.*yz,dx),n2=30.-n;al=ph+PI-(PI-n*(ph-al))/n2;c=nx;}
  w+=C*E.x*D.x*D.z*.20*exp(pr/2.2);float sd=smoothstep(.5,-5.,pr+2.*dot(p/max(rr,1.),L2)*-1.);w*=.35+.65*sd;
  float vis=step(.03,o);port=vis*fl(pr-1.6);col=mix(col,w,fl(pr)*vis);col=mix(col,nk(dot(normalize(p-ct+.01),L2)*-.8)*.85,fl(abs(pr-.7)-.9)*vis);add+=C*E.x*o*D.z*D.x*.25*exp(-max(d,0.)/3.)*smoothstep(-.8,.3,d);}

 /* ---- open seams and nickel ---- */
 if(K<2.5){float sq=sm-gap,inn=fl(sq)*(1.-port);
  inn*=sh;float ch=fl(sq-cw)*(1.-inn)*(1.-port)*sh;vec3 cm=nk(dot(-gs,L2)*.85)*film;cm+=C*(op*.55*D.x+lift*.4*D.x+lk*.8*D.x+V*.10)*D.z*(1.-.5*smoothstep(0.,cw,sq));
  col=mix(col,cm,ch*(1.-under));col*=1.-sh*.35*bell(sq-cw-.5,.9)*(1.-under)*(1.-port);under=max(under,inn);}
 if(under>0.){vec3 fr=frame(p,fe);float dq=gap-sm;if(op+lift>.01)fr*=.45+.55*smoothstep(0.,3.5,dq+gs.y*2.);fr=mix(fr,ucol,step(5.5,F)*step(F,6.5));col=mix(col,fr,under*fl(d+rw));}
 add+=C*op*bell(sm,10.)*.22*D.z*D.x*smoothstep(-.8,.3,d)*exp(-max(d,0.)/2.5);
 float inner=fl(d+rw);
 {float rl=(d+rw*.5)/(rw*.5);float s=dot(g*clamp(rl*1.5+.55,-1.,1.),L2)*.95+(ns(p*.11+S)-.5)*.16;vec3 rm=nk(K>2.5?s*.55+.06+.16*cos(2.*(a0+2.2)):s);if(is(10.))rm+=C*seat*.45*D.x*D.z;if(is(9.))rm=mix(rm,rm*(C*1.1+.3),hot*.6);
  float in2=fl(abs(d+rw+.35)-.45);col=mix(col,rm*film,1.-inner);col=mix(col,vec3(.012),in2*.8);}
 { /* latch heads */
  float r=length(lv),vis=K<2.5?1.-port:1.;if(K<1.5&&mod(li,2.)<.5)vis*=sb;if(is(5.))vis*=1.-smoothstep(.0,.12,A-dp/330.)*(1.-smoothstep(1.1,1.2,A));if(vis>.01&&(K>2.5||under<.5||is(6.))){
  col=mix(col,vec3(.012),fl(r-lr-.55)*.85*vis);vec3 hd=nk(dot(lv/max(r,.2),L2)*smoothstep(.3,1.,r/lr)*.9+.16)*film;vec2 sv=rot(.785+(K>1.5?0.:0.)+trn*PI*.5)*lv;
  hd=mix(hd,vec3(.02)+C*(abs(trn)>.01||lk>.01?.95*D.x:.0)*max(trn,min(lk,1.)),fl(abs(sv.y)-.5)*fl(abs(sv.x)-lr+.5));col=mix(col,hd,fl(r-lr)*vis);}}
 if(K>1.5){ /* a scale cut in the rim shows the press going round */
  float u=fract((a0+PI*.5)/(2.*PI));if(M>.5)u=1.-u;float n=K>2.5?60.:36.;float tk=fl((abs(fract(u*n)-.5)-.22)*2.*PI*H.x/n)*fl(abs(d+rw*.5)-rw*.26)*step(lr+1.,length(lv));
  float on=A>=0.?step(u,ez(A/.45))*(1.-smoothstep(.7,1.3,A)):0.;col=mix(col,vec3(.05)+C*(on*.55*min(D.x,1.3)+(K>2.5?.12*W*G.x:0.)),tk*(.42+.35*on));}

 /* ---- light ---- */
 if(is(1.)){ /* power-up: cells in a cut channel; light climbs through the engraving, not over it */
  float n=floor(5.+E.x*6.),u,ac,ln_;if(K>1.5){u=fract((a0+PI*.5)/(2.*PI));if(M>.5)u=1.-u;ac=rr-(H.x-rw-3.6);ln_=2.*PI*(H.x-6.);n=floor(n*1.6);}else{u=(q.x+H.x-9.)/(2.*H.x-18.);ac=p.y-H.y+rw+4.6;ln_=2.*H.x-18.;}
  float ch=2.1*mix(.7,1.35,(D.y-.5)/1.3),c=floor(clamp(u,0.,.999)*n),pt=ln_/n;float t0=.03+c/n*.52/E.y,te=1.15+c/n*.35,on=smoothstep(t0,t0+.03,A)*(1.-smoothstep(te,te+.12,A)),fr=exp(-max(A-t0,0.)*10.)*on;
  float sho=env(A,.05,1.5,1.75),cx=(abs(fract(u*n)-.5)-.5)*pt,ins=step(0.,u)*step(u,1.);
  float chn=K>1.5?abs(ac)-ch-1.1:bx(vec2(p.x,ac),vec2(ln_*.5+1.5,ch+1.1),2.);col=mix(col,nk(ac>0.?.35:-.5),fl(chn-.7)*sho);col=mix(col,vec3(.012,.016,.018),fl(chn)*sho);
  float cell=fl(max(cx+.75,abs(ac)-ch))*ins*sho;col=mix(col,vec3(.05,.06,.065)*(1.-ac*.2),cell);col=mix(col,C*(.62+.38*bell(ac+.5,1.1)+.4*fr)+vec3(1.)*(.5*fr+.18*bell(ac+1.,.5)),cell*on*min(D.x*1.1,1.));
  float os=smoothstep(u*.52/E.y+.0,u*.52/E.y+.10,A)*(1.-smoothstep(1.15+u*.35,1.3+u*.35,A))*(K>1.5?smoothstep(0.,.05,u):1.);
  float up=K>1.5?-ac/H.x:-ac/(2.*H.y);up=max(up,0.);float cl=pow(gv,2.5)*exp(-up*2.4)*inner*step(0.,chn);
  col+=C*cl*(os*.44+.7*os*bell(A-u*.52/E.y-.08,.09))*D.x*D.z*(K>2.5?.6:1.);float all_=bell(A-.62/E.y-.03,.10);add+=C*all_*exp(-abs(d)/2.6)*.8*D.x*D.z;col+=C*all_*gv*.25*D.x*D.z*inner;
  add+=C*os*exp(-max(d,0.)/3.)*smoothstep(-.8,.3,d)*(K>1.5?.3:.35*smoothstep(0.,H.y,p.y))*D.x*D.z;}
 if(is(2.)){ /* thruster: diamonds stand still, first at 1.34 nozzle widths, each shorter and dimmer */
  float n=floor(E.x+.5),x,y,cw2,dep=K>1.5?5.4:K>.5?7.6:9.;if(K>1.5){float sp=min(2.3/n,.62),b=PI*.5-a0;b=mod(b+PI,2.*PI)-PI;float c=clamp(floor(b/sp+n*.5),0.,n-1.);x=(b-(c+.5-n*.5)*sp)*rr;y=rr-H.x+dep;cw2=sp*H.x;gv=c;}
  else{float wd=2.*H.x-(K>.5?10.:22.);cw2=wd/n;float c=clamp(floor((p.x+wd*.5)/cw2),0.,n-1.);x=p.x+wd*.5-(c+.5)*cw2;y=p.y-H.y+dep;gv=c;}
  float r1=h1(vec2(gv+2.,S*3.1)),r2=h1(vec2(gv+9.,S*1.7)),r3=ns(vec2(T*13.,gv*7.3)),a=A-.09*r1,o=smoothstep(0.,.07,a)*(1.-smoothstep(.70+.16*r2,1.0+.16*r2,a)),nv=env(A,.05,1.,1.28);
  x-=(r2-.5)*cw2*.24;float hwd=min(cw2*(K>1.5?.29:.35),5.)*(.74+.32*r1)*mix(.72,1.18,clamp(D.y-.4,0.,1.)),bw=hwd*(.72+.28*sqrt(clamp((y+4.2)/4.2,0.,1.)));
  /* a trough milled through the edge, then the bell */
  float tro=max(abs(x)-hwd*(1.+.16*clamp(y/dep,0.,1.2))-.5,-y-1.),noz=max(abs(x)-bw,max(-y-4.4,y));col=mix(col,mix(vec3(.012,.015,.017),C*.5*D.x,o*.42*exp(-max(y,0.)/7.)),fl(tro)*nv);col=mix(col,nk(-sign(x)*.35)*.8,fl(abs(tro-.3)-.3)*step(0.,y)*fl(d+rw)*nv);
  vec3 nc=nk(clamp(-x/bw,-1.,1.)*.6+.12)*(.75+.25*step(.5,fract(y*.42)));nc=mix(nc,vec3(.02)+(C*1.1+.25)*o*D.x,fl(max(abs(x)-bw+.6,abs(y+.6)-.6)));col=mix(col,vec3(.012),fl(noz-.8)*nv);col=mix(col,nc,fl(noz)*nv);
  /* plume: one smooth taper, soft edged; diamonds sit on the axis and lose half their light at each step */
  float len=(dep+14.5)*mix(.30,1.,clamp(D.y-.4,0.,1.)*.75+.25*step(1.4,D.y)*(D.y-1.4))*1.35*(.56+.56*r1+.10*(r3-.5))*(.55+.45*min(E.y,1.8))*(.35+.65*o),t=clamp(y/len,0.,1.),w=hwd*(.86+.16*sin(t*2.6))*pow(1.-t,.8)+.05;
  float jet=o*smoothstep(-.3,.5,y)*step(y,len),bod=exp(-x*x/(w*w*.50))*(1.-.35*t)*smoothstep(1.,.25,t),cor=exp(-x*x/(w*w*.12))*pow(1.-t,1.6);
  float s=hwd*(1.05+.25*r2)*(.70+.30*E.y),yk=s*.35,dm=0.,am=1.;for(int i=0;i<4;i++){yk+=s;dm+=am*smoothstep(1.,0.,length(vec2(max(abs(y-yk)/(s*.44)+abs(x)/(w*(.42+.38*E.y)+.3),0.),0.)));am*=.52;s*=.90;}
  vec3 j=C*bod*.80+(C*.5+.3)*cor*.30+vec3(1.,1.,.94)*min(dm*E.y,1.7)*(1.-.6*t)*1.45;vec3 jj=j*jet*D.x*(.9+.2*r3);
  add+=jj*(.75+.25*D.z);add+=C*o*D.z*D.x*.16*exp(-abs(x)/4.5)*exp(-abs(y-dep*.8)/6.);col+=C*o*D.z*D.x*.24*exp(-max(-y-3.,0.)/4.)*exp(-abs(x)/5.)*inner*step(0.,noz)*step(y,0.);}
 if(is(3.)){ /* lock-on: nickel claws spring shut; the scan looks through the enamel */
  float e2=spr(A,.17),o=1.-smoothstep(1.15,1.5,A),off=mix(10.,-.3,e2);vec2 h=H+off,a=abs(p);float Lc=min(H.y*.52,12.)*mix(.6,1.5,(D.y-.5)/1.3);float bd,arm;
  if(K>1.5){bd=abs(rr-h.x);float s=PI*.5,b=mod(a0+(1.-e2)*1.6,s)-s*.5;arm=(abs(b)*rr)-Lc;}else{bd=abs(bx(p,h,R));arm=max(h.x-Lc-a.x,h.y-Lc-a.y);}
  float cl=fl(max(bd-1.7,arm))*o*smoothstep(0.,.06,A);vec3 cc=mix(nk(dot(g,L2)*.7+.25),C,fl(bd-.45)*(.55+.45*min(D.x,1.)));cc+=C*bell(A-.19,.06)*.6;{float cd=max(bd-1.7,arm);add+=C*exp(-max(cd,0.)/1.6)*step(0.,cd)*o*D.z*D.x*(.16+.6*bell(A-.19,.07));add=mix(add,cc,cl);col=mix(col,vec3(0.),cl);}
  float st=max(A-.2,0.)*1.15*E.y,xx=mix(-1.12,1.12,abs(1.-abs(mod(st+1.,2.)-1.)*1.))*H.x,bw=(K>.5?7.:12.)*D.y,sx=abs(q.x-xx),oo=o*smoothstep(.17,.23,A);
  float win=fl(sx-bw)*oo*step(d,-rw);col=mix(col,frame(p,.35+.35*D.x)+C*.05,win*.94);col=mix(col,nk(q.x<xx?.5:-.2)+C*.5*D.x,fl(abs(sx-bw)-.6)*oo*inner);add+=C*exp(-max(sx-bw,0.)/6.)*step(bw,sx)*.13*oo*D.z*D.x*step(d,0.);
  float tc=K>1.5?a0*H.x*.8:p.x,ty=K>1.5?-d-rw-1.:H.y-a.y-rw-1.,mj=step(abs(mod(tc/4.+.5,4.)-.5),.5);float tk=fl(abs(mod(tc+2.,4.)-2.)-.35-.2*E.x)*step(0.,ty)*fl(ty-(2.+3.2*mj)*E.x)*step(.05,E.x)*step(abs(tc),K>1.5?99.:H.x-12.);col=mix(col,C*(.55+.8*exp(-sx/14.)*D.x)+.12,tk*o*ez((A-.05)/.2)*.95);}
 if(is(4.)){ /* overload: an arc keeps its channel for several restrikes, then jumps */
  float o=smoothstep(0.,.02,A)*(1.-smoothstep(.7,1.02,A)),sum=0.,core=0.;
  float tch=0.;for(int i=0;i<5;i++){float fi=float(i);if(fi>=E.x)break;float hold=.24+.07*h1(vec2(fi,S)),ch=floor((A+fi*.09)/hold),s=fi*3.7+ch*11.3+S,ag=mod(A+fi*.09,hold);
   float sd=mod(fi,2.)<.5?-1.:1.,ya=sd*(.34+.42*h1(vec2(s,1.)))*H.y,yb=sd*(.30+.46*h1(vec2(s,2.)))*H.y,u=p.x/H.x*.5+.5,am=H.y*(K>.5?.62:.72)*D.y*(.35+.65*sin(clamp(u,0.,1.)*PI));
   float x=p.x+T*1.5,y0=mix(ya,yb,u)+(zz(x*.045,s)+.55*zz(x*.13,s+.4)+.24*zz(x*.42,s+.8))*am,y1=mix(ya,yb,u)+(zz((x+.8)*.045,s)+.55*zz((x+.8)*.13,s+.4)+.24*zz((x+.8)*.42,s+.8))*am;float sl=(y1-y0)/.8,b=abs(p.y-y0)/sqrt(1.+sl*sl);
   float rs=floor(ag*21.),f=(.45+.55*h1(vec2(rs,s)))*(.55+.75*exp(-fract(ag*21.)*2.2));float wdh=.55+.35*h1(vec2(s,8.));sum+=f*exp(-abs(p.y-y0)/4.);core+=f*(bell(b,wdh)+.35*bell(b,1.6));
   {vec2 en2=K>1.5?sqrt(max(H.x*H.x-vec2(ya*ya,yb*yb),0.)):vec2(H.x);tch+=f*(exp(-length(p-vec2(-en2.x,ya))/3.6)+exp(-length(p-vec2(en2.x,yb))/3.6));}
   /* forks leave the channel and die */
   for(int j=0;j<2;j++){float fj=float(j),x0=(h1(vec2(s,5.+fj))*1.5-.75)*H.x,dr=h1(vec2(s,7.+fj))<.5?-1.:1.,l=(p.x-x0)*dr,ml=(K>.5?13.:22.)*(.35+.65*E.y);float xx=x0+T*1.5,ys=mix(ya,yb,x0/H.x*.5+.5)+(zz(xx*.045,s)+.55*zz(xx*.13,s+.4)+.24*zz(xx*.42,s+.8))*H.y*(K>.5?.62:.72)*D.y*(.35+.65*sin(clamp(x0/H.x*.5+.5,0.,1.)*PI));
    float yf=ys+sd*l*(.55+.5*h1(vec2(s,9.+fj)))+zz(l*.3,s+fj)*5.*min(l*.3,1.);float bf=abs(p.y-yf)*.78,tp=step(0.,l)*clamp(1.-l/ml,0.,1.);core+=f*bell(bf,.6)*tp*min(E.y,1.5)*.95;sum+=f*exp(-bf/2.4)*tp*E.y*.45;}}
  col*=1.-.55*o*min(D.x,1.3);col+=C*sum*o*(.18+.85*gv*gv)*.55*D.z*D.x*inner;float ins=smoothstep(2.5,-1.,d);add+=(C*(sum*.30*D.z+core*.55)+vec3(.95,1.,.97)*core*.62)*o*D.x*ins;
  /* the rim is lit only where an arc lands or runs close to it */
  float nr=smoothstep(.30,1.1,sum);add+=(C*(tch*1.25+nr*.42)+vec3(1.,1.,.95)*tch*tch*.35)*o*exp(-max(d,0.)/2.4)*step(-rw,d)*D.x*D.z;}
 if(is(10.)){ /* the hairline that carries the torque from latch to latch */
  float hd=(A-.10)/ts,bk=hd-lu;float t=step(0.,bk)*exp(-bk*1.1)*step(lu,nl)*smoothstep(-.4,0.,hd)*(1.-smoothstep(nl+2.,nl+5.,hd));float hl=fl(ll-.4)*step(lr+.9,length(lv));vec3 hc=C*(t*1.3+seat*.9)+vec3(.7)*bell(bk,.10)*step(0.,hd);
  col+=(hc*hl+C*exp(-ll/2.6)*(t*.30+seat*.12)*D.z*inner)*D.x;float lit=exp(-max(A-.10-li*ts,0.)*4.)*step(0.,A-.10-li*ts);col+=C*bell(length(lv)-lr-.9,.7)*lit*1.2*D.x;add+=C*exp(-length(lv)/3.4)*lit*.45*D.z*D.x;
  float wv=(A-tl-.05)*190.;col+=C*gv*bell(-d-wv*.35,6.)*seat*.75*D.z*D.x*inner*step(0.,wv);add+=C*seat*exp(-max(d,0.)/2.6)*smoothstep(-.8,.3,d)*.6*D.z*D.x;}
 add+=C*V*(exp(-max(d,0.)/2.4)*smoothstep(-.8,.3,d)*.22+bell(d+rw+.4,.7)*.30)*D.z;

 /* ---- label guard: white text stays readable whatever happens under it ---- */
 {float z=K<.5?bx(p,vec2(H.x-15.,10.),5.):K<1.5?bx(p,vec2(10.5),4.):rr-(K>2.5?13.:14.);z=1.-smoothstep(-3.,8.,z);float l=dot(col+add,LM),t=l>.27?.27+(l-.27)*.24:l;float f=mix(1.,t/max(l,.001),z);col*=f;add*=f;}
 gl_FragColor=done(col,add,d);}`;
