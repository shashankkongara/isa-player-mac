/* ---------- NIGHTBELL: the dark takes shape only where sound touches it ----------
   Hammered metal gone dark like slate. n is the tilt of the dent under this pixel. Nothing paints brightness on it: every sound
   calls lit() or wave(), which put a light somewhere and let the dents answer, so each glint slides over its dent and flips
   as the front goes by. dif/gli = soft and tight light, sha = light taken away, lines = things that shine by themselves. */
SH.bell = `
vec2 n;vec3 dif,gli,lines;float sha,rdg,glo;
/* hammer blows: round hollows of different size, the deeper one wins, so they meet in crisp ridges as beaten metal does.
   xy to the centre, z distance in from the ridge, w its own number. Where no blow fell the slate stays flat */
vec4 dent(vec2 v){vec2 i=floor(v),f=fract(v),c=vec2(0.);float a=0.,b=0.,k=0.;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=vec2(x,y),o=g+.1+.8*h2(i+g)-f;float m=h1(i+g+9.),r=.6+.42*m,l=r*r-dot(o,o);if(l>a){b=a;a=l;c=o;k=m;}else b=max(b,l);}return vec4(c,(a-b)*.6,k);}
void lit(vec2 dir,float I,vec3 t){float k=clamp(.33+dot(n,dir)*1.9,0.,1.3);vec2 e=n-dir*.33;dif+=t*I*k*k;glo+=I;gli+=t*I*exp(-dot(e,e)*85.)*1.5;}
/* a packet: sharp nose, crests that widen toward the tail, dark troughs between. u = way it travels, s = distance ahead of the front */
void wave(vec2 u,float s,float w,float tl,float I,vec3 t){if(I<.004)return;float e=s>0.?bell(s,w):exp(s/tl);if(e<.01)return;float ph=2.4*s/(w*(1.+.05*max(-s,0.)/w)),c=cos(ph),z=sin(ph);
 lit(-u*z,I*e*(.35+.75*max(c,0.)),t);dif+=t*I*e*max(c,0.)*(.16+.26*max(dot(u*z,vec2(-.4,-.9)),0.));sha+=I*e*max(-c,0.)*.75;}
vec2 dirTo(vec2 v){return v/max(length(v),.001);}
/* the control's outline as smooth nested shapes: no mitred corners deep inside */
float nest(vec2 v){if(K>1.5)return length(v)-H.x;vec2 a=abs(v)-H;float k=a.x-a.y;return .5*(a.x+a.y+sqrt(k*k+90.))-.6;}
float grain(vec2 v,float z){return h1(floor(v*z));}
/* round grains, never square pixels: how much of this pixel a grain covers when the odds are o */
float speck(vec2 v,float z,float o){v=mat2(.83,.56,-.56,.83)*v*z;vec2 i=floor(v),f=fract(v)-.5-(h2(i+3.)-.5)*.4;float m=h1(i);return step(1.-o,m)*mix(.85,1.35*(1.-smoothstep(.2,.56,length(f)*(1.+.5*h1(i+7.)))),smoothstep(1.4,2.2,X/z));}
/* figures of a ringing plate: only pairs that are not equal, or the whole plate would be "still" */
vec2 pair(float i){i=mod(i,5.);return i<.5?vec2(1,3):i<1.5?vec2(2,3):i<2.5?vec2(1,4):i<3.5?vec2(3,4):vec2(2,5);}
float fig(vec2 v,vec2 m){if(K>1.5){float r=length(v)/H.x*D.y,a=atan(v.y,v.x);return cos(a*(m.x+1.))*r*r*1.15-.8*cos(m.y*2.1*r);}vec2 u=(v/(H.y*D.y)+1.)*PI*.5;return cos(m.x*u.x)*cos(m.y*u.y)-cos(m.y*u.x)*cos(m.x*u.y);}
/* a few cracks run out from c, wander, and some fork. x = light in the gap, y = lit lip, z = which shard */
vec3 cracks(vec2 v,float cnt,float grow,float len){float r=length(v),a=atan(v.y,v.x),gap=0.,lip=0.,sh=0.;
 for(int i=0;i<12;i++){float k=float(i);if(k>=cnt)break;float j=h1(vec2(k+3.,S)),j2=h1(vec2(k+8.,S+2.));float an=(k+.7*j)/cnt*2.*PI-PI;float df=mod(a-an+PI,2.*PI)-PI;float off=(ns(vec2(r*.11,k*7.+S))-.5)*min(r,30.)*.42+(ns(vec2(r*.5,k*5.+S))-.5)*min(r*.2,1.5);
  float lat=df*r-off,L=min(grow,len*(.55+.6*j2));sh+=step(0.,lat);if(abs(df)<1.5){float w=(.72*(1.-r/L)+.2)*step(r,L);gap=max(gap,clamp((w-abs(lat))*X+.35,0.,1.)*min(w*1.5,1.)*step(r,L));lip=max(lip,bell(lat+w+.6,.7)*step(r,L)*.7);
   float r0=7.+13.*j;if(j2>.42&&r>r0){float l2=lat-(j>.5?1.:-1.)*(r-r0)*(.45+.25*j2),e=L*.8;float w2=(.7*(1.-r/e)+.15)*step(r,e);gap=max(gap,clamp((w2-abs(l2))*X+.3,0.,1.)*min(w2*1.6,1.)*step(r,e)*.85);}}}
 for(int i=0;i<2;i++){float k=float(i),ra=(13.+15.*k)*(.85+.3*ns(vec2(a*1.6+9.,k+S)));float on=smoothstep(.52,.6,ns(vec2(a*1.1+4.,k*3.+S*2.)))*step(ra,min(grow,len));gap=max(gap,ln(r-ra,.32)*on*.6);}
 return vec3(gap,lip,sh);}
/* the pulse as a height: 1 on the crest. v.x runs along one beat of length bw, am = how tall, wd = how wide the ridge is, wz = how wide the spike */
float pulse(vec2 v,float bw,float am,float wd,float wz){float pa=mix(1.,.5,step(bw,100.));float u=v.x/bw,z=bw*.01*wz,c=bw*.41;pa*=smoothstep(6.5*z,6.5*z+bw*.13,abs(v.x-c));if(bw<100.&&v.x<c)pa=0.;float pt=pa*(.17*bell(u-.13,.05)+.3*bell(u-.74,.085)),sp=pa*(-.34*(u-.13)/.0025*bell(u-.13,.05)-.6*(u-.74)/.007225*bell(u-.74,.085))/bw*am;
 float l=abs(v.y+pt*am)/sqrt(1.+sp*sp);l+=9.*step(abs(v.x-c),7.*z);
 l=min(l,min(min(sg(v,vec2(c-7.5*z,0.),vec2(c-4.6*z,.2*am)),sg(v,vec2(c-4.6*z,.2*am),vec2(c-.6*z,-1.02*am))),min(sg(v,vec2(c-.6*z,-1.02*am),vec2(c+3.6*z,.36*am)),sg(v,vec2(c+3.6*z,.36*am),vec2(c+7.5*z,0.)))));return exp(-l*l/(wd*wd));}
/* how deep strand k of a whisper lies at angle a (round controls): it starts at the edge and drifts inward */
float strand(float a,float k,float q,float am){vec2 c=vec2(cos(a),sin(a));return 2.6+k*2.1+q*(3.6-1.3*k)+am*(1.5*(ns(c*1.5+k*7.+S+A*.5)-.4)+.5*sin(q*34.+k*2.)*bell(q-.62,.2));}
void main(){
 float d=shape(p);vec3 add=vec3(0.),col;vec2 q=mp();float dp=length(p-P);vec3 HI=mix(C,vec3(1.),.45),CO=mix(vec3(.52,.66,.8),C,.15);
 dif=gli=lines=vec3(0.);sha=0.;glo=0.;
 if(K>3.5){ /* rail: the film as a waveform */
  float x=p.x+H.x,at=Q.x,dk=x-at;float nb=floor(H.x*.5),gp=2.*H.x/nb,id=clamp(floor(x/gp),0.,nb-1.),f=x-(id+.5)*gp;float on=step((id+.5)*gp,at);float bh=2.+6.*pow(fbm(vec2(id*.16,S)),1.6)*(.6+.8*h1(vec2(id,2.)));float kd=length(vec2(dk,p.y));
  float e=0.;if(Q.z>=0.){float r=abs((id+.5)*gp-at)-Q.z*230.;float o=exp(-Q.z*1.5);e=(r>0.?bell(r,9.):exp(r/(16.+Q.z*40.))*(.5+.5*cos(r*.16)))*o*D.x;if(F>.5)e*=.45;bh+=e*7.*D.y-(r<0.?1.:0.)*exp(r/40.)*o*1.2;}
  if(F>.5&&F<1.5){float l=max(Q.w,Q.z>=0.?exp(-Q.z*1.8):0.);float j=ns(vec2(id*3.7,T*5.))*exp(-abs(dk)/(60.*D.y))*l*D.x;bh+=j*13.;e+=j*.8;}
  bh+=G.x*.9*sin(id*.35-T*2.)*on;
  /* cracks: one break runs both ways through the bars. Each bar is cut where the break crosses it, its halves slide apart, light stands in the gap */
  float op=0.,sd=1.,cy=0.,gw=0.,g2=9.,g3=9.;vec2 v=vec2(f,p.y);
  if(F>1.5&&Q.z>=0.){float dc=(id+.5)*gp-at,L=118.*D.y*(dc<0.?1.:.82)*(1.-.85*smoothstep(.65,1.55,Q.z)),hd=L*ez(Q.z/.42),r=abs(dc);op=smoothstep(0.,16.,hd-r)*(1.-.6*r/max(L,1.))*(1.-smoothstep(1.3,1.65,Q.z))*min(D.x,1.5);
   bh+=op*3.6;float u=f/gp+.5,am=min(op*2.,1.)*.9+.1,e0=(ns(vec2(id*.27,S+5.))-.5)*9.+(h1(vec2(id,S+5.))-.5)*3.2,e1=(ns(vec2(id*.27+.27,S+5.))-.5)*9.+(h1(vec2(id+1.,S+5.))-.5)*3.2;cy=mix(e0,e1,u)*am;float th=abs(p.y-cy)+max(1.6-abs(f),0.)*1.2,sl=(h1(vec2(id,S+14.))-.5)*1.9;cy=(e0+e1)*.5*am+f*sl;
   gw=(.35+1.35*op)*step(.01,op);sd=p.y<cy?-1.:1.;g2=abs(p.y-cy)/sqrt(1.+sl*sl);g3=th;v.y-=sd*gw*.8;v.x-=sd*(h1(vec2(id,S+8.))-.5)*2.2*op;
   float j=h1(vec2(id,S+11.));if(j>.6&&bh>5.){float y2=cy+(j>.75?1.:-1.)*bh*.52+f*(j-.6)*3.;g2=min(g2,abs(p.y-y2)*.8+gw*.4);}}
  bh=clamp(bh,1.2,12.);float s=bx(v,vec2(1.15,bh),1.1);col=on>.5?mix(C*.8,HI,clamp(e+.35*bell(dk,40.),0.,1.)):mix(vec3(.56,.6,.64),C,min(e,.7));col*=1.12-.3*abs(p.y)/bh;
  add=C*exp(-max(s,0.)/2.)*step(0.,s)*(on*.12+e*.4)*D.z;
  float bs=s;if(op>.01){float hot=bell(g2-gw,.55);col=mix(col,mix(C,HI,.75),hot*min(op*1.3,.85));col*=1.-.45*op*bell(g2-gw-1.3,1.1);s=max(s,gw-g2);add+=(HI*bell(g2,gw*.5+.1)*fl(bs-.5)*1.9+C*exp(-g2/1.7)*.22*D.z+C*bell(g3,.55)*.3)*op*step(8.5,kd)*step(abs(p.x),H.x);}
  float an=atan(p.y,dk);vec3 k=mix(B*1.6,C*.85,.55+.45*sin(kd*2.4))*(.75+.45*pow(abs(cos(an-.9)),3.));k=mix(k,HI,fl(kd-2.4));s=min(s,kd-8.5);col=mix(col,k,fl(kd-8.5));float br=mod(T*5.,9.);add+=C*bell(kd-8.5-br,1.2)*(1.-br/9.)*.3*G.x*step(8.5,kd);
  /* a dark cut in the picture under the bars, so they read over snow as well as over night */
  vec4 o=done(col,add,s);float gv=bx(p,vec2(H.x,3.4),3.4),un=max(fl(gv)*.58*(.8+.2*smoothstep(-3.4,3.4,-p.y)),.62*exp(-max(bs,0.)/1.1)*fl(abs(p.x)-H.x-1.));gl_FragColor=o+vec4(vec3(.02,.026,.034)*un,un)*(1.-o.a);return;}
 vec2 w=O+p,KEY=vec2(-.5,-.85);vec4 h=dent(w/10.5+3.);rdg=bell(h.z-.03,.05)*step(.001,h.z);n=h.xy*(.34+.3*h.w)*smoothstep(0.,.07,h.z)*G.y*(1.-smoothstep(-.6,1.,d));
 float sl=fbm(vec2(w.x*.05+w.y*.03,w.y*.34)),gr=grain(w,1.4)-.5;n+=vec2(gr*.05,(sl-.5)*.16)*G.y;
 vec2 g=vec2(shape(p+vec2(.7,0))-d,shape(p+vec2(0,.7))-d)/.7;float dd=-d;
 /* at rest one slow, wide light goes over the whole bar */
 vec2 fw=w-vec2(620.,900.);float far=length(fw)-300.-mod(T*110.,1100.);lit(-dirTo(fw)*sign(far)*min(abs(far)/20.,1.),bell(far,70.)*.32*G.x,C);
 /* and in between, a glint wanders from dent to dent */
 float wa=T*.3+w.x*.012+sin(w.y*.05);lit(vec2(cos(wa),sin(wa)*.8),(.11+.09*sin(T*.45-w.x*.021))*G.x,mix(CO,C,.2));
 /* the pointer is a small lamp */
 vec2 tp=P-p;lit(tp/(dp+9.),V*(.25+.6*bell(dp,34.)),C);
 float dark=0.;
 if(is(0.)){ /* toll: fine ripples lead, broad ones trail, the middle goes calm first */
  for(int i=0;i<6;i++){float k=float(i);if(k>=E.x)break;float t=A-k*.21;if(t<0.)break;float ww=(5.+1.8*k)*D.y;wave(dirTo(p-P),dp-t*(135.-9.*k)*E.y,ww,ww*(1.2+t*5.),3.4*exp(-t*(.95+.1*k))*(1.-.09*k)*D.x*(1.-smoothstep(1.7,2.2,A)),mix(HI,C,min(k*.5,1.)));}
  lines+=HI*exp(-dp/5.)*exp(-A*7.)*D.x;}
 if(is(1.)){ /* rainfall */
  for(int i=0;i<16;i++){float s=float(i);if(s>=E.x)break;float t=A-1.25*(s+h1(vec2(s,S+1.)))/max(E.x,1.);if(t<0.)break;vec2 c=(fract(vec2(s*.618,s*.755)+h2(vec2(9.,S)))-.5)*1.85*H,v=p-c;float r=length(v),z=.65+.7*h1(vec2(s,S+4.));
   wave(dirTo(v),r-t*38.*E.y,2.3*D.y*z,3.*D.y*z+t*7.,3.8*z*exp(-t*2.3)*D.x,mix(C,HI,z*.6));lit(-v/(r+5.),bell(r,(9.+t*14.)*D.y*z)*exp(-t*2.4)*1.9*D.x,C);lines+=HI*exp(-r/1.3)*exp(-t*10.)*D.x;}}
 if(is(2.)){ /* resonance: sand hops, then lies down on the still lines; the finest dust does the opposite */
  float o=env(A,.1,1.6,2.2),st=A*1.55*E.y,ph=fract(st);vec2 m=pair(floor(E.x)+floor(st));float z=fig(p,m),gz=length(vec2(fig(p+vec2(.5,0),m)-z,fig(p+vec2(0,.5),m)-z))*2.;
  float loose=E.y<.05?1.-smoothstep(0.,.35,A):max(1.-smoothstep(0.,.5,ph),smoothstep(.88,1.,ph)*.999);float x=abs(z)/max(gz,.035);
  float wd=mix(1.15,11.,loose*loose),den=mix(1.,.2,sqrt(loose));vec2 hop=vec2(0.,loose*3.*sin(A*21.));float g1=grain(p+hop+40.,1.27);
  float sand=bell(x,wd)*den;lines+=mix(C,HI,g1)*(speck(p+hop+40.,1.27,sand*.98)*(.5+.6*g1)+bell(x,.75)*(1.-loose)*.45)*o*D.x;lines+=CO*speck(p-hop+90.,1.2,.12)*smoothstep(.75,1.7,abs(z))*(1.-loose)*.42*o*D.x;
  sha+=smoothstep(3.,.0,x-1.5)*(1.-loose)*.25*o;lit(KEY*(.5+.5*sin(z*2.+A*9.)),smoothstep(.2,1.5,abs(z))*.62*o*D.z*D.x,C);}
 if(is(3.)){ /* echo: its own outline sinks inward, each one later, closer and softer */
  float ns0=nest(p);vec2 u=-dirTo(vec2(nest(p+vec2(.7,0))-ns0,nest(p+vec2(0,.7))-ns0));float in0=-ns0,mx=(6.+15.*min(E.x,1.7))*D.y;float un=.55+.6*ns(p*.06+S);
  for(int i=0;i<5;i++){float k=float(i),t=(A-k*.2)*E.y;if(t<0.)break;float far0=mx*(1.-.17*k),x=far0*(1.-exp(-t*2.6)),s=in0-x;float I=exp(-t*1.1)*(1.-.15*k)*D.x*(1.-smoothstep(1.3,1.8,A));
   wave(u,s,2.6+.3*k,4.,2.5*I*un,C);float up=.35+.65*max(dot(u,vec2(.35,.95)),0.);lines+=mix(C,HI,up)*ln(s,.55)*I*up*un*.75;sha+=bell(s+2.2,1.6)*I*.6;}}
 if(is(4.)){ /* sonar: a soft cold front, then a long warm afterglow that the dents catch. fa = way still to go to the front, so nothing has a hard side */
  float o=1.-smoothstep(1.5,2.1,A),mr=M>.5?-1.:1.;vec2 u=p-P;float r=length(u),a=atan(u.y,u.x),tu=A*5.*E.x,sw=tu*mr-1.2,df=mod(mr*(sw-a),2.*PI),fa=(2.*PI-df)*r,rg=exp(-r/(95.*D.y))*1.15*smoothstep(0.,.12,A)*o*D.x;vec2 tn=mr*vec2(-u.y,u.x)/(r+5.);
  float on=1.-smoothstep(max(tu-.9,0.),tu+.02,df),no=bell(fa,1.6+.05*r),bw=df*r,mid=smoothstep(1.,16.,r);
  float fr=max(no,exp(-bw/(5.+.1*r))*on),tl=max(no*.6,exp(-df*.42/D.y)*on*(.65+.35*exp(-df)));
  lit(tn,fr*1.5*rg*mid,CO);lit(tn*.8,tl*2.2*rg*(1.-.45*fr),C);lit(KEY,tl*(K<.5?1.15:1.6)*rg,C);dif+=mix(CO,C,.4)*fr*rg*mid*.35;
  lines+=mix(HI,vec3(.85,.95,1.),.6)*max(bell(fa,.8+.02*r),exp(-bw/(1.6+.05*r))*on)*rg*mid*(.3+.4*smoothstep(.2,.8,ns(w*.23)))*D.z;
  lines+=C*(ln(r-15.*D.y,.3)+ln(r-34.*D.y,.3)*.8+ln(r-60.*D.y,.3)*.6)*o*D.x*.2*(.4+1.6*max(no,exp(-df*1.2)*on));
  for(int i=0;i<5;i++){if(float(i)>=E.y*2.5)break;float k=float(i);vec2 c=(h2(vec2(k,S+6.))-.5)*1.65*H,z=c-P;float da=mod(mr*(sw-atan(z.y,z.x)),2.*PI),hit=step(da,abs(sw+1.2))*exp(-da*.75)*smoothstep(0.,.12,da)*o*D.x,l=length(p-c);lines+=HI*(bell(l,1.7)+bell(l-2.-da*3.2,.8)*.55*exp(-da*.8))*hit;lit((c-p)/(l+3.),bell(l,11.)*hit*1.3,C);}}
 if(is(5.)){ /* heartbeat: small P, sharp QRS, slow T; the body swells with the two sounds */
  float bt=A*1.2*E.y+.05,b=fract(bt),o=1.-smoothstep(1.9,2.1,bt);/* the two sounds share one slow swell, so even the fastest pulse never flashes */
  float pu=(smoothstep(.02,.3,b)*(1.-smoothstep(.36,.98,b))+.22*bell(b-.6,.11))*o;
  /* the trace is a welt pushed up from behind: it bends the dents, takes the light on one side and throws a shadow on the other */
  float bw=min(H.x*2.,132.),sm=K<.5?0.:1.,x=mod(q.x+bw*4.5,bw),y0=H.y*mix(.42,.3,sm),am=H.y*D.y*mix(1.,.86,sm),wd=mix(2.3,1.75,sm),wz=mix(1.35,2.5,sm);vec2 v=vec2(x,p.y-y0),kq=vec2(M>.5?-KEY.x:KEY.x,KEY.y);
  float h0=pulse(v,bw,am,wd,wz),u=x/bw,hd=b*1.75,ag=hd-u,tr=smoothstep(-.02,.13,ag)*(1.-smoothstep(.62,.98,b))*o*min(D.x,1.4);vec2 gr0=vec2(pulse(v+vec2(.6,0.),bw,am,wd,wz)-h0,pulse(v+vec2(0.,.6),bw,am,wd,wz)-h0)/.6;if(M>.5)gr0.x=-gr0.x;
  float up=smoothstep(.02,.5,h0)*tr;n=mix(n,n*.3-gr0*1.,min(up,1.));sha+=pulse(v+kq*3.4,bw,am,wd*1.1,wz)*(1.-smoothstep(.1,.7,h0))*tr*.95;
  float hp=bell((u-hd)*bw,13.)*step(hd,1.15)*o,face=max(dot(-gr0,KEY),0.);lit(KEY,up*(.5+.9*exp(-max(ag,0.)*2.2))*D.x,C);dif+=mix(C,HI,.4)*up*(face*1.9+smoothstep(.72,1.,h0)*.5)*D.x;lines+=HI*(smoothstep(.8,1.,h0)*.16+face*.5*h0)*up*D.x*(.35+D.z*.65)*(.5+.5*ns(w*.35));lines+=mix(C,HI,.5)*hp*h0*h0*.75*D.x;
  float k=dd-pu*7.;lit(g*1.,pu*exp(-dd/(5.+8.*E.x))*1.7*(.15+E.x)*D.x,C);lit(-g*sign(k),bell(k,5.)*pu*1.3*E.x*D.x,HI);sha+=(1.-pu)*exp(-dd/9.)*.45*o*min(E.x,1.);add+=C*pu*exp(-max(d,0.)/2.6)*.2*D.x*D.z*E.x*step(0.,d);}
 if(is(6.)){ /* whisper: a voice engraves fine lines along both edges */
  float o=env(A,.14,1.3,1.9),al,de,sd;if(K<.5){al=q.x;de=H.y-abs(p.y);sd=p.y<0.?0.:4.;o*=smoothstep(0.,14.,H.x-abs(p.x));}else{al=atan(p.y,q.x);al=abs(al)*H.x;de=-nest(p);sd=0.;}
  float tt=al-A*62.*E.y+sd*3.,sy=smoothstep(.3,.75,ns(vec2(tt*.045,S+sd)))*(.55+.6*ns(vec2(tt*.17,S+7.)));float am=sy*(.4+3.6*E.x)*D.y;
  if(K>.5){ /* round controls: three loose strands, each its own length, weight and pace, never closed rings */
   float a=atan(p.y,q.x),lit0=0.;for(int i=0;i<3;i++){float k=float(i),dr=k==1.?-1.:1.,sp=k<.5?.54:k<1.5?.36:.24,am=(.25+1.9*E.x)*D.y*(1.-.2*k),q0=mod(dr*(a-h1(vec2(k,S))*6.28)-A*(1.5-.35*k)*E.y,2.*PI)/(2.*PI)/sp;if(q0>1.)continue;
     float y=strand(a,k,q0,am),y1=strand(a+dr*.04,k,q0+.04/(6.283*sp),am),l=abs(de-y)/sqrt(1.+pow((y1-y)/(.04*max(H.x-y,6.)),2.)),tp=smoothstep(0.,.3,q0)*(1.-smoothstep(.72,1.,q0)),wt=tp*(.4+.6*smoothstep(.25,.7,q0))*(1.-.2*k);
     lines+=mix(HI,C,k*.35)*(ln(l,.2+.62*wt)+exp(-l/1.8)*.2*D.z)*wt*(.75+.35*min(E.x,1.))*o*D.x;sha+=bell(de-y-1.7,1.3)*wt*o*.6;lit0=max(lit0,bell(de-y,6.)*wt);}
   lit(g*.9,lit0*o*1.3*D.z*D.x,C);}
  else{for(int i=0;i<4;i++){float k=float(i);float am2=am*(.3+.32*k);vec2 z=vec2(tt*.62+k*.35,k*.45+A*3.+sd),z2=vec2(tt*.19-k*.2,k+S);
   float v0=ns(z)+.7*ns(z2),v1=ns(z+vec2(.31,0.))+.7*ns(z2+vec2(.095,0.));float y=2.5+k*1.9+am2*(v0-.35),l=abs(de-y)/sqrt(1.+am2*am2*(v1-v0)*(v1-v0)*4.);
   lines+=mix(HI,C,k*.3)*(ln(l,.5)+exp(-l/1.5)*.16*D.z)*(.14+1.2*sy)*(1.-.17*k)*o*D.x;}
  lit(g*.9,exp(-de/9.)*sy*o*1.5*D.z*D.x,C);}}
 if(is(7.)){ /* break the silence: a few cracks, done at once, that close again from their tips */
  float o=1.-smoothstep(1.2,1.7,A),len=(74.*D.y+8.)*(1.-.75*smoothstep(.8,1.65,A));vec3 k=cracks(p-P,floor(6.*E.x+.5),A*520.,len);float in1=exp(-dp/(58.*D.y))*step(dp,A*520.);
  float a1=h1(vec2(k.z,S+3.))*6.28;vec2 tl=vec2(cos(a1),sin(a1));n=mix(n,n*.55+tl*.3,min(E.y,1.)*in1*o);lit(vec2(-.35,-.8),(.25+1.15*h1(vec2(k.z,S+6.)))*E.y*in1*o*exp(-A*.7)*D.x,C);
  wave(dirTo(p-P),dp-A*190.,8.*D.y,14.,1.9*exp(-A*2.2)*D.x,HI);sha+=(k.y*.6+k.x*.5)*o;lines+=(mix(C,HI,.35+.65*exp(-dp/30.))*k.x*(.36+1.2*exp(-A*2.)))*o*D.x*1.15;lines+=C*exp(-dp/(16.*D.y))*.3*D.z*o*D.x*exp(-A*1.2);lines+=HI*k.y*.16*o*D.x;}
 if(is(8.)){ /* five voices: hum, prime, tierce, quint, nominal. Each is a ring with its own waist count; the high ones die first */
  float a=atan(p.y-P.y,q.x-(M>.5?-P.x:P.x)),fit=(K<.5?62.:H.x*1.02)*D.y;
  for(int i=0;i<5;i++){float k=float(i);if(k>=E.x)break;float f=k<.5?1.:k<1.5?2.:k<2.5?2.4:k<3.5?3.:4.,m=k<.5?2.:k<1.5?3.:k<2.5?4.:k<3.5?6.:8.;float t=A-.055*(4.-k);if(t<0.)continue;
   float I=exp(-t*(.42+.5*(f-1.))/E.y)*D.x*(1.-smoothstep(1.7,2.4,A)),R0=fit*(k<.5?1.:k<1.5?.8:k<2.5?.67:k<3.5?.52:.33)*(1.-exp(-t*9.)),wb=cos(m*a+k)*cos(t*f*7.)*(3.4-.45*k)*(K<.5?1.:.55)*min(I*1.4,1.),s=dp-R0-wb;vec3 tc=mix(C,mix(HI,CO,.45),k*.25);
   float an=.5+.5*abs(cos(m*a*.5+k*.5));lines+=tc*(ln(s,.95-.13*k)*(.45+.6*an)+exp(-abs(s)/2.2)*.2*D.z)*I*1.05;lit(-dirTo(p-P)*clamp(s/3.,-1.,1.),bell(s,5.5)*I*1.5,tc);sha+=bell(s-2.4,1.5)*I*.5;}}
 if(is(9.)){ /* closing in: pings from all sides shrink toward the press, line up and lock */
  float o=1.-smoothstep(1.65,2.2,A),fr=15.5*E.y*D.y,lock=0.;
  for(int i=0;i<5;i++){float k=float(i);if(k>=E.x)break;float t=(A-k*.13)/.78;if(t<0.)break;float z=1.-pow(1.-min(t,1.),2.6),an=k*2.4+S;vec2 c=P+vec2(cos(an),sin(an))*(1.-z)*24.;vec2 v=p-c;float s=length(v)-mix(K<.5?64.:32.,fr+k*.35,z),bl=mix(5.,.55,z*z),I=smoothstep(0.,.1,t)*(1.-.13*k)*D.x*o;
   if(t<1.)wave(-dirTo(v),-s,mix(7.,2.6,z),mix(20.,3.,z),3.*I*(1.-z*.5),C);float hold=t<1.?1.:mix(.3,1.,exp(-(t-1.)*2.5));if(k<.5)hold=max(hold,.85);lines+=mix(C,HI,z)*(bl<.7?ln(s,.6):bell(s,bl)*.6)*I*hold*(.5+.5*z);lock=max(lock,smoothstep(.75,1.05,t));}
  float ins=1.-smoothstep(fr-1.5,fr+.5,dp);lit(-(p-P)/(dp+4.),lock*ins*o*2.*D.x,HI);lit(KEY,lock*ins*o*.8*D.x,C);dark=lock*(1.-ins)*o*.55*min(D.x,1.);}
 if(is(10.)){ /* shadow of a sound: light wells up, a front takes it away and only dust is left */
  float o=1.-smoothstep(1.7,2.4,A),t=max(A-.1,0.),wob=(ns(vec2(atan(p.y-P.y,p.x-P.x)*2.+8.,S))-.5)*9.,s=dp+wob*min(dp/20.,1.)-t*88.*D.y,in1=1.-smoothstep(-3.,1.5,s),up=smoothstep(0.,.1,A);vec2 u=dirTo(p-P);
  float ah=up*(1.-in1)*(1.-smoothstep(.9,1.4,A));lit(-u*.9,ah*(.55+1.5*bell(s-5.,9.))*D.x,C);lit(KEY,ah*.8*D.x,C);dark=in1*o*E.x*.95;
  vec2 fl0=vec2(sin(A*2.+p.y*.2)*.8,-A*3.4*(1.-A*.18));vec2 gp1=p-fl0*1.;float cl=smoothstep(.3,.75,ns(p*.13+S)),g2=grain(p-fl0*.45+20.,.9);float fresh=exp(min(s,0.)/26.);
  lines+=mix(CO,HI,.35+.5*g2)*(speck(gp1+50.,1.27,(.06+.2*fresh)*E.y*(.35+cl))*(.35+.65*fresh)+speck(p-fl0*.45+20.,.9,.07*E.y*cl)*.55)*in1*o*D.x;lines+=HI*speck(gp1+50.,1.27,.6*min(E.y,1.4)*bell(s+1.5,2.6))*.8*o*D.x*up;}
 float bev=smoothstep(-3.2*G.w-.2,-.6,d),lab=K<.5?1.-smoothstep(-1.,6.,bx(p,vec2(H.x-13.,7.),4.)):1.-smoothstep(8.,15.,length(p));
 float key=dot(n,KEY);col=B*max(.6+key*.45+(sl-.5)*.55*G.y+gr*.07*G.y-.16*p.y/H.y,.12);
 col+=mix(B*2.2,C,.35)*rdg*(.03+.13*max(dot(dirTo(h.xy),-KEY),0.))*G.y;float kk=clamp(.24+key*2.1,0.,1.15);col+=mix(B*1.5,C*.55,.34)*kk*kk*.36*min(G.y,1.)*(.7+.6*h.w)*(.6+.4*G.z);vec2 ke=n-KEY*.24;col+=mix(B*2.5,HI,.45)*exp(-dot(ke,ke)*130.)*.34*h.w*G.z;
 sha=clamp(sha,0.,1.);col*=(1.-.72*sha)*(1.-dark);dif*=1.-.5*sha;
 vec3 lt=dif*.44*(.85+.3*sl)+gli*.62*G.z*(.4+.8*h.w);lt*=1.-dark;lt=lt/(1.+.55*max(lt.r,max(lt.g,lt.b)));col+=lt*mix(1.,.66,lab);float gw=glo/(1.+.7*glo);col+=C*gw*.085*D.z*(1.-dark)*(1.-.6*sha);
 float lm=min(dot(dif,vec3(.33)),1.);
 /* a beaten lip: uneven, bright where it faces the light, with a dark step inside */
 float lw=(.95+.5*ns(w*.17))*min(G.w,1.3),bt=.55+.6*ns(w*.23+7.);col*=1.-.5*bell(d+lw*2.+1.1,1.1)*min(G.w,1.);vec3 lipc=mix(B*1.8,C,clamp(.2+.5*max(dot(g,KEY),0.)+.14*max(-dot(g,KEY),0.)+lm*.5,0.,1.))*bt*(.62+.55*max(dot(g,KEY),0.)+lm*.5);col=mix(col,lipc*(1.-dark*.7),fl(-d-lw*1.7)*min(G.w,1.)*.95);
 if(K>2.5){ /* play: a bell seen from below, its clapper swinging */
  float r=length(p),a=atan(p.y,p.x),k=A>=0.?exp(-A*1.5)*smoothstep(0.,.05,A):0.,c=.5+.5*sin(r*1.5);float cn=pow(abs(cos(a-1.05)),5.)+.5*pow(abs(cos(a+.5)),9.);
  vec3 br=mix(B*1.1,C*.62,.12+.3*c+.62*cn*(.75+.25*c));br+=HI*cn*c*.13*G.z;br*=.86+.28*(sl-.5)+key*.25*G.y;float mr=H.x*.52;br=mix(br,B*(.42+.2*cn),fl(r-mr));br+=C*bell(r-mr,.9)*(.35+.4*cn+k*.35);br*=(1.-.6*sha)*(1.-dark*.85);br=br/(1.+.35*max(br.r,br.g))+lt*.42;
  float wv=mod(T*13.,H.x*.5);br+=HI*bell(r-mr-wv,2.2)*(1.-wv/(H.x*.5))*.32*W*G.x+HI*(bell(r-mr-A*60.,3.)+.5*bell(r-mr-A*60.+9.,4.))*k*.45*step(0.,A);col=mix(br,col,smoothstep(-3.2,-2.4,d));
  float sw=sin(T*2.4)*.7*W+(A>=0.?sin(A*11.)*k*.8:0.);vec2 cp=vec2(sin(sw),cos(sw))*(H.x-7.);float cd=length(p-cp);col=mix(col,B*.3,bell(length(p-cp-vec2(.8,1.4)),3.)*.7);col=mix(col,mix(C*.8,HI*1.05,bell(length(p-cp+vec2(.7,.8)),1.5)),fl(cd-2.4));add+=C*exp(-cd/3.)*.22*D.z;}
 lines=lines/(1.+.22*max(lines.r,max(lines.g,lines.b)));add+=lines*fl(d+1.6)*mix(1.,.45,lab);add+=C*gw*exp(-max(d,0.)/2.8)*step(0.,d)*.17*D.z*(1.-dark);
 add+=C*V*exp(-abs(d+.5)/1.4)*.26*D.z;
 gl_FragColor=done(col,add,d);}`;
