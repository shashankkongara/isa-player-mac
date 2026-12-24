import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out');os.makedirs(OUT,exist_ok=True)
h=open(OUT+'/h.html').read()
hook=r'''<script>
document.fonts.ready.then(function(){ setTimeout(function(){
 var spec=[], out={};
 ['gr','dd','im'].forEach(function(T){ ['isa','seek','volS'].forEach(function(k){ fxList(T,k).forEach(function(f){ var IMT={50:.2,51:.42,52:.36,53:.2,54:.4,55:.45,56:.32,57:.25,58:.42,59:.36,60:.55,61:.3,62:.3,63:.45,80:.2,81:.3,82:.3}; spec.push([T,'info',k,f.id,(T==='im'&&IMT[f.id])?IMT[f.id]:Math.max(.25,f.win*.35)].join(':')); }); }); });
 C.manual=true; cancelAnimationFrame(C.raf);
 var cv=document.createElement('canvas'); cv.width=240; cv.height=80; var x=cv.getContext('2d');
 spec.forEach(function(s){ var p=s.split(':'), T=p[0], lay=p[1], k=p[2], fx=parseFloat(p[3]), tt=parseFloat(p[4]);
  var RM=Math.random; Math.random=mulberry(42);
  C.opts[T]=C.defTheme(T); C.state.look=T; C.ui.layout=lay; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.t=1337; C.kx=null; C.ptr=null; C.hov=null; C.vol=.7;
  var c=C.opts[T].ctl[k]; c.fx=fx; var t=50; C.last=0; var rg=C.renderGL; C.renderGL=function(){}; for(var i=0;i<30;i++){t+=1/60;C.tick(t);} C.preview(k); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} C.renderGL=rg; C.renderGL(T==='gr',C.T);
  var g=C.geo(k)||{cx:680,cy:480}; if(k==='seek') g={cx:C.kx-40,cy:g.cy}; if(k==='volS') g={cx:g.cx,cy:g.cy}; var d=C.dpr, cw=150, ch=50; var x0=Math.round((g.cx-cw/2)*d), y0=Math.round((g.cy-ch*.58)*d);
  x.fillStyle='#000'; x.fillRect(0,0,240,80); x.drawImage(C.glc,x0,y0,cw*d,ch*d,0,0,240,80); x.drawImage(C.fr,x0,y0,cw*d,ch*d,0,0,240,80);

  out[T+':'+k+':'+fx]=cv.toDataURL('image/jpeg',.8); Math.random=RM; });
 var pr=document.createElement('pre'); pr.textContent='OUT:'+JSON.stringify(out); document.body.appendChild(pr);
}, 50); });
</script></body>'''
open(OUT+'/h_thumb2.html','w').write(h.replace('</body>',hook,1))
