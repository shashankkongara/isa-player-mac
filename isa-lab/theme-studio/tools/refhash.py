import os
# out/h_ref.html: renders many fixed moments (seeded) and prints a checksum of every frame (GL canvas + front canvas). Used to prove a theme did not change.
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
h=open(OUT+'/h.html').read()
hook=r'''<script>
document.fonts.ready.then(function(){ setTimeout(function(){
 var th=decodeURIComponent(location.hash.slice(1))||'gr'; var spec=[];
 LAYOUTS.forEach(function(L){ spec.push([L.id,'rest','',0,0]); spec.push([L.id,'hover','isa',0,.5]); LAYKEYS[L.id].forEach(function(k){ if(k!=='seek') spec.push([L.id,'press',k,-1,.4]); }); spec.push([L.id,'drag','seek',-1,.5]); spec.push([L.id,'land','seek',-1,.35]); });
 ['isa:info','subs:pill','back:capsules','play:info','audio:capsules'].forEach(function(s){ var p=s.split(':'); fxList(th,p[0]).forEach(function(f){ [.15,.6].forEach(function(t){ spec.push([p[1],'press',p[0],f.id,t]); }); }); });
 fxList(th,'seek').forEach(function(f){ spec.push(['pill','land','seek',f.id,.3]); spec.push(['info','drag','seek',f.id,.4]); });
 fxList(th,'volS').forEach(function(f){ spec.push(['info','press','volS',f.id,.3]); });
 C.manual=true; cancelAnimationFrame(C.raf); var out={};
 spec.forEach(function(s){ var lay=s[0], mode=s[1], k=s[2], fx=s[3], tt=s[4]; var RM=Math.random; Math.random=mulberry(42);
  C.opts[th]=C.defTheme(th); C.state.look=th; C.state.playing=true; C.ui.layout=lay; C.ui.reduce=0; C.ui.focus=0; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.t=1337; C.kx=null; C.ptr=null; C.hov=null; C.vol=.7; C.volSweep=null; C.drag=false; C.dgI=0; C.vel=0; C.rot=0; C.acc=0; C.frame=0; C.seekH=0; C.volDrag=0; C.volMove=0; C.dgDir=1; C.muted=false; C.state.fillOn=true;
  if(k && fx>=0) C.opts[th].ctl[k].fx=fx; var t=50; C.last=0; var rg=C.renderGL; C.renderGL=function(){};
  for(var i=0;i<30;i++){t+=1/60;C.tick(t);}
  if(mode==='hover'){ var r=C.rects[k]; if(r){ C.ptr={x:r.x+r.w*.4,y:r.y+r.h/2}; C.hov=k; } for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} }
  else if(mode==='press'){ C.preview(k); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} }
  else if(mode==='drag'||mode==='land'){ var sr=C.rects.seek, dps=320/sr.w*DUR; C.ptr={x:C.kx,y:sr.y+sr.h/2}; C.drag=true; C.dragFrom=C.t; var nd=mode==='land'?24:Math.round(tt*60); for(var i=0;i<nd;i++){C.t=Math.min(DUR,C.t+dps/60); C.ptr.x=C.kx; t+=1/60; C.tick(t);} if(mode==='land'){ C.pup({}); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} } C.drag=false; }
  C.renderGL=rg; C.renderGL(th==='gr',C.T);
  var a=C.glc.getContext('webgl').canvas; var cv=document.createElement('canvas'); cv.width=C.glc.width; cv.height=C.glc.height; var x=cv.getContext('2d'); x.drawImage(C.glc,0,0); x.drawImage(C.fr,0,0); var d=x.getImageData(0,0,cv.width,cv.height).data;
  var hsh=2166136261>>>0; for(var j=0;j<d.length;j+=4){ hsh=Math.imul(hsh^(d[j]|(d[j+1]<<8)|(d[j+2]<<16)),16777619)>>>0; }
  out[s.join(':')]=hsh; Math.random=RM; });
 var pr=document.createElement('pre'); pr.textContent='OUT:'+JSON.stringify(out); document.body.appendChild(pr);
}, 50); });
</script></body>'''
open(OUT+'/h_ref.html','w').write(h.replace('</body>',hook,1))
