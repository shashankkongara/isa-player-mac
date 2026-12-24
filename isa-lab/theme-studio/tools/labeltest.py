import os
# out/h_lab.html: for every Iron Man button effect on a plate, a ring, a pill cell and a panel cell, over time:
#  lab  = how bright the picture gets behind the label (90th percentile luminance in the label box, rest -> worst moment)
#  out  = pixels outside the allowed margin that the effect lights (luminance rise > .08 vs rest)
#  o3   = pixels beyond the control plus 3 px that the effect brightens by more than .03 (a hard edge for streaks and jets)
#  nb   = pixels inside any OTHER control (plus 1 px) that the effect lights (rise > .04): neighbours must never be touched
#  The margin alone missed light landing on a neighbour that sits closer than the margin (round 3 unibeam), hence nb, and finer time samples.
#  cr   = worst WCAG contrast of white label text over the canvas behind the label box (95th percentile relative luminance); must stay >= 4.5.
#         Round 5: effects may light the label zone in saturated colour, so cr replaces lab as the pass rule (lab is still reported).
#  plus how different every pair of effects looks on the 42 px cell (mean abs difference of the frames at .15 and .4 s)
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
h=open(OUT+'/h.html').read()
hook=r'''<script>
document.fonts.ready.then(function(){ setTimeout(function(){
 var th='im', red=location.hash.indexOf('rm')>=0, SH=[['plate','info','isa',11],['ring','info','settings',7],['cell','pill','subs',4.5],['pcell','panel','speed',4.5],['disc','info','play',3],['dpill','pill','play',3],['dpanel','panel','play',3],['dcaps','capsules','play',3]], TS=[.03,.06,.09,.12,.15,.18,.22,.25,.3,.35,.42,.5,.6,.7,.8,.9,1.05,1.2,1.4];
 C.manual=true; cancelAnimationFrame(C.raf); var res={}, cellF={};
 function frame(lay,k,fx,tt){ var RM=Math.random; Math.random=mulberry(42); C.opts[th]=C.defTheme(th); C.state.look=th; C.state.playing=true; C.ui.layout=lay; C.ui.reduce=red?1:0; C.ui.focus=0; C.setState({rev:1}); C.size(); C.measure(); C.resetBtns(); C.T=5; C.clock=5; C.kx=null; C.ptr=null; C.hov=null;
  if(fx>=0) C.opts[th].ctl[k].fx=fx; var t=50; C.last=0; var rg=C.renderGL; C.renderGL=function(){}; for(var i=0;i<20;i++){t+=1/60;C.tick(t);}
  if(fx>=0) C.preview(k); for(var i=0;i<Math.round(tt*60);i++){t+=1/60;C.tick(t);}
  C.renderGL=rg; C.renderGL(false,C.T); var cv=document.createElement('canvas'); cv.width=C.glc.width; cv.height=C.glc.height; var x=cv.getContext('2d'); x.drawImage(C.glc,0,0); x.drawImage(C.fr,0,0); Math.random=RM;
  var nbs=[]; for(var kk in C.rects){ if(kk!==k&&kk!=='seek'&&C.rects[kk]&&C.rects[kk].w>0) nbs.push({x:C.rects[kk].x,y:C.rects[kk].y,w:C.rects[kk].w,h:C.rects[kk].h,k:kk}); } return {d:x.getImageData(0,0,cv.width,cv.height).data, w:cv.width, s:C.glc.width/C.W, r:C.rects[k], g:C.geo(k), nbs:nbs}; }
 function L(d,i){ return (.3*d[i]+.55*d[i+1]+.15*d[i+2])/255; }
 function lin(v){ v/=255; return v<=.04045?v/12.92:Math.pow((v+.055)/1.055,2.4); }
 function RL(d,i){ return .2126*lin(d[i])+.7152*lin(d[i+1])+.0722*lin(d[i+2]); }
 var only=(location.hash.match(/sh=(\w+)/)||[])[1]; SH.filter(function(q){return !only||q[0]===only;}).forEach(function(sh){ var rest=frame(sh[1],sh[2],-1,.3), r=rest.r, s=rest.s, lb=sh[0].charAt(0)==='d'?[r.x+r.w*.33,r.y+r.h*.33,r.x+r.w*.67,r.y+r.h*.67]:(r.lb||[r.x,r.y,r.x+r.w,r.y+r.h]), mg=sh[3];
  function p90(F){ var v=[]; for(var y=Math.floor(lb[1]*s);y<lb[3]*s;y++)for(var x=Math.floor(lb[0]*s);x<lb[2]*s;x++)v.push(L(F.d,(y*F.w+x)*4)); v.sort(); return v[Math.floor(v.length*.5)]||0; }
  function p95r(F){ var v=[]; for(var y=Math.floor(lb[1]*s);y<lb[3]*s;y++)for(var x=Math.floor(lb[0]*s);x<lb[2]*s;x++)v.push(RL(F.d,(y*F.w+x)*4)); v.sort(function(a,b){return a-b;}); return v[Math.floor(v.length*.95)]||0; }
  var rl=p90(rest); /* lab is now the rise over the unpressed frame at the same time */ res[sh[0]+':rest']=+rl.toFixed(3);
  fxList(th,sh[2]).map(function(f){return f.id;}).forEach(function(fx){ var cr=99,crt=0,worst=0,wt=0,outN=0,ot=0,nbN=0,nt=0,nk='',o3N=0,o3t=0;
   TS.forEach(function(tt){ var F=frame(sh[1],sh[2],fx,tt), R0=frame(sh[1],sh[2],-1,tt); var q=p90(F)-p90(R0); if(q>worst){worst=q;wt=tt;} var c2=1.05/(p95r(F)+.05); if(c2<cr){cr=c2;crt=tt;}
    var n=0, n3=0, x0=Math.floor((r.x-40)*s), x1=Math.ceil((r.x+r.w+40)*s), y0=Math.floor((r.y-30)*s), y1=Math.ceil((r.y+r.h+30)*s);
    for(var y=Math.max(0,y0);y<y1;y+=1)for(var x=Math.max(0,x0);x<x1;x+=1){ var cx=x/s, cy=y/s; var dx=Math.max(r.x-cx,0,cx-r.x-r.w), dy=Math.max(r.y-cy,0,cy-r.y-r.h); var hd=Math.hypot(dx,dy); if(hd<=3) continue; var i=(y*F.w+x)*4; var rise=L(F.d,i)-L(R0.d,i); if(rise>.03) n3++; if(hd<=mg) continue; if(rise>.08) n++; }
    if(n>outN){outN=n;ot=tt;} if(n3>o3N){o3N=n3;o3t=tt;}
    var m=0,mk=''; F.nbs.forEach(function(q){ var m0=m; if(q.x>r.x+r.w+60||q.x+q.w<r.x-60||q.y>r.y+r.h+60||q.y+q.h<r.y-60) return; if(q.x<=r.x&&q.x+q.w>=r.x+r.w&&q.y<=r.y&&q.y+q.h>=r.y+r.h) return;
     for(var y=Math.max(0,Math.floor((q.y+1)*s));y<(q.y+q.h-1)*s;y++)for(var x=Math.max(0,Math.floor((q.x+1)*s));x<(q.x+q.w-1)*s;x++){ var cx=x/s,cy=y/s; if(cx>=r.x-1&&cx<=r.x+r.w+1&&cy>=r.y-1&&cy<=r.y+r.h+1) continue; var i=(y*F.w+x)*4; if(L(F.d,i)-L(R0.d,i)>.025) m++; } if(m>m0) mk+=q.k+' '; });
    if(m>nbN){nbN=m;nt=tt;nk=mk;}
    if(sh[0]==='cell'&&(tt===.18||tt===.35)){ var v=[]; for(var y=Math.floor((r.y-6)*s);y<(r.y+r.h+6)*s;y++)for(var x=Math.floor((r.x-6)*s);x<(r.x+r.w+6)*s;x++){var i=(y*F.w+x)*4; v.push(F.d[i],F.d[i+1],F.d[i+2]);} cellF[fx]=(cellF[fx]||[]).concat(v); } });
   res[sh[0]+':'+fx]={cr:+cr.toFixed(2),crt:crt,lab:+worst.toFixed(3),lt:wt,out:outN,ot:ot,nb:nbN,nt:nt,nk:nk,o3:o3N,o3t:o3t}; }); });
 var pairs=[]; if(cellF[50]) for(var a=50;a<=63;a++)for(var b=a+1;b<=63;b++){ var A=cellF[a],B=cellF[b],sm=0; if(!A||!B) continue; for(var i=0;i<A.length;i++)sm+=Math.abs(A[i]-B[i]); pairs.push([a,b,+(sm/A.length).toFixed(2)]); } pairs.sort(function(p,q){return p[2]-q[2];});
 res.pairs=pairs.slice(0,12);
 var pr=document.createElement('pre'); pr.textContent='OUT:'+JSON.stringify(res); document.body.appendChild(pr);
}, 50); });
</script></body>'''
open(OUT+'/h_lab.html','w').write(h.replace('</body>',hook,1))
