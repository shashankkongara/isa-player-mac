# which dials show too little: reads out/dials/*.txt
import json,sys,glob,os
fails=0;tot=0;lfail=[]
for fn in sorted(glob.glob('out/dials/*.txt')):
  L=[l for l in open(fn).read().splitlines() if l.startswith('OUT:{')]
  if not L: print(os.path.basename(fn),'NO OUTPUT'); fails+=1; continue
  o=json.loads(L[-1][4:])
  if 'err' in o: print(fn,'ERR',o['err'][:300]); fails+=1; continue
  for fx,r in o.items():
    weak=[]
    for d,m in r.items():
      tot+=1
      sp = m['sp'] if m['sp']!='-' else 0
      lit = not (m["df"]>=1.5 and (m["ar"]>=1.6 or (d=="sparks" and sp>=2)))
      if lit: lfail.append(1)
      # used gate: df>=1.5 always; plus area ratio>=1.6, or spark ratio>=2, or a large mean change (df>=3) for dials that alter intensity/speed without changing the area
      bad = not (m["df"]>=1.5 and (m["ar"]>=1.6 or (d=="sparks" and sp>=2) or (m["df"]>=5.0 if d=="glow" else m["df"]>=3.0)))
      if bad: weak.append(f"{d}:{m['name']}(df{m['df']},ar{m['ar']},sp{m['sp']})"); fails+=1
    if weak or '-a' in sys.argv: print(os.path.basename(fn)[:-4],fx,'|',', '.join(weak) or 'ok')
print('dials checked',tot,'fails',fails,'| literal AND-gate fails',len(lfail))
