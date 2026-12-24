
var LOOKS = [
  {id:'gr', name:'Ghost Rider', dot:'background:radial-gradient(circle at 40% 35%,#ffd08a,#ff5a12 55%,#5a0e02)'},
  {id:'dd', name:'Doctor Doom', dot:'background:radial-gradient(circle at 40% 35%,#d4ffe0,#28d46a 55%,#06301a)'},
  {id:'im', name:'Iron Man', dot:'background:radial-gradient(circle at 50% 50%,#f2fbff 0 18%,#62c8ff 30%,#0b1e30 42%,#c9a14a 46%,#8e1418 62%,#2a0306)'}
];
var KEYS = ['vol','next','speed','isa','settings','back','play','fwd','audio','subs','fill','full','pip','volS','seek'];
var DUR = 2369;
var NAMES = {vol:'Mute', next:'Next', speed:'Speed', isa:'Ask Isa', settings:'Quick settings', back:'Back 15', play:'Play / pause', fwd:'Forward 15', audio:'Audio', subs:'Subtitles', fill:'Fill screen', full:'Full screen', pip:'Mini player', volS:'Volume slider', seek:'Timeline'};
var LAYOUTS = [{id:'pill', name:'Slim pill'}, {id:'info', name:'Info bar'}, {id:'panel', name:'Labelled panel'}, {id:'capsules', name:'Grouped capsules'}];
var LAYKEYS = {pill:['play','seek','volS','vol','audio','subs','back','fwd','speed','isa','fill','settings','full'],
  info:['play','seek','volS','vol','next','speed','isa','settings','back','fwd','audio','subs','fill','full'],
  panel:['play','seek','volS','vol','subs','audio','speed','back','fwd','isa','fill','pip','full'],
  capsules:['play','seek','volS','back','fwd','next','vol','audio','subs','speed','isa','fill','full']};
/* the effect library. sp: effect-specific dials [name, default, min, max, format]. uses: which shared dials matter for this effect.
   life: how long it lasts (s), win: the part the duration and motion curve act on, rm: the still frame shown with reduced motion */
function F(id, chip, name, desc, life, win, uses, sp, rm){ return {id:id, chip:chip, name:name, desc:desc, life:life, win:win, uses:uses, sp:sp || [], rm:rm == null ? .3 : rm}; }
var FX = {
  gr: [F(0,'fire','Ignite','Catches where you press: the face chars, its cracks glow and real flame climbs off the edge.',7,1.6,'reach',[['Flame height',1,.4,2.2,'x'],['Char depth',1,0,1.6,'%']],-1),
       F(2,'ring','Ember burst','A shock of embers and sparks bursts from your finger and scorches a spot.',3.5,.6,'reach sparks',[['Scorch',1,0,2,'%'],['Ember size',1,.5,2,'x']],.15),
       F(4,'sweep','Tyre-skid','A rubber smear scorches across the face behind a hot oval, smoking as it goes.',4.5,.8,'mirror',[['Smear width',1,.5,1.8,'x'],['Skid speed',1,.5,2.5,'x']],.6),
       F(1,'chain','Chain lash','A red-hot chain whips through behind the control and burns a welt along it.',4.5,.6,'sparks mirror',[['Welt heat',1,.3,2,'%'],['Whip speed',1,.5,2,'x']],.35),
       F(6,'ash','Ash crumble','The face crumbles to ash from your finger and re-forms; the label stays sharp.',2.4,2.1,'reach',[['Ash flakes',1,0,2.5,'%'],['Re-form speed',1,.5,2.5,'x']],-1),
       F(10,'ring','Hellfire ring','Flame catches where you press and runs both ways round the outline, licking up off the edge, then dies back to a scorched rim.',1.6,1,'',[['Flame height',1,0,2,'x'],['Run speed',1,.5,2.5,'x']],.25),
       F(11,'fire','Exhaust backfire','Flame barks out of one end and blasts across the face, each pop with a muzzle flash and a spit of soot.',1.4,1,'reach mirror',[['Pops',3,1,4,'n'],['Flame curl',.8,0,2,'x']],.05),
       F(12,'wave','Heat shockwave','A ripple of hot air runs across the face and bends the control itself; a heat haze hangs after.',1.5,.9,'',[['Ripples',2,1,3,'n'],['Haze after',1,0,2,'%']],.2),
       F(13,'sweep','Flame wipe','A ragged burning front crosses the face like burning paper, low flames riding it, char and embers left behind.',3.2,1,'mirror',[['Sweep speed',1,.4,2.5,'x'],['Flame height',1,.3,2,'x']],.35),
       F(14,'drip','Molten drip','Glowing beads swell on the lower lip, neck into teardrops, let go and fall a short way, cooling as they go.',2.4,1.6,'',[['Drips',4,1,7,'n'],['Drip speed',1,.4,2.5,'x']],.6),
       F(15,'rise','Spark grinder','A white-hot contact point drags along the edge, cutting a glowing line in a fountain of sparks.',1.2,1,'sparks mirror',[['Spray angle',40,10,80,'deg'],['Grind travel',.8,0,1.5,'%']],.4),
       F(16,'rise','Cinder spiral','Embers wind round the control on a tightening helix, passing behind it and in front, lifting on the heat.',2.2,1.6,'mirror',[['Turns',1.5,.5,3,'x'],['Rise height',1,.3,2,'x']],.5),
       F(17,'heat','Penance glow','Heat soaks in from your finger: the steel takes temper colours in bands round a dull-red core, holds, then cools.',4.5,2,'',[['Hold',.5,0,2,'s'],['Temper colours',1,0,1.5,'%']],.8),
       F(18,'chain','Chain wrap','A forged chain coils round the control and crawls tight with flame running along it, glows, then cools and lets go.',1.8,1.2,'reach mirror',[['Wraps',1.6,1,2.5,'x'],['Chain size',1,.6,1.6,'x']],.55)],
  dd: [F(0,'gsweep','Channel surge','Light races both ways round the engraved channel from your finger and meets on the far side.',7,1.2,'',[['Surge speed',1,.4,2.5,'x'],['Afterglow',1,.3,2.5,'x']],-1),
       F(1,'gring','Rune seal','A ring of runes flares round the icon and turns.',2.4,.8,'reach',[['Runes',8,4,14,'n'],['Spin',1,0,3,'x']],.15),
       F(2,'smk','Hand blast','A turbulent beam of green energy and dark smoke is thrown across the face from one end.',2.4,1,'reach smoke mirror',[['Turbulence',1,0,2,'%'],['Beam width',1,.5,1.8,'x']],.2),
       F(4,'smk','Smoke engulf','Dark smoke rolls in over both edges, a green filament flares inside, then it clears from the centre.',2.8,1.2,'reach smoke',[['Roll speed',1,.5,2.5,'x'],['Filaments',1,0,2.5,'%']],.4),
       F(20,'bolt','Eldritch lightning','Forked green arcs crack across the face between points on the rim, re-striking as they flicker.',1.1,.9,'reach',[['Bolts',3,1,6,'n'],['Branching',.8,0,1.5,'%']],.05),
       F(21,'gring','Sigil orbit','Glyphs ride an orbit hugging the control, bright in front and dim behind, then draw inward and flash.',1.8,1.4,'mirror',[['Glyphs',8,4,14,'n'],['Orbit speed',1,.3,2.5,'x']],.4),
       F(22,'gheat','Forge strike','A hammer blow on the iron: a white flash, a shock ring over the metal, sparks, and a glowing dent.',3,1,'sparks smoke',[['Impact heat',1,0,1.5,'%'],['Dent',.8,0,1.5,'%']],.1),
       F(23,'hex','Hex shield','A lattice of hexagonal light locks over the face, rippling out from your finger, then breaks up cell by cell.',1.6,1.2,'',[['Cell size',1,.4,2,'x'],['Ripple speed',1,.4,2.5,'x']],.3),
       F(24,'gchain','Arcane chains','Dark iron chains carrying green energy coil round the control, lock with a flash and dissolve into motes.',1.8,1.2,'reach mirror',[['Wraps',1.5,1,2.5,'x'],['Chain size',1,.6,1.6,'x']],.55),
       F(25,'grise','Spectral wisps','Ribbons of dark smoke with green-lit cores peel up off the face and curl, staying low over it.',2.2,1.4,'smoke',[['Wisps',3,1,6,'n'],['Curl',1,0,2,'%']],.5),
       F(26,'gring','Energy vortex','Thin green filaments and dark smoke twist across the face, draw in and collapse with a flash.',1.4,1.2,'smoke mirror',[['Spin speed',1,.3,2.5,'x'],['Arms',3,2,6,'n']],.4),
       F(27,'rune','Glyph inscription','Runes are cut one after another along the frame (round it on small buttons), each flaring as it is cut, then all flash.',2.4,1.2,'mirror',[['Glyphs',6,3,12,'n'],['Write speed',1,.4,2.5,'x']],.7)],
  grT: [F(0,'chain','Link ignition','The links catch one by one as the wheel travels and cool behind it.',4.5,1,'',[['Trail embers',1,0,2.5,'%']]),
        F(30,'fire','Flame wake','A tall wake of flame follows the wheel along the chain.',4.5,1,'sparks',[['Flame height',1,0,2,'x']]),
        F(31,'rise','Spark spray','The wheel throws sparks that arc, fall back onto the chain and bounce.',4.5,1,'sparks',[['Spray height',1,.3,2,'x']]),
        F(32,'wave','Heat shockwave','The wheel lands with a ripple of hot air that bends the chain and the picture just round it.',4.5,1,'',[['Size',1,.4,2,'x']])],
  ddT: [F(0,'gsweep','Channel surge','A pulse of light runs the channel from where you were to where you land.',4.5,1,'',[]),
        F(33,'gring','Sigil landing','The channel surges and a sigil stamps flat onto the rail where the stud lands.',4.5,1,'',[['Sigil size',1,.5,2,'x']]),
        F(34,'bolt','Lightning run','A bolt arcs along the rail from where you were to where you land.',4.5,1,'',[['Branching',.8,0,1.5,'%']]),
        F(35,'smk','Smoke burst','Dark smoke bursts round the stud where it lands.',4.5,1,'smoke',[['Size',1,.4,2,'x']])],
  grV: [F(40,'heat','Heat fill','The bar heats from the left as you set it, hottest at the ember.',1.6,1,'',[]),
        F(41,'rise','Spark trail','The ember throws sparks as you drag.',1.6,1,'sparks',[['Spark speed',1,.4,2,'x']]),
        F(42,'fire','Flame lick','Low flames run along the filled part while you drag.',1.6,1,'',[['Flame height',1,.2,2,'x']])],
  ddV: [F(43,'gsweep','Energy fill','A pulse runs the channel to the stud each time you set it.',1.6,1,'',[]),
        F(44,'rune','Rune ticks','Runes along the rail light up to the level.',1.6,1,'',[]),
        F(45,'smk','Smoke trail','The stud trails dark smoke as you drag.',1.6,1,'smoke',[])],
  /* Iron Man: ids from 50 so no Ghost Rider or Doom path ever matches them */
  im: [F(50,'plates','Plates part','The armour splits along its seams from your finger, light floods out from underneath, then the plates slam shut and lock with a small recoil.',2.2,1,'reach',[['Gap',1,.4,2,'x'],['Hold open',1,.3,2.5,'x']],.12),
       F(52,'ring','Repulsor blast','Light builds in the seams as it charges, then a flash, the plates kick open and a pressure ring bends the lacquer as it crosses the face.',1.4,1,'reach mirror',[['Charge time',1,.4,2,'x'],['Pressure',1,.5,2,'x']],.32),
       F(53,'flare','Unibeam flare','The emitter flares white with a long anamorphic streak and the whole face takes its cold cyan reflection.',1.6,1,'',[['Cold reflection',1,.4,2.2,'x'],['Flare size',1,.5,2,'x']],.15),
       F(54,'jet','Thruster burn','The lower seam opens and a thick blue-white jet with shock diamonds fires along the lower face, heating the lacquer above it.',1.2,1,'mirror',[['Jet width',3,1,6,'n'],['Jet length',1,.4,1.6,'x']],.3),
       F(55,'lock','Target lock','Gold clamps close in on the corners, bite with two white-hot pulses and leave a cyan tick in each corner.',1.4,1,'',[['Bracket size',1,.5,1.6,'x'],['Lock pulses',1,1,3,'n']],.45),
       F(56,'scan','Scan sweep','A crisp cyan scan line sweeps the face there and back; seams, bevels and screws light up behind it as a contour drawing and fade.',2,1.4,'mirror',[['Sweep time',1,.5,2,'x'],['Contour glow',1,0,1.5,'%']],.5),
       F(57,'missile','Micro-missiles','Tiny projectiles with bright heads run along the face on curved trails and pop in a small cyan ring before the edge.',1.6,1,'reach sparks',[['Missiles',4,1,8,'n'],['Curve',1,0,2,'x']],.35),
       F(59,'surge','Power surge','Every seam charges with a rising flicker, then one branching discharge crosses the face, the plate jumps and the seams glow on.',1.6,1.1,'',[['Build-up',1,.4,2.5,'x'],['Jolt',1,0,2,'%']],.38),
       F(60,'vent','Cooling vents','The whole face becomes a louvre: wide slats tilt open on a blue glow, heat shimmers, then they close. On a ring, the sectors open like an iris.',2.2,1.4,'',[['Slats',3,3,5,'n'],['Heat',1,.3,2,'%']],.5),
       F(61,'shield','Shield pulse','A thin energy shell wakes along the rim with a bright edge, and ripples from your finger bend the plate.',1.6,1.2,'reach',[['Ripples',2,1,4,'n'],['Lattice',1,.5,2,'x']],.3),
       F(62,'glint','Showroom glint','A wide studio highlight slides across the whole face and trim, flake flaring inside it; on a ring it sweeps round the rim and over the glass.',1.2,1,'mirror',[['Highlight width',1,.4,2.2,'x'],['Flake flare',1,0,2,'%']],.3),
       F(63,'holo','Hologram lift','The centre plate rises on its mounts, light floods out from the cavity beneath with scan lines running through it, and it settles back down.',1.8,1.3,'',[['Lift height',1,.4,1.8,'x'],['Scan lines',1,0,2,'%']],.5)],
  imT: [F(70,'surge','Charge run','A bright charge runs the conduit from where you were to where you land and flashes at the emitter.',4.5,1,'',[['Head size',1,.4,2,'x']]),
        F(71,'jet','Repulsor wake','The rail plates part behind the emitter and a tight ion trail runs through the gap; it lands as a soft bloom of light.',4.5,1,'',[['Wake length',1,.4,2,'x']]),
        F(72,'lock','Target track','A reticle of curved brackets closes on the emitter while you drag, with range ticks either side, and bites where you land.',4.5,1,'',[['Bracket size',1,.5,1.6,'x']])],
  imV: [F(80,'surge','Charge fill','A pulse charges the conduit up to the emitter each time you set it.',1.6,1,'',[]),
        F(81,'cells','Power cells','Eight cells along the rail light up to the level, one after another.',1.6,1,'',[]),
        F(82,'jet','Thruster','The emitter becomes a nozzle: a plume with shock diamonds fires back along the rail while you set the volume.',1.6,1,'',[['Jet length',1,.4,2,'x']])]
};
function fxList(th, k){ return k === 'seek' ? FX[th + 'T'] : k === 'volS' ? FX[th + 'V'] : FX[th]; }
function fxOf(th, k, id){ var L = fxList(th, k); return L.find((a) => a.id === id) || L[0]; }
var SIG = {
  gr: {vol:2, next:1, speed:4, isa:0, settings:6, back:2, play:0, fwd:2, audio:1, subs:6, fill:0, full:4, pip:13, volS:40, seek:0},
  dd: {vol:1, next:2, speed:4, isa:0, settings:1, back:2, play:0, fwd:2, audio:4, subs:1, fill:0, full:2, pip:23, volS:43, seek:33},
  im: {vol:52, next:54, speed:56, isa:50, settings:61, back:57, play:50, fwd:57, audio:53, subs:55, fill:59, full:62, pip:63, volS:80, seek:70, scene:61}};
/* shared dials: [name, default, min, max, format] */
var CD = {dur:['Duration',1,.4,2.5,'dur'], str:['Strength',1,0,2,'%'], reach:['Size and reach',1,.5,2,'%'], glow:['Glow',1,0,2,'%'], sparks:['Sparks and embers',1,0,2.5,'%'], smoke:['Smoke',1,0,2,'%'],
  delay:['Delay',0,0,.8,'s'], echo:['Echoes',0,0,4,'n'], gap:['Echo gap',.4,.15,1.2,'s'], idleL:['Idle level',1,0,2,'%'], rspin:['Rotor spin',1,0,3,'x'], rheat:['Rotor heat',1,0,2,'%']};
var CURVES = ['Natural','Snappy','Slow build','Hang time'];
function ctlDef(th, k){ return {fx:SIG[th][k], dur:1, str:1, reach:1, glow:1, sparks:1, smoke:1, delay:0, echo:0, gap:.4, curve:0, mirror:0, colOn:0, col: th === 'gr' ? '#4f8cff' : th === 'im' ? '#ff9a3a' : '#9b5cff', idle:1, idleL:1, rspin:1, rheat:1, sp:{}}; }
/* theme-wide (ambient) settings */
var GDEF = {
  gr: {height:.45, inten:.75, flick:1, wind:0, turb:1, embers:1, wisps:1, black:0, haze:1, heat:1, idleI:.6, idle:1, style:0, region:0, knob:0, sw:0, cc:'#ff7a2a', cust:0},
  dd: {plume:.45, amount:.55, drift:9, wind:0, turb:1, motes:1, fil:1, runes:.35, idle:1, surge:1, mix:1, sw:0, cc:'#33e08a', cust:0},
  im: {out:.8, seam:1, pulse:1, gloss:1, flake:1, wear:.3, move:1, detail:.6, glint:1, amb:1, idle:1, knob:0, region:0, lac:'#8e1418', trim:'#c9a14a', sw:0, cc:'#62c8ff', cust:0}};
var GSL = {
  gr: [['height','Flame height',0,1,'%'], ['inten','Flame intensity',.4,1.2,'%'], ['flick','Flicker speed',.4,2.2,'x'], ['wind','Wind',-1,1,'wind'], ['turb','Turbulence',.3,2,'%'], ['embers','Embers',0,2.5,'%'],
       ['wisps','Smoke wisps',0,2,'%'], ['black','Black smoke',0,1.2,'%'], ['haze','Heat haze',0,2,'%'], ['heat','Control heat',0,2,'%'], ['idleI','Ambient level',.15,1.2,'%']],
  dd: [['plume','Plume height',0,1,'%'], ['amount','Smoke amount',.1,1.2,'%'], ['drift','Drift speed',3,22,'x9'], ['wind','Wind',-1,1,'wind'], ['turb','Turbulence',.3,2,'%'], ['motes','Motes',0,2.5,'%'],
       ['fil','Filament glow',0,2,'%'], ['runes','Rune glow',0,1,'%']],
  im: [['out','Reactor output',.2,1.6,'%'], ['seam','Seam glow',0,2,'%'], ['pulse','Pulse speed',.3,2.5,'x'], ['amb','Ambient level',.15,1.5,'%'],
       ['gloss','Lacquer gloss',0,1.6,'%'], ['flake','Metal flake',0,2,'%'], ['wear','Edge wear',0,1,'%'], ['glint','Glints',0,2,'%'], ['move','Plate movement',0,2,'%'], ['detail','Panel detail',0,1,'%']]};
var SWATCH = {
  gr: [['Hellfire','#ff7a2a'], ['Brimstone red','#ff3a16'], ['Soul fire','#4f8cff'], ['White heat','#ffe2a8'], ['Witch green','#3cff8a'], ['Violet','#b45cff']],
  dd: [['Doom green','#33e08a'], ['Emerald','#19c46a'], ['Toxic lime','#a6ff3a'], ['Arcane violet','#9b5cff'], ['Ice','#3ad8ff'], ['Blood','#ff3a4a']],
  im: [['Arc blue','#62c8ff'], ['Cold white','#e8f2ff'], ['Cyan','#3ae8ff'], ['Solar gold','#ffc45a'], ['Ultraviolet','#8a6bff'], ['Crimson','#ff3a3a']]};
/* Iron Man armour finishes: lacquer and trim */
var LAC = [['Hot rod red','#8e1418'], ['Satin black','#16171b'], ['Bare silver','#a2a6ac'], ['Midnight','#13234a'], ['Gunmetal','#3a3d42'], ['Pearl white','#e6e2da']];
var TRIM = [['Gold','#c9a14a'], ['Gunmetal','#464a52'], ['Silver','#b8bcc2'], ['Bronze','#9a6a3a'], ['Titanium','#8c8c88'], ['Black chrome','#2a2c30']];
var PRESETS = {
  gr: [{name:'Hellfire', sub:'The signature burn', thumb:'radial-gradient(ellipse 60% 90% at 50% 120%,#ffe0a0,#ff7a1a 30%,#7a1a04 60%,#0b0706 85%)', set:{height:.45, inten:.75, flick:1, wind:0, turb:1, embers:1, wisps:1, black:0, haze:1, heat:1, style:0, sw:0, cust:0}},
       {name:'Embers', sub:'Low coals, many sparks', thumb:'radial-gradient(circle at 20% 70%,#ffb050 0 2px,transparent 3px),radial-gradient(circle at 60% 40%,#ff8a30 0 1.5px,transparent 2.5px),radial-gradient(circle at 80% 75%,#ffd090 0 2px,transparent 3px),radial-gradient(ellipse 80% 40% at 50% 110%,#ff6a10,#3a0c02 60%,#0b0706)', set:{height:.18, inten:.55, flick:.7, wind:0, turb:.9, embers:2.2, wisps:.6, black:0, haze:.6, heat:.8, style:3, sw:0, cust:0}},
       {name:'Backdraft', sub:'Tall, windblown, sooty', thumb:'linear-gradient(100deg,transparent 30%,rgba(10,8,8,.9) 55%,transparent 80%),radial-gradient(ellipse 70% 100% at 40% 115%,#fff0c0,#ff8a1a 30%,#8a1c04 60%,#0b0706)', set:{height:1, inten:1.15, flick:1.6, wind:.55, turb:1.6, embers:1.8, wisps:1.4, black:.85, haze:1.6, heat:1.4, style:0, sw:0, cust:0}},
       {name:'Soul fire', sub:'Blue spirit flame', thumb:'radial-gradient(ellipse 60% 90% at 50% 120%,#e8f2ff,#4f8cff 35%,#0a1a4a 65%,#05060b 85%)', set:{height:.55, inten:.9, flick:1.1, wind:0, turb:1.1, embers:1, wisps:1, black:0, haze:1, heat:1, style:0, sw:2, cust:0}},
       {name:'Smoulder', sub:'Mostly smoke and glow', thumb:'radial-gradient(ellipse 80% 60% at 50% 30%,rgba(90,84,80,.8),transparent 70%),radial-gradient(ellipse 70% 40% at 50% 115%,#ff6a10,#3a0c02 60%,#0b0706)', set:{height:.15, inten:.5, flick:.5, wind:0, turb:.8, embers:.6, wisps:1.8, black:.5, haze:.8, heat:.7, style:1, sw:0, cust:0}},
       {name:'Brimstone', sub:'Deep red, leaning', thumb:'radial-gradient(ellipse 60% 90% at 40% 120%,#ffc0a0,#ff3a16 35%,#5a0802 65%,#0b0505 85%)', set:{height:.75, inten:1, flick:1.2, wind:-.35, turb:1.3, embers:1.3, wisps:1, black:.4, haze:1.2, heat:1.2, style:0, sw:1, cust:0}}],
  dd: [{name:'Witchfire', sub:'The signature smoke', thumb:'radial-gradient(ellipse 60% 70% at 40% 80%,rgba(60,230,130,.55),transparent 70%),radial-gradient(ellipse 70% 80% at 60% 90%,#0a1a12,#050807 80%)', set:{plume:.45, amount:.55, drift:9, wind:0, turb:1, motes:1, fil:1, runes:.35, mix:1, sw:0, cust:0}},
       {name:'Whisper', sub:'A faint green breath', thumb:'radial-gradient(ellipse 50% 50% at 50% 90%,rgba(60,230,130,.35),transparent 70%),#07090a', set:{plume:.25, amount:.3, drift:5, wind:0, turb:.8, motes:.6, fil:.6, runes:.2, mix:0, sw:0, cust:0}},
       {name:'Black mist', sub:'Soot with green edges', thumb:'radial-gradient(ellipse 70% 70% at 50% 85%,#020302 30%,rgba(40,210,110,.5) 45%,transparent 70%),#0b0d0c', set:{plume:.7, amount:.85, drift:7, wind:0, turb:1.1, motes:.8, fil:.8, runes:.5, mix:2, sw:0, cust:0}},
       {name:'Maelstrom', sub:'Heavy, fast, windblown', thumb:'linear-gradient(110deg,transparent 20%,rgba(60,255,150,.5) 40%,transparent 45%,rgba(4,8,6,.95) 60%,transparent 85%),radial-gradient(ellipse 80% 90% at 50% 100%,#0e2a1a,#050807)', set:{plume:1, amount:1.1, drift:16, wind:.4, turb:1.7, motes:2, fil:1.8, runes:.9, mix:1, sw:0, cust:0}},
       {name:'Arcane', sub:'Violet sorcery', thumb:'radial-gradient(ellipse 60% 70% at 45% 80%,rgba(160,90,255,.6),transparent 70%),radial-gradient(ellipse 70% 80% at 60% 90%,#140a22,#06050a 80%)', set:{plume:.5, amount:.6, drift:10, wind:0, turb:1.1, motes:1.2, fil:1.3, runes:.5, mix:1, sw:3, cust:0}},
       {name:'Toxic', sub:'Lime vapour', thumb:'radial-gradient(ellipse 60% 70% at 45% 80%,rgba(170,255,60,.55),transparent 70%),radial-gradient(ellipse 70% 80% at 60% 90%,#132008,#060805 80%)', set:{plume:.6, amount:.7, drift:11, wind:.15, turb:1.3, motes:1.4, fil:1.4, runes:.45, mix:0, sw:2, cust:0}}],
  im: [{name:'Hot rod', sub:'Red lacquer, gold, arc blue', thumb:'radial-gradient(circle at 76% 62%,#eaf8ff 0 3px,#62c8ff 5px,rgba(98,200,255,0) 13px),linear-gradient(118deg,#b08a3e 0 9%,#4a3612 9% 11%,#0b141c 11% 12.5%,#9a2e30 12.5%,#4a0a0c 46%,#0b141c 46% 47.5%,#5e0c0e 47.5%,#150202 92%)', set:{out:.8, seam:1, pulse:1, gloss:1, flake:1, wear:.3, move:1, detail:.6, glint:1, lac:'#8e1418', trim:'#c9a14a', sw:0, cust:0}},
       {name:'Night ops', sub:'Satin black, deep blue', thumb:'radial-gradient(circle at 76% 62%,#bcd8ff 0 2px,#3a7bff 5px,rgba(58,123,255,0) 12px),linear-gradient(118deg,#3a3d44 0 9%,#141518 9% 11%,#0f2648 11% 12.5%,#202022 12.5%,#08080a 46%,#0f2648 46% 47.5%,#141416 47.5%,#020203 92%)', set:{out:.55, seam:.7, pulse:.8, gloss:.45, flake:.3, wear:.12, move:.8, detail:.8, glint:.6, lac:'#16171b', trim:'#464a52', sw:0, cust:1, cc:'#3a7bff'}},
       {name:'Prototype', sub:'Bare brushed silver, worn', thumb:'radial-gradient(circle at 76% 62%,#ffffff 0 3px,#dfeaff 5px,rgba(220,235,255,0) 12px),linear-gradient(118deg,#8a8e94 0 9%,#3a3e44 9% 11%,#141a24 11% 12.5%,#8a8e95 12.5%,#4a4e54 46%,#141a24 46% 47.5%,#6a6e74 47.5%,#141518 92%)', set:{out:.9, seam:1.1, pulse:1.2, gloss:.7, flake:.15, wear:.9, move:1.3, detail:1, glint:.8, lac:'#a2a6ac', trim:'#8c8c88', sw:1, cust:0}},
       {name:'Deep space', sub:'Midnight blue, silver, cyan', thumb:'radial-gradient(circle at 76% 62%,#eaffff 0 3px,#3ae8ff 5px,rgba(58,232,255,0) 13px),linear-gradient(118deg,#aab0b8 0 9%,#4a4e56 9% 11%,#082e3a 11% 12.5%,#3c4664 12.5%,#0d1123 46%,#082e3a 46% 47.5%,#1a2244 47.5%,#010206 92%)', set:{out:.9, seam:1.2, pulse:.8, gloss:1.25, flake:1.7, wear:.15, move:.8, detail:.7, glint:1.3, lac:'#13234a', trim:'#b8bcc2', sw:2, cust:0}},
       {name:'Heavy plate', sub:'Gunmetal, bronze, solar gold', thumb:'radial-gradient(circle at 76% 62%,#fff4d8 0 3px,#ffc45a 5px,rgba(255,196,90,0) 13px),linear-gradient(118deg,#8a5e34 0 9%,#3a2610 9% 11%,#2e2210 11% 12.5%,#2c2e32 12.5%,#0d0e10 46%,#2e2210 46% 47.5%,#1e2023 47.5%,#030404 92%)', set:{out:1.1, seam:1.2, pulse:.7, gloss:.4, flake:.4, wear:.75, move:1.6, detail:1, glint:.5, lac:'#3a3d42', trim:'#9a6a3a', sw:3, cust:0}},
       {name:'Pearl', sub:'White lacquer, gold, cyan', thumb:'radial-gradient(circle at 76% 62%,#ffffff 0 3px,#3ae8ff 5px,rgba(58,232,255,0) 12px),linear-gradient(118deg,#c9a14a 0 9%,#6a4c1a 9% 11%,#4a7a8a 11% 12.5%,#e6e0d2 12.5%,#a8a296 46%,#4a7a8a 46% 47.5%,#b7b1a6 47.5%,#2a2824 92%)', set:{out:.8, seam:.9, pulse:1, gloss:1.2, flake:.8, wear:.08, move:1, detail:.5, glint:1.2, lac:'#e6e2da', trim:'#c9a14a', sw:2, cust:0}}]};
var BACKDROPS = [['dusk','Dusk city'], ['day','Daylight'], ['neon','Neon street'], ['grey','Grey card']];
var STORE = 'isa-character-studio-v8';
function clone(o){ return JSON.parse(JSON.stringify(o)); }
function lerpc(a, b, k){ return a.map((v, i) => Math.round(v + (b[i] - v)*k)); }
function sn(x){ return Math.sin(x) + .5*Math.sin(x*2.13 + 1.7) + .25*Math.sin(x*4.37 + 4.1); }
function clamp01(x){ return Math.max(0, Math.min(1, x)); }
function easeOut(x){ x = clamp01(x); return 1 - Math.pow(1 - x, 3); }
function easeInOut(x){ x = clamp01(x); return x < .5 ? 4*x*x*x : 1 - Math.pow(-2*x + 2, 3)/2; }
function rnd(a, b){ return a + Math.random()*(b - a); }
function approach(v, t, dt, up, down){ return v + (t - v)*(1 - Math.exp(-dt/(t > v ? up : down))); }
function hex2rgb(h){ h = (h || '#ffffff').replace('#', ''); if (h.length === 3) h = h.split('').map((c) => c + c).join(''); var n = parseInt(h, 16) || 0; return [(n >> 16 & 255)/255, (n >> 8 & 255)/255, (n & 255)/255]; }
/* a colour becomes an emission palette: the strongest channel saturates first as heat rises, then the others, then it whitens */
function palOf(hexc){ var c = hex2rgb(hexc), m = Math.max(c[0], c[1], c[2], .01); c = c.map((v) => v/m); return {e:c.map((v) => 1.8 + 4.4*(1 - v)), w:c.map((v) => .5 + .5*v), s:7, c:c}; }
var PAL_GR = [{e:[2,3.1,5.6], w:[1,1,1], s:7, c:[1,.42,.12]}, {e:[1.9,4.6,7.6], w:[.85,.9,.8], s:7, c:[1,.22,.08]}, {e:[4.6,2.7,2], w:[1,1,.9], s:7, c:[.3,.52,1]}];
var PAL_DD = {e:[4,2,2.6], w:[.3,1,.45], s:6.5, c:[.18,1,.5]};
var PAL_IM = {e:[3.2,1.7,1.1], w:[.8,1,1], s:6, c:[.45,.78,1]};
function bbP(T, p){ T = Math.max(0, T); return [0,1,2].map((i) => Math.round((1 - Math.exp(-p.s*p.w[i]*Math.pow(T + 1e-6, p.e[i])))*255)); }
function mulberry(a){ return function(){ a |= 0; a = a + 0x6D2B79F5 | 0; var t = Math.imul(a ^ a >>> 15, 1 | a); t = t + Math.imul(t ^ t >>> 7, 61 | t) ^ t; return ((t ^ t >>> 14) >>> 0)/4294967296; }; }
var GLYPHS = (function(){ var S = [[[-.6,-1],[0,-.45]],[[.6,-1],[0,-.45]],[[0,-.15],[.6,.35]],[[0,-.15],[-.6,.35]],[[-.6,1],[0,.45]],[[.6,1],[0,.45]],[[0,-1],[.6,-.55]],[[0,.1],[.6,-.4]],[[-.55,-.2],[.55,-.2]],[[0,.55],[-.6,.1]],[[.6,.2],[.6,1]],[[-.6,-1],[-.6,-.25]]];
  var R = mulberry(11), out = []; for (var g = 0; g < 16; g++) { var a = Math.floor(R()*S.length), b = (a + 1 + Math.floor(R()*(S.length - 1))) % S.length; out.push({stem: g % 5 !== 3, s:[S[a], S[b]]}); } return out; })();
function glyph(c, x, y, ang, s, g){ c.save(); c.translate(x, y); c.rotate(ang + Math.PI/2); c.scale(s, s); c.beginPath(); if (g.stem) { c.moveTo(0, -1); c.lineTo(0, 1); } else { c.moveTo(0, -1); c.lineTo(.55, 0); c.lineTo(0, 1); c.lineTo(-.55, 0); c.closePath(); }
  g.s.forEach((st) => { c.moveTo(st[0][0], st[0][1]); c.lineTo(st[1][0], st[1][1]); }); c.restore(); }
/* point on a control's outline: u in [0,1) round the perimeter clockwise from the top-left, pushed out by m px; returns [x, y, tangent angle] */
function outlinePt(r, circ, u, m){ u = ((u % 1) + 1) % 1;
  if (circ) { var R = r.R + m, a = -Math.PI/2 + u*Math.PI*2; return [r.cx + Math.cos(a)*R, r.cy + Math.sin(a)*R, a + Math.PI/2]; }
  var rr = Math.min(r.rad + m, r.h/2 + m), x0 = r.x - m, y0 = r.y - m, w = r.w + 2*m, h = r.h + 2*m, sw = w - 2*rr, sh = h - 2*rr, arc = Math.PI*rr/2, P = 2*sw + 2*sh + 4*arc, d = u*P;
  var segs = [[sw, 'l', x0 + rr, y0, 0], [arc, 'a', x0 + w - rr, y0 + rr, -Math.PI/2], [sh, 'l', x0 + w, y0 + rr, Math.PI/2], [arc, 'a', x0 + w - rr, y0 + h - rr, 0], [sw, 'l', x0 + w - rr, y0 + h, Math.PI], [arc, 'a', x0 + rr, y0 + h - rr, Math.PI/2], [sh, 'l', x0, y0 + h - rr, -Math.PI/2], [arc, 'a', x0 + rr, y0 + rr, Math.PI]];
  for (var i = 0; i < 8; i++) { var s = segs[i]; if (d <= s[0] || i === 7) { if (s[1] === 'l') return [s[2] + Math.cos(s[4])*d, s[3] + Math.sin(s[4])*d, s[4]]; var a2 = s[4] + (d/Math.max(rr, .01)); return [s[2] + Math.cos(a2)*rr, s[3] + Math.sin(a2)*rr, a2 + Math.PI/2]; } d -= s[0]; }
  return [r.x, r.y, 0]; }

var VS = 'attribute vec2 p;void main(){gl_Position=vec4(p,0.,1.);}';
var FS = `/*FS*/`;
/* Doom's energy colours are written as green literals; they go through a colour matrix so a custom energy colour re-tones all of them */
FS = FS.replace(/vec3\(([\d.]+),([\d.]+),([\d.]+)\)/g, (m, a, b, c) => { var r = parseFloat(a), g = parseFloat(b), bl = parseFloat(c); return (g > r*1.5 && g > bl*1.2 && g > .005) ? '(GM*' + m + ')' : m; });

/* painted backdrops (no photos): a dusk city interior, a bright daylight landscape, a neon street, and a flat grey card */
function paintFilm(cv, W, H, s, kind){ cv.width = Math.round(W*s); cv.height = Math.round(H*s); var g = cv.getContext('2d'); g.setTransform(s,0,0,s,0,0); var R = mulberry(5);
  var rgba = (c, a) => 'rgba(' + c.join(',') + ',' + a + ')';
  if (kind === 'grey') { var gg = g.createRadialGradient(W*.5, H*.4, 40, W*.5, H*.4, W*.7); gg.addColorStop(0, '#8a8a8a'); gg.addColorStop(1, '#6a6a6a'); g.fillStyle = gg; g.fillRect(0, 0, W, H); return; }
  if (kind === 'day') {
    var sk = g.createLinearGradient(0, 0, 0, H*.62); sk.addColorStop(0, '#7fb2e6'); sk.addColorStop(.7, '#cfe2f0'); sk.addColorStop(1, '#f2ead8'); g.fillStyle = sk; g.fillRect(0, 0, W, H);
    var sun = g.createRadialGradient(W*.78, H*.18, 4, W*.78, H*.18, W*.32); sun.addColorStop(0, 'rgba(255,252,235,1)'); sun.addColorStop(.12, 'rgba(255,245,215,.8)'); sun.addColorStop(1, 'rgba(255,240,210,0)'); g.fillStyle = sun; g.fillRect(0, 0, W, H);
    g.filter = 'blur(2px)'; [['#9fb4c8', .5, 60], ['#7d9a8a', .6, 46], ['#62804e', .7, 38], ['#4a6638', .82, 30]].forEach((L, li) => { g.fillStyle = L[0]; g.beginPath(); g.moveTo(0, H); var y0 = H*L[1]; for (var x = 0; x <= W; x += 20) { var y = y0 - L[2]*(.5 + .5*Math.sin(x*.004 + li*1.7) + .3*Math.sin(x*.011 + li)); g.lineTo(x, y); } g.lineTo(W, H); g.closePath(); g.fill(); });
    g.filter = 'none'; var fg = g.createLinearGradient(0, H*.8, 0, H); fg.addColorStop(0, 'rgba(60,80,40,0)'); fg.addColorStop(1, 'rgba(40,52,30,.55)'); g.fillStyle = fg; g.fillRect(0, 0, W, H); return; }
  if (kind === 'neon') {
    var bg = g.createLinearGradient(0, 0, 0, H); bg.addColorStop(0, '#0a0718'); bg.addColorStop(.6, '#140a24'); bg.addColorStop(1, '#06050c'); g.fillStyle = bg; g.fillRect(0, 0, W, H);
    g.globalCompositeOperation = 'lighter'; var pal = [[255,60,200],[60,220,255],[255,170,60],[160,90,255]];
    for (var i = 0; i < 70; i++) { var x = R()*W, y = H*(.1 + R()*.6), r = 8 + Math.pow(R(), 1.6)*40, c = pal[Math.floor(R()*pal.length)], a = .05 + R()*.1; var b2 = g.createRadialGradient(x, y, 0, x, y, r); b2.addColorStop(0, rgba(c, a*.6)); b2.addColorStop(.85, rgba(c, a)); b2.addColorStop(1, rgba(c, 0)); g.fillStyle = b2; g.beginPath(); g.arc(x, y, r, 0, 6.3); g.fill(); }
    for (var i = 0; i < 40; i++) { var x = R()*W, c = pal[Math.floor(R()*pal.length)]; var l2 = g.createLinearGradient(0, H*.68, 0, H); l2.addColorStop(0, rgba(c, .12)); l2.addColorStop(1, rgba(c, 0)); g.fillStyle = l2; g.fillRect(x, H*.68, 2 + R()*5, H*.32); }
    g.globalCompositeOperation = 'source-over'; return; }
  var lg = g.createLinearGradient(0, 0, 0, H); lg.addColorStop(0, '#0d1622'); lg.addColorStop(.6, '#0f1720'); lg.addColorStop(1, '#07080a'); g.fillStyle = lg; g.fillRect(0, 0, W, H);
  var wl = W*.5, wr = W*1.02, wt = H*.04, wb = H*.7;
  var wg = g.createLinearGradient(0, wt, 0, wb); wg.addColorStop(0, '#132238'); wg.addColorStop(.7, '#1a2436'); wg.addColorStop(1, '#241f22'); g.fillStyle = wg; g.fillRect(wl, wt, wr - wl, wb - wt);
  g.globalCompositeOperation = 'lighter'; var pal = [[255,176,96],[255,146,70],[140,180,255],[230,236,255],[255,210,150]];
  for (var i = 0; i < 85; i++) { var x = wl + R()*(wr - wl), y = wt + (wb - wt)*(.25 + Math.pow(R(), .7)*.75), r = 6 + Math.pow(R(), 1.8)*30, c = pal[Math.floor(R()*pal.length)], a = .03 + R()*.075;
    var bg2 = g.createRadialGradient(x, y, 0, x, y, r); bg2.addColorStop(0, rgba(c, a*.7)); bg2.addColorStop(.8, rgba(c, a)); bg2.addColorStop(.94, rgba(c, a*1.2)); bg2.addColorStop(1, rgba(c, 0)); g.fillStyle = bg2; g.beginPath(); g.arc(x, y, r, 0, 6.3); g.fill(); }
  var lamp = g.createRadialGradient(W*.14, H*.46, 4, W*.14, H*.46, W*.42); lamp.addColorStop(0, 'rgba(255,170,90,.42)'); lamp.addColorStop(.25, 'rgba(190,110,55,.18)'); lamp.addColorStop(1, 'rgba(0,0,0,0)'); g.fillStyle = lamp; g.fillRect(0, 0, W, H);
  g.globalCompositeOperation = 'source-over'; g.filter = 'blur(5px)'; g.fillStyle = '#0a0c10'; g.fillRect(wl - 10, wt - 40, 18, wb - wt + 400); g.fillRect(W*.75, wt - 20, 9, wb - wt + 40); g.fillRect(wl, wb - 4, wr - wl, 12);
  g.filter = 'blur(3px)'; var fx = W*.36, fy = H*.36;
  g.fillStyle = '#07080b'; g.beginPath(); g.ellipse(fx, fy, 46, 58, -.06, 0, 6.3); g.fill(); g.beginPath(); g.moveTo(fx - 30, fy + 40); g.bezierCurveTo(fx - 40, fy + 90, fx - 150, fy + 110, fx - 190, fy + 190); g.lineTo(fx - 200, H + 20); g.lineTo(fx + 210, H + 20); g.lineTo(fx + 200, fy + 190); g.bezierCurveTo(fx + 160, fy + 112, fx + 40, fy + 92, fx + 30, fy + 40); g.closePath(); g.fill();
  g.filter = 'blur(6px)'; g.strokeStyle = 'rgba(255,170,100,.22)'; g.lineWidth = 3; g.beginPath(); g.ellipse(fx, fy, 46, 58, -.06, 2.2, 3.9); g.stroke(); g.beginPath(); g.moveTo(fx - 32, fy + 44); g.bezierCurveTo(fx - 44, fy + 92, fx - 150, fy + 112, fx - 190, fy + 192); g.stroke();
  g.filter = 'blur(40px)'; g.fillStyle = 'rgba(3,4,6,.9)'; g.beginPath(); g.ellipse(W*.95, H*.98, W*.16, H*.42, -.3, 0, 6.3); g.fill(); g.filter = 'none';
  var vg = g.createRadialGradient(W/2, H*.42, H*.25, W/2, H*.42, W*.72); vg.addColorStop(0, 'rgba(0,0,0,0)'); vg.addColorStop(1, 'rgba(0,0,0,.6)'); g.fillStyle = vg; g.fillRect(0, 0, W, H);
  var id = g.getImageData(0, 0, cv.width, cv.height), dd = id.data; for (var j = 0; j < dd.length; j += 4) { var n = (R() - .5)*7; dd[j] += n; dd[j+1] += n; dd[j+2] += n; } g.putImageData(id, 0, 0); }
