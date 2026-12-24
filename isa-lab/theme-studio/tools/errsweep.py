import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
# out/h_err.html: every theme x layout x control x effect is fired and run for a moment, in normal and reduced motion; any exception or GL error is listed
h=open(os.path.join(OUT,'h.html')).read()
js=r'''<script>
var ERRS=[]; window.addEventListener('error',function(e){ERRS.push('window: '+e.message);});
window.addEventListener('load',function(){ setTimeout(function(){ var n=0, th0=location.hash.slice(1)||'gr dd im';
 C.manual=true; cancelAnimationFrame(C.raf); var gl=C.gl;
 th0.split(' ').forEach(function(th){ LAYOUTS.forEach(function(L){ [0,1].forEach(function(red){
  C.opts[th]=C.defTheme(th); C.state.look=th; C.ui.layout=L.id; C.ui.reduce=red; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); var t=50; C.last=0;
  LAYKEYS[L.id].forEach(function(k){ fxList(th,k).forEach(function(f){ try{ C.opts[th].ctl[k].fx=f.id; C.ui.sel[th]=k; C.renderVals(); C.preview(k); if(k==='seek'){C.drag=true;C.ptr={x:C.rects.seek.x+C.rects.seek.w*.7,y:C.rects.seek.y+10};C.seekTo(C.ptr.x,false);}
     for(var i=0;i<14;i++){t+=1/30;C.tick(t);} C.drag=false; C.pup({}); for(var i=0;i<6;i++){t+=1/30;C.tick(t);} var e=gl?gl.getError():0; if(e) ERRS.push(th+' '+L.id+' '+k+' '+f.id+' gl '+e);
     var px=new Uint8Array(4); if(gl){ gl.readPixels(10,10,1,1,gl.RGBA,gl.UNSIGNED_BYTE,px); } n++; }catch(x){ ERRS.push(th+' '+L.id+' '+k+' fx'+f.id+' rm'+red+': '+x+' '+(x.stack||'').split('\n')[1]); } }); }); }); }); });
 ['preset','swatch','lac','trim','opt'].forEach(function(a){}); 
 var p=document.createElement('pre'); p.textContent='OUT:'+JSON.stringify({combos:n,errors:ERRS.slice(0,40),count:ERRS.length}); document.body.appendChild(p); },60); });
</script>'''
open(os.path.join(OUT,'h_err.html'),'w').write(h.replace('</body>',js+'</body>',1))
