import os
# out/h_gl.html: compiles the fragment shader on its own and prints the compiler log (headless Chrome hides console errors)
ROOT=os.path.dirname(os.path.dirname(os.path.abspath(__file__)));OUT=os.path.join(ROOT,'out')
h=open(os.path.join(OUT,'h.html')).read()
js=r'''<script>window.addEventListener('load',function(){setTimeout(function(){var c=document.createElement('canvas'),gl=c.getContext('webgl'),o=gl.createShader(gl.FRAGMENT_SHADER);gl.shaderSource(o,FS);gl.compileShader(o);
var ok=gl.getShaderParameter(o,gl.COMPILE_STATUS);var p=document.createElement('pre');p.textContent='OUT:'+JSON.stringify({ok:ok,log:(gl.getShaderInfoLog(o)||'').slice(0,3000)});document.body.appendChild(p);},30);});</script>'''
open(os.path.join(OUT,'h_gl.html'),'w').write(h.replace('</body>',js+'</body>',1))
