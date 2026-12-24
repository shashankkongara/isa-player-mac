import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
# out/h_func.html: studio features with Iron Man added (presets, finishes, saved looks, export/import, shuffle, signature, sequence, old saves)
h=open(os.path.join(OUT,'h.html')).read()
js=r'''<script>
window.addEventListener('load',function(){ setTimeout(function(){ var R=[], ok=function(n,c){ R.push((c?'PASS ':'FAIL ')+n); };
 try{ C.manual=true; cancelAnimationFrame(C.raf); var t=50; var tick=function(k){ for(var i=0;i<(k||10);i++){t+=1/30;C.tick(t);} };
  ok('opens on Iron Man', C.state.look==='im');
  ok('three themes listed', C.renderVals().themes.length===3 && C.renderVals().themes[2].name==='Iron Man');
  C.act('theme','im'); tick(); ok('theme im', C.state.look==='im');
  for(var i=0;i<6;i++){ C.act('preset',String(i)); tick(3); } ok('presets', C.ui.preset.im===5 && C.opts.im.lac==='#e6e2da');
  C.act('lac','3'); ok('lacquer swatch', C.opts.im.lac===LAC[3][1] && C.ui.preset.im===-1);
  C.act('trim','2'); ok('trim swatch', C.opts.im.trim===TRIM[2][1]);
  C.input({target:{dataset:{col:'lac'},value:'#123456'}},true); ok('custom lacquer', C.opts.im.lac==='#123456');
  for(var i=0;i<6;i++){ C.act('swatch',String(i)); tick(2);} ok('energy swatches', C.opts.im.sw===5);
  C.input({target:{dataset:{col:'theme'},value:'#ff00ff'}},true); ok('custom energy', C.opts.im.cust===1);
  C.act('opt','knob:1'); C.act('opt','region:1'); C.act('opt','idle:t'); tick(); ok('options', C.opts.im.knob===1&&C.opts.im.region===1&&C.opts.im.idle===0); C.act('opt','idle:t');
  C.act('shuffle'); tick(); ok('shuffle valid', KEYS.every(function(k){ return fxList('im',k).some(function(f){return f.id===C.opts.im.ctl[k].fx;}); }));
  C.act('signature'); ok('signature', KEYS.every(function(k){ return C.opts.im.ctl[k].fx===SIG.im[k]; }));
  C.ui.sel.im='isa'; C.act('fx','59'); C.act('copy'); C.ui.sel.im='audio'; C.act('paste'); ok('copy paste', C.opts.im.ctl.audio.fx===59);
  C.act('applyAll'); ok('apply to all', C.opts.im.ctl.full.fx===59); ok('cut effect falls back', fxOf('im','isa',58).id===50&&fxOf('im','back',51).id===50&&fxOf('im','seek',73).id===70);
  C.act('resetCtl'); ok('reset control', C.opts.im.ctl.audio.fx===SIG.im.audio);
  var nm=document.querySelector('[data-favname]'); if(nm) nm.value='Mk test'; C.act('favSave'); ok('save look', C.ui.favs[0].th==='im');
  C.act('theme','gr'); tick(); C.act('favLoad','0'); tick(); ok('load look', C.state.look==='im');
  C.ui.layout='pill'; ['pill','info','panel','capsules'].forEach(function(l){ C.act('layout',l); tick(5); }); ok('layouts', C.ui.layout==='capsules' && LAYKEYS.capsules.indexOf(C.ui.sel.im)>=0);
  var ex=C.exportText(), j=JSON.parse(ex); ok('export has im', !!j.opts.im && !!j.opts.gr && !!j.opts.dd);
  C.opts.im.out=1.5; C.importText(ex); ok('import im', C.opts.im.out!==1.5 && C.state.look==='im');
  C.importText(JSON.stringify({opts:{gr:C.defTheme('gr')}, theme:'gr'})); ok('import old gr-only', C.state.look==='gr' && !!C.opts.im);
  C.importText(JSON.stringify({opts:{im:{out:1.2, lac:'#222222', ctl:{play:{fx:999}}}}, theme:'im'})); ok('import bad fx falls back', C.opts.im.ctl.play.fx===SIG.im.play && C.opts.im.out===1.2);
  var old={v:8, look:'dd', opts:{gr:C.defTheme('gr'), dd:C.defTheme('dd')}, ui:{layout:'panel', sel:{gr:'play',dd:'isa'}, preset:{gr:1,dd:2}, favs:[]}}; var C2=new Component({}); C2.load(old);
  ok('old save loads, opens on Iron Man', C2.state.look==='im' && C2.ui.layout==='panel' && C2.ui.sel.dd==='isa' && !!C2.opts.im);
  var nw={v:8, look:'gr', opts:{gr:C.defTheme('gr'), dd:C.defTheme('dd'), im:C.defTheme('im')}, ui:{layout:'info'}}; var C3=new Component({}); C3.load(nw); ok('new save keeps chosen theme', C3.state.look==='gr');
  C.state.look='im'; C.act('seq'); for(var i=0;i<30;i++){ tick(3); } C.seqOn=false; ok('sequence runs', true);
  C.ui.reduce=1; C.resetBtns(); C.fire('isa'); tick(12); ok('reduced motion still', C.btn.isa.aT>=0); C.ui.reduce=0;
  C.act('focus'); tick(3); C.act('focus'); ['dusk','day','neon','grey'].forEach(function(b){ C.act('backdrop',b); tick(2); }); ok('backdrops focus', true);
  C.act('resetAll'); ok('reset theme', C.opts.im.lac==='#8e1418');
  var rv=C.renderVals(); ok('template has finish rows', rv.lacSw.length===6 && rv.trimSw.length===6 && rv.finStyle==='');
 }catch(e){ R.push('ERROR '+e+' '+(e.stack||'').split('\n').slice(0,3).join(' / ')); }
 var p=document.createElement('pre'); p.textContent='OUT:'+JSON.stringify(R); document.body.appendChild(p); },80); });
</script>'''
open(os.path.join(OUT,'h_func.html'),'w').write(h.replace('</body>',js+'</body>',1))
