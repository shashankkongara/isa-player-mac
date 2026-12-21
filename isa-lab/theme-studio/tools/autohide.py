# prints the AUTO table for src/ld.js (dials to hide) from out/dials/*.txt: H everywhere, P plates only, R not on rings, D not on the play disc
import json,glob,os
cls=lambda f: 'plate' if f=='isa_info' else 'seek' if f.startswith('seek') else 'vol' if f.startswith('volS') else 'disc' if f.startswith('play') else 'ring' if f in ('settings_info','back_capsules') else 'cell'
F={}
for fn in glob.glob('out/dials/*.txt'):
  b=os.path.basename(fn)[:-4]; th,rest=b.split('_',1); c=cls(rest)
  L=[l for l in open(fn).read().splitlines() if l.startswith('OUT:{')]; o=json.loads(L[-1][4:])
  for fx,r in o.items():
    for d,m in r.items():
      sp=m['sp'] if m['sp']!='-' else 0
      if not (m['df']>=1.5 and (m['ar']>=1.6 or (d=='sparks' and sp>=2) or (m['df']>=5.0 if d=='glow' else m['df']>=3.0))):
        pre='T' if c=='seek' else 'V' if c=='vol' else ''
        F.setdefault(f"{th}:{pre}{fx}:{d}",set()).add(c)
A={}
for k,cs in sorted(F.items()):
  if cs & {'plate','seek','vol'}: A[k]='H'
  elif 'cell' in cs: A[k]='P'
  else: A[k]=('R' if 'ring' in cs else '')+('D' if 'disc' in cs else '')
print(json.dumps(A))
