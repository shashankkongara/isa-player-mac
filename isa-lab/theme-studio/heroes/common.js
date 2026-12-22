/* Original hero themes. The picture is one small quad per control. */
/* The picture. One small quad per control, one program per theme. Lengths are design units (u), y points down,
   p is measured from the control's centre. Every theme fills col (its surface) and add (light that leaves it). */
const VERT = `attribute vec2 q;uniform vec2 H,O,Z;varying vec2 p;
void main(){p=q*(H+12.);vec2 s=(O+p)/Z*2.-1.;gl_Position=vec4(s.x,-s.y,0.,1.);}`;

const COMMON = `precision highp float;varying vec2 p;
uniform vec2 H,P,O,E;          /* half size, press point, place on the stage, the effect's own two dials */
uniform float K,R,T,S,V,A,F,M,W,X; /* kind 0 plate 1 cell 2 ring 3 disc 4 rail, radius, time, seed, hover, seconds since press, effect, mirror, playing, px per u */
uniform vec4 D,G,Q;            /* strength reach glow detail | rest texture shine edge | rail: at, from, landed, dragging */
uniform vec3 C,B;              /* light colour, body colour */
#define PI 3.14159265
/* smoothstep that is also defined when the edges run downwards */
float sstp(float a,float b,float x){x=clamp((x-a)/(b-a),0.,1.);return x*x*(3.-2.*x);}
#define smoothstep sstp
float h1(vec2 v){vec3 a=fract(vec3(v.xyx)*.1031);a+=dot(a,a.yzx+33.33);return fract((a.x+a.y)*a.z);}
vec2 h2(vec2 v){return vec2(h1(v),h1(v+17.3));}
float ns(vec2 v){vec2 i=floor(v),f=fract(v);f=f*f*(3.-2.*f);return mix(mix(h1(i),h1(i+vec2(1,0)),f.x),mix(h1(i+vec2(0,1)),h1(i+vec2(1,1)),f.x),f.y);}
float fbm(vec2 v){float s=0.,a=.5;for(int i=0;i<4;i++){s+=a*ns(v);v=mat2(.8,.6,-.6,.8)*v*2.03+3.1;a*=.5;}return s/.94;}
float bx(vec2 v,vec2 h,float r){vec2 q=abs(v)-h+r;return length(max(q,0.))+min(max(q.x,q.y),0.)-r;}
float sg(vec2 v,vec2 a,vec2 b){vec2 q=v-a,e=b-a;return length(q-e*clamp(dot(q,e)/dot(e,e),0.,1.));}
float bell(float x,float w){return exp(-x*x/(w*w));}
float ln(float d,float w){return clamp((w-abs(d))*X+.5,0.,1.);}
float fl(float d){return clamp(.5-d*X,0.,1.);}
float ez(float x){x=clamp(x,0.,1.);return 1.-pow(1.-x,3.);}
float env(float a,float i,float o,float e){return smoothstep(0.,i,a)*(1.-smoothstep(o,e,a));}
mat2 rot(float a){float c=cos(a),s=sin(a);return mat2(c,-s,s,c);}
vec2 vor(vec2 v){vec2 i=floor(v),f=fract(v);float a=8.,b=8.;for(int y=-1;y<2;y++)for(int x=-1;x<2;x++){vec2 g=vec2(x,y);float d=length(g+h2(i+g)-f);if(d<a){b=a;a=d;}else b=min(b,d);}return vec2(a,b-a);}
float shape(vec2 v){return bx(v,H,R);}
bool is(float n){return A>=0.&&abs(F-n)<.5;}
vec2 mp(){return M>.5?vec2(-p.x,p.y):p;}
vec4 done(vec3 col,vec3 add,float d){float c=fl(d);add*=smoothstep(11.,5.,d);add=add/(1.+.25*max(add.r,max(add.g,add.b)));vec3 o=col*c+add;return vec4(o,clamp(max(c,max(add.r,max(add.g,add.b))),0.,1.));}
`;

const SH = {};
