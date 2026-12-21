import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out');os.makedirs(OUT,exist_ok=True)
h=open(OUT+'/h.html').read()
hook=r'''<script>
document.fonts.ready.then(function(){ setTimeout(function(){
 var spec=decodeURIComponent(location.hash.slice(1)).split(';').filter(Boolean); var cols=4, tw=340, th=230;
 var sheet=document.createElement('canvas'); var rows=Math.ceil(spec.length/cols); sheet.width=cols*tw; sheet.height=rows*th; sheet.style.cssText='position:fixed;left:0;top:0;z-index:99;width:'+cols*tw+'px;height:'+rows*th+'px;background:#000';
 var sx=sheet.getContext('2d'); sx.fillStyle='#000'; sx.fillRect(0,0,sheet.width,sheet.height);
 C.manual=true; cancelAnimationFrame(C.raf);
 spec.forEach(function(s,n){ var p=s.split(':'), T=p[0], lay=p[1], k=p[2], fx=parseFloat(p[3]), tt=parseFloat(p[4]), mods=p.slice(5);
  var RM=Math.random; Math.random=mulberry(42);
  C.opts[T]=C.defTheme(T); C.state.look=T; C.ui.layout=lay; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.t=1337; C.kx=null; C.ptr=null; C.hov=null; C.vol=.7;
  var c=C.opts[T].ctl[k]; c.fx=fx; var mode=''; mods.forEach(function(m){ var q=m.split('='); if(q[0]==='mode'){ mode=q[1]; return; } if(/^s\d$/.test(q[0])){ var f=fxOf(T,k,fx); c.sp[f.id]=f.sp.map(function(x){return x[1]}); c.sp[f.id][parseInt(q[0].slice(1))]=parseFloat(q[1]); } else c[q[0]]=parseFloat(q[1]); });
  var t=50; C.last=0; var rg=C.renderGL; C.renderGL=function(){}; for(var i=0;i<30;i++){t+=1/60;C.tick(t);} if(mode){ var sr=C.rects.seek, dps=320/sr.w*DUR; C.ptr={x:C.kx,y:sr.y+sr.h/2}; C.drag=true; C.dragFrom=C.t; var nd=mode==='land'?24:Math.round(tt*60); for(var i=0;i<nd;i++){C.t=Math.min(DUR,C.t+dps/60); C.ptr.x=C.kx; t+=1/60; C.tick(t);} if(mode==='land'){ C.pup({}); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} } } else { C.preview(k); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} } C.renderGL=rg; C.renderGL(T==='gr',C.T);
  var g=C.geo(k)||{cx:680,cy:480}; if(k==='seek') g={cx:C.kx,cy:g.cy}; var d=C.dpr, Z=(window.ZOOM||1), cw=300/Z, ch=200/Z; var x0=Math.round((g.cx-cw/2)*d), y0=Math.round((g.cy-ch*(Z>1?.6:.68))*d);
  var ox=(n%cols)*tw, oy=Math.floor(n/cols)*th; sx.drawImage(C.glc,x0,y0,cw*d,ch*d,ox+20,oy,300,200); sx.drawImage(C.fr,x0,y0,cw*d,ch*d,ox+20,oy,300,200);
  sx.fillStyle='#fff'; sx.font='600 13px Inter, sans-serif'; var f=fxOf(T,k,fx); sx.fillText((T==='gr'?'GR ':'DD ')+NAMES[k]+' · '+f.name+(mods.length?' · '+mods.join(' ').replace('mode=',''):''), ox+22, oy+th-12);
  Math.random=RM; });
 document.body.appendChild(sheet); var sv=new URLSearchParams(location.search).get('save'); if(sv){ fetch('/save/'+sv+'.png',{method:'POST',body:sheet.toDataURL('image/png')}).then(function(){document.title='SAVED';}); } else document.title='DONE';
}, 50); });
</script></body>'''
open(OUT+'/h_sheet.html','w').write(h.replace('</body>',hook,1))
open(OUT+'/h_sheetz.html','w').write(h.replace('</body>','<script>window.ZOOM=2.4</script>'+hook,1))
