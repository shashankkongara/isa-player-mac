import os
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out');os.makedirs(OUT,exist_ok=True)
# Puts src/ together: out/Main.dc.html (the design canvas page) and out/h.html (opens in any browser).
r=lambda f:open(os.path.join(ROOT,'src',f)).read()
t=os.path.join(ROOT,'src','thumbs.js')   # small pictures of the effects; made by thumbs.sh, not in the repo
js=r('la.js')+(r('thumbs.js') if os.path.exists(t) else 'var THUMBS = {};\n')+r('lb.js')+r('lc.js')+r('ld.js')+r('le.js')
assert '/*FS*/' in js
js=js.replace('/*FS*/',r('fs.glsl').replace('void main(){',r('im.glsl')+'\nvoid main(){',1).replace('`',''))
page=r('head.html')+'<style>\n'+r('style.css')+'\n</style>\n</helmet>\n'+r('body.html')+'\n</x-dc>\n<script type="text/x-dc" data-dc-script data-props=\'{"$preview":{"width":1440,"height":1990}}\'>\n'+js+'\n</script>\n</body>\n</html>\n'
open(os.path.join(OUT,'Main.dc.html'),'w').write(page)
import json
t=page
head=t.split('<helmet>')[1].split('</helmet>')[0]
body=t.split('</helmet>')[1].split('</x-dc>')[0]
js=t.split('data-props=\'{"$preview":{"width":1440,"height":1990}}\'>')[1].split('</script>')[0]
tpl=json.dumps(body)
html=f"""<!doctype html><html><head><meta charset="utf-8">{head}</head><body><div id=root></div>
<script>class DCLogic{{constructor(p){{this.props=p||{{}}}}setState(s){{Object.assign(this.state,s);render()}}}}</script>
<script>{js}
var TPL={tpl}; var C=new Component({{}}); var H={{}};
function val(v,path){{return path.split('.').reduce((o,k)=>o==null?o:o[k],v)}}
function fill(s,v){{
 s=s.replace(/<sc-for list="\\{{\\{{(\\w+)\\}}\\}}" as="(\\w+)"[^>]*>([\\s\\S]*?)<\\/sc-for>/g,(m,l,a,inner)=>val(v,l).map((it,i)=>fill(inner,Object.assign({{}},v,{{[a]:it}}))).join(''));
 s=s.replace(/<sc-if value="\\{{\\{{(\\w+)\\}}\\}}"[^>]*>([\\s\\S]*?)<\\/sc-if>/g,(m,c,inner)=>val(v,c)?inner:'');
 s=s.replace(/(on[A-Z]\\w+|ref)="\\{{\\{{([\\w.]+)\\}}\\}}"/g,(m,ev,p)=>{{var id='h'+Object.keys(H).length;H[id]=[ev,val(v,p)];return 'data-h'+Object.keys(H).length+'="'+id+'"'}});
 return s.replace(/\\{{\\{{\\s*([\\w.]+)\\s*\\}}\\}}/g,(m,p)=>{{var x=val(v,p);return x==null?'':x}}).replace(/ class=/g,' class=');
}}
var mounted=false;
function render(){{H={{}};var v=C.renderVals();var r=document.getElementById('root');r.innerHTML=fill(TPL,v);
 Object.keys(H).forEach((id,i)=>{{var el=r.querySelector('[data-h'+(i+1)+'="'+id+'"]');var [ev,fn]=H[id];if(!el)return;if(ev==='ref'){{fn(el);return}}
  var map={{onClick:'click',onMouseMove:'mousemove',onMouseLeave:'mouseleave'}};el.addEventListener(map[ev],fn)}});
 if(!mounted){{mounted=true;C.componentDidMount()}}else{{C.size();}}}}
render();
</script></body></html>"""
open(os.path.join(OUT,'h.html'),'w').write(html)

print('out/Main.dc.html',len(page),'· out/h.html')
