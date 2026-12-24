import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out');os.makedirs(OUT,exist_ok=True)
# builds out/h_dials.html: measures every visible dial (min vs max) for one theme+control, writes JSON into <pre id=OUT>
h=open(os.path.join(OUT,'h.html')).read()
js=r'''<script>
function shot(th,lay,k,fxid,mod,tt,nop){ var RM=Math.random; Math.random=mulberry(42);
 try{ C.manual=true; cancelAnimationFrame(C.raf); C.opts[th]=C.defTheme(th); C.state.look=th; C.ui.layout=lay; C.ui.reduce=0; C.ui.focus=0; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.t=1337; C.kx=null; C.ptr=null; C.hov=null; C.vol=.7; C.volSweep=null; C.parts.length=0;
 var c=C.opts[th].ctl[k]; c.fx=fxid; c.idle=0; C.opts[th].idle=0; if(mod) mod(c); var t=50; C.last=0; if(k!=='seek'&&k!=='volS') C.hov=k; var rg=C.renderGL; C.renderGL=function(){};
 for(var i=0;i<30;i++){t+=1/60;C.tick(t);} if(!nop) C.preview(k); var n=Math.round(tt*60); for(var i=0;i<n;i++){t+=1/60;C.tick(t);} C.renderGL=rg; C.renderGL(th==='gr', C.T);
 var np=C.parts.length, ns=C.parts.filter(function(p){return (p.g===2||p.g===9)&&p.age>=0}).length;
 var g=C.geo(k)||{cx:680,cy:480}; if(k==='seek') g={cx:C.kx,cy:g.cy}; var d=C.dpr; var x0=Math.max(0,Math.round((g.cx-150)*d)), y0=Math.max(0,Math.round((g.cy-110)*d)), w=Math.min(C.vis.width-x0,Math.round(300*d)), h=Math.min(C.vis.height-y0,Math.round(200*d));
 var cv=document.createElement('canvas'); cv.width=w; cv.height=h; var x=cv.getContext('2d'); x.drawImage(C.glc,x0,y0,w,h,0,0,w,h); x.drawImage(C.fr,x0,y0,w,h,0,0,w,h); return {px:x.getImageData(0,0,w,h).data,np:np,ns:ns}; } finally { Math.random=RM; } }
function dif(a,b){var s=0,n=0;for(var i=0;i<a.length;i+=8){s+=Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2]);n++}return s/n;}
function area(a,b){var n=0;for(var i=0;i<a.length;i+=8){if(Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2])>36)n++}return n;}
function run(th,k,lay){ var out={}; C.state.look=th; C.ui.sel[th]=k; var fam=k==='seek'||k==='volS'?0:1;
 fxList(th,k).forEach(function(f){ C.ui.layout=lay; C.setState({rev:1}); C.size(); C.measure(); var D=[['str','c']]; C.dialsShown(th,k,f).forEach(function(n){ D.push([n, typeof n==='number'?'s':'c']); });
  var T=[.15,.4,.8,1.6,2.4], res={};
  D.forEach(function(d){ var mn,mx,nm; if(d[1]==='c'){var cd=CD[d[0]]; mn=cd[2]; mx=cd[3]; nm=cd[0];} else {var s=f.sp[d[0]]; mn=s[2]; mx=s[3]; nm=s[0];}
   var set=function(v){return function(c){ if(d[1]==='c') c[d[0]]=v; else { c.sp[f.id]=f.sp.map(function(x){return x[1]}); c.sp[f.id][d[0]]=v; } }};
   var best={df:0,ar:1,sp:'-',name:nm}; T.forEach(function(tt){ if(tt>f.win*1.6+.3) return; var a=shot(th,lay,k,f.id,set(mn),tt), b=shot(th,lay,k,f.id,set(mx),tt); var bb=shot(th,lay,k,f.id,null,tt,true).px; var df=dif(a.px,b.px), A=area(a.px,bb), B=area(b.px,bb), ar=Math.max(A,B)/Math.max(30,Math.min(A,B));
     if(df>best.df) best.df=+df.toFixed(2); if(ar>best.ar) best.ar=+ar.toFixed(2); if(d[0]==='sparks'){ var r=(b.ns+1)/(a.ns+1); if(best.sp==='-'||r>best.sp) best.sp=+r.toFixed(2);} });
   res[d[0]]=best; }); out[f.id]=res; });
 return out; }
window.addEventListener('load',function(){ setTimeout(function(){ var a=location.hash.slice(1).split('|'); var o; try{ o=run(a[0],a[1],a[2]); }catch(e){ o={err:''+e+' '+e.stack}; } var p=document.createElement('pre'); p.id='OUT'; p.textContent='OUT:'+JSON.stringify(o); document.body.appendChild(p); },300); });
</script>'''
open(os.path.join(OUT,'h_dials.html'),'w').write(h.replace('</body>',js+'</body>',1))
