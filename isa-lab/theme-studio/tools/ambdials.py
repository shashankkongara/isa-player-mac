import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
# out/h_amb.html: each theme-wide (ambient) dial at its lowest vs highest, at rest, over the whole bar
h=open(os.path.join(OUT,'h.html')).read()
js=r'''<script>
function shot(th,lay,set,tt){ var RM=Math.random; Math.random=mulberry(42); try{ C.manual=true; cancelAnimationFrame(C.raf); C.opts[th]=C.defTheme(th); set(C.opts[th]); C.state.look=th; C.ui.layout=lay; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.t=1337; C.kx=null; C.ptr=null; C.hov=null; C.imPow=1; C.imChase=0; C.imSurge=0; C.imLastT=null;
 var t=50; C.last=0; var rg=C.renderGL; C.renderGL=function(){}; for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);} C.renderGL=rg; C.renderGL(false,C.T);
 var d=C.dpr, y0=Math.round(430*d), h=Math.round(170*d), w=C.vis.width; var cv=document.createElement('canvas'); cv.width=w; cv.height=h; var x=cv.getContext('2d'); x.drawImage(C.glc,0,y0,w,h,0,0,w,h); return x.getImageData(0,0,w,h).data; } finally{ Math.random=RM; } }
function dif(a,b){var s=0,n=0,ar=0;for(var i=0;i<a.length;i+=16){var q=Math.abs(a[i]-b[i])+Math.abs(a[i+1]-b[i+1])+Math.abs(a[i+2]-b[i+2]);s+=q;n++;if(q>24)ar++;}return [+(s/n).toFixed(2),ar];}
window.addEventListener('load',function(){ setTimeout(function(){ var out={}, th='im';
 ['info','pill'].forEach(function(lay){ GSL[th].forEach(function(g){ var r=[]; [1.2,3.7].forEach(function(tt){ var a=shot(th,lay,function(o){o[g[0]]=g[2];},tt), b=shot(th,lay,function(o){o[g[0]]=g[3];},tt); r.push(dif(a,b)); }); out[lay+':'+g[0]]=r; });
  [['knob',0,1],['region',0,1],['idle',0,1]].forEach(function(g){ var a=shot(th,lay,function(o){o[g[0]]=g[1];},1.2), b=shot(th,lay,function(o){o[g[0]]=g[2];},1.2); out[lay+':opt:'+g[0]]=dif(a,b); }); });
 var p=document.createElement('pre'); p.textContent='OUT:'+JSON.stringify(out); document.body.appendChild(p); },60); });
</script>'''
open(os.path.join(OUT,'h_amb.html'),'w').write(h.replace('</body>',js+'</body>',1))
