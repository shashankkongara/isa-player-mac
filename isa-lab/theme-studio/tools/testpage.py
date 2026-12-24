import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out');os.makedirs(OUT,exist_ok=True)
# out/h_test.html: one chosen moment, for shot.sh (see there for the hash)
h=open(os.path.join(OUT,'h.html')).read()
hook=r'''<script>
document.fonts.ready.then(function(){ setTimeout(function(){
 var h=decodeURIComponent(location.hash.slice(1)); if(!h) return;
 var a=h.split('|'); var th=a[0], act=a[1]||'rest', key=a[2]||'', tt=parseFloat(a[3]||'0');
 C.manual=true; cancelAnimationFrame(C.raf);
 C.ui.focus=0; C.ui.reduce=0; C.ui.backdrop='dusk'; C.opts={gr:C.defTheme('gr'),dd:C.defTheme('dd'),im:C.defTheme('im')};
 if(a[5]==='paused') C.state.playing=false;
 C.state.look=th;
 if(a[6]){ a[6].split(',').forEach(function(kv){ var q=kv.split('='), v=q[1]||''; var p=v.split(':'); var o=C.opts[th];
   if(q[0]==='lay') C.ui.layout=v; else if(q[0]==='bd') C.ui.backdrop=v; else if(q[0]==='focus') C.ui.focus=1; else if(q[0]==='rm') C.ui.reduce=1; else if(q[0]==='sel') C.ui.sel[th]=v;
   else if(q[0]==='fx') o.ctl[p[0]].fx=parseFloat(p[1]); else if(q[0]==='c') o.ctl[p[0]][p[1]]=parseFloat(p[2]);
   else if(q[0]==='s'){ var c=o.ctl[p[0]], f=fxOf(th,p[0],c.fx); if(!c.sp[f.id]) c.sp[f.id]=f.sp.map(function(x){return x[1]}); c.sp[f.id][parseInt(p[1])]=parseFloat(p[2]); }
   else if(q[0]==='g') o[p[0]]=parseFloat(p[1]); else if(q[0]==='pre'){ C.act('preset',p[0]); } else if(q[0]==='sw'){ o.sw=parseInt(v); } else if(q[0]==='cc'){ o.cust=1; o.cc='#'+v; } }); }
 C.setState({rev:1}); C.size(); C.measure();
 var t=10, rg=C.renderGL; C.renderGL=function(){};
 function step(sec){ var n=Math.round(sec*60); for(var i=0;i<n;i++){ t+=1/60; C.tick(t);} }
 C.last=0; step(1.2); C.measure();
 function center(k){var r=C.rects[k];return {x:r.x+r.w/2,y:r.y+r.h*.55};}
 if(act==='hover'){ var p=center(key); if(a[4]) p.x=C.rects[key].x+parseFloat(a[4]); C.ptr=p; C.hov=key; step(tt); }
 else if(act==='press'){ var p=center(key); if(a[4]) p.x=C.rects[key].x+parseFloat(a[4]); C.ptr=p; C.hov=key; step(.4); C.fire(key); step(tt); }
 else if(act==='click'){ C.ptr=null; C.hov=null; C.fire(key); step(tt); }
 else if(act==='prev'){ C.ptr=null; C.hov=null; C.preview(key); step(tt); }
 else if(act==='seek'){ var r=C.rects.seek, y=r.y+r.h/2, x0=C.kx, x1=r.x+r.w*parseFloat(key); C.drag=true; var n=Math.round(tt*60), nst=Math.round(n*(a[4]?parseFloat(a[4]):1)); for(var i=0;i<nst;i++){ var x=x0+(x1-x0)*easeInOut(i/n); C.ptr={x:x,y:y}; C.seekTo(x,false); t+=1/60; C.tick(t);} }
 else if(act==='land'){ var r=C.rects.seek, y=r.y+r.h/2, x0=C.kx, x1=r.x+r.w*parseFloat(key); C.drag=true; C.dragFrom=C.t; var n=Math.round(tt*60); for(var i=0;i<n;i++){ var x=x0+(x1-x0)*easeInOut(i/n); C.ptr={x:x,y:y}; C.seekTo(x,false); t+=1/60; C.tick(t);} C.pup({}); C.ptr=null; step(parseFloat(a[4]||'0.3')); }
 else if(act==='jump'){ C.ptr=null; var to=parseFloat(key)*DUR; C.startTrail(C.t, to); C.t=to; step(tt); }
 else step(tt);
 C.measure(); C.renderGL=rg; t+=1/60; C.tick(t); var G=C.state.look==='gr', TT=C.T, fimg=C.fr.getContext('2d').getImageData(0,0,C.fr.width,C.fr.height); var nn=0; (function again(){ C.renderGL(G,TT); C.fctx.putImageData(fimg,0,0); if(++nn<8) requestAnimationFrame(again); })();
 document.title='DONE';
}, 50); });
</script></body>'''
open(os.path.join(OUT,'h_test.html'),'w').write(h.replace('</body>',hook,1) if '</body>' in h else h+hook)
