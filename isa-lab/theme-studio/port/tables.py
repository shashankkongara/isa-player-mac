import os
HERE=os.path.dirname(os.path.abspath(__file__));SRC=os.path.join(HERE,'..','src');APP=os.path.join(HERE,'..','..','..','ISAPlayer')
# turns the design's tables (la.js, ld.js) into Swift, so no number is retyped
import json,re,subprocess,os
S=SRC+'/'
la=open(S+'la.js').read(); la=la[:la.index("var VS =")]
ld=open(S+'ld.js').read()
def grab(n):
    m=re.search(r'\b'+n+r' ?= ?\{.*?\}',ld,re.S); return m.group(0)
js='var FS="";'+la+'var '+';var '.join(grab(n) for n in ['HIDE','PLATE_ONLY','RING_ONLY','DISC_HIDE','AUTO'])+''';
JSON.stringify({FX:FX,SIG:SIG,CD:CD,GDEF:GDEF,GSL:GSL,SWATCH:SWATCH,PRESETS:PRESETS,GLYPHS:GLYPHS,LAC:LAC,TRIM:TRIM,HIDE:Object.keys(HIDE),PO:Object.keys(PLATE_ONLY),RO:Object.keys(RING_ONLY),DH:Object.keys(DISC_HIDE),AUTO:AUTO})'''
p=__import__('tempfile').mktemp('.js'); open(p,'w').write(js)
d=json.loads(subprocess.check_output(['osascript','-l','JavaScript',p]).decode())
q=lambda s:json.dumps(s,ensure_ascii=False)
def n(x): return repr(x) if isinstance(x,int) else ('%g'%x)
o=['''//
//  ISAThemeTables.swift
//  ISA Player
//
//  The character themes' effects, dials, presets and colours, taken from the approved design.
//

enum ISAThemeTables {
  typealias Dial = (name: String, start: Double, min: Double, max: Double, format: String)
  /// `life`: how long it lasts (s); `window`: the part the duration and the motion curve act on;
  /// `uses`: which shared dials matter; `still`: the moment shown with reduced motion.
  struct Effect { let id: Int; let name: String; let about: String; let life: Double; let window: Double; let uses: Set<String>; let dials: [Dial]; let still: Double }
  /// `colours`: own colours by short name ("cc" theme colour, "lac" lacquer, "trim"), without the #.
  struct Preset { let name: String; let about: String; let values: [String: Double]; var colours: [String: String] = [:] }
''']
nm={'gr':'gr','dd':'dd','grT':'grSeek','ddT':'ddSeek','grV':'grVolume','ddV':'ddVolume','im':'im','imT':'imSeek','imV':'imVolume'}
for k,L in d['FX'].items():
    o.append('  static let %s: [Effect] = ['%nm[k])
    for f in L:
        o.append('    Effect(id: %d, name: %s, about: %s,\n           life: %s, window: %s, uses: [%s], dials: [%s], still: %s),'%(f['id'],q(f['name']),q(f['desc']),n(f['life']),n(f['win']),', '.join(q(u) for u in f['uses'].split()),', '.join('(%s, %s, %s, %s, %s)'%(q(s[0]),n(s[1]),n(s[2]),n(s[3]),q(s[4])) for s in f['sp']),n(f['rm'])))
    o.append('  ]')
for t in ['gr','dd','im']:
    o.append('  static let %sSignature: [String: Int] = [%s]'%(t,', '.join('%s: %d'%(q(k),v) for k,v in d['SIG'][t].items())))
    o.append('  static let %sStart: [String: Double] = [%s]'%(t,', '.join('%s: %s'%(q(k),n(v)) for k,v in d['GDEF'][t].items() if not isinstance(v,str))))
    o.append('  static let %sSliders: [(key: String, dial: Dial)] = [%s]'%(t,', '.join('(%s, (%s, %s, %s, %s, %s))'%(q(g[0]),q(g[1]),n(d['GDEF'][t][g[0]]),n(g[2]),n(g[3]),q(g[4])) for g in d['GSL'][t])))
    o.append('  static let %sSwatches: [(name: String, hex: String)] = [%s]'%(t,', '.join('(%s, %s)'%(q(a),q(b[1:].upper())) for a,b in d['SWATCH'][t])))
    o.append('  static let %sPresets: [Preset] = ['%t)
    for pz in d['PRESETS'][t]: 
        own={k:v for k,v in pz['set'].items() if isinstance(v,str)}
        o.append('    Preset(name: %s, about: %s, values: [%s]%s),'%(q(pz['name']),q(pz['sub']),', '.join('%s: %s'%(q(k),n(v)) for k,v in pz['set'].items() if k not in own),', colours: [%s]'%', '.join('%s: %s'%(q(k),q(v[1:].upper())) for k,v in own.items()) if own else ''))
    o.append('  ]')
for nm2,key in [('lacquers','LAC'),('trims','TRIM')]:
    o.append('  /// Iron Man\'s armour: %s.'%('lacquer' if key=='LAC' else 'trim'))
    o.append('  static let %s: [(name: String, hex: String)] = [%s]'%(nm2,', '.join('(%s, %s)'%(q(a),q(b[1:].upper())) for a,b in d[key])))
o.append('  static let shared: [(key: String, dial: Dial)] = [%s]'%', '.join('(%s, (%s, %s, %s, %s, %s))'%(q(k),q(v[0]),n(v[1]),n(v[2]),n(v[3]),q(v[4])) for k,v in d['CD'].items()))
o.append('  static let glyphs: [(stem: Bool, strokes: [[Double]])] = [')
for g in d['GLYPHS']: o.append('    (%s, [%s]),'%('true' if g['stem'] else 'false',', '.join('[%s]'%', '.join(n(x) for pt in s for x in pt) for s in g['s'])))
o.append('  ]')
o.append('  /// Dials that would show no difference, as "theme:effect:dial": never offered, only on plates, not on rings, not on the play disc.')
A=d['AUTO']; sets={'hidden':set(d['HIDE'])|{k for k,v in A.items() if 'H' in v},'platesOnly':set(d['PO'])|{k for k,v in A.items() if 'P' in v},'notOnRings':set(d['RO'])|{k for k,v in A.items() if 'R' in v},'notOnPlay':set(d['DH'])|{k for k,v in A.items() if 'D' in v}}
for k,v in sets.items(): o.append('  static let %s: Set<String> = [%s]'%(k,', '.join(q(x) for x in sorted(v))))
o.append('}\n')
open(os.path.join(APP,'ISAThemeTables.swift'),'w').write('\n'.join(o))
