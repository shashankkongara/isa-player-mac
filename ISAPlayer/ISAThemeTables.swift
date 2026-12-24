//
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

  static let gr: [Effect] = [
    Effect(id: 0, name: "Ignite", about: "Catches where you press: the face chars, its cracks glow and real flame climbs off the edge.",
           life: 7, window: 1.6, uses: ["reach"], dials: [("Flame height", 1, 0.4, 2.2, "x"), ("Char depth", 1, 0, 1.6, "%")], still: -1),
    Effect(id: 2, name: "Ember burst", about: "A shock of embers and sparks bursts from your finger and scorches a spot.",
           life: 3.5, window: 0.6, uses: ["reach", "sparks"], dials: [("Scorch", 1, 0, 2, "%"), ("Ember size", 1, 0.5, 2, "x")], still: 0.15),
    Effect(id: 4, name: "Tyre-skid", about: "A rubber smear scorches across the face behind a hot oval, smoking as it goes.",
           life: 4.5, window: 0.8, uses: ["mirror"], dials: [("Smear width", 1, 0.5, 1.8, "x"), ("Skid speed", 1, 0.5, 2.5, "x")], still: 0.6),
    Effect(id: 1, name: "Chain lash", about: "A red-hot chain whips through behind the control and burns a welt along it.",
           life: 4.5, window: 0.6, uses: ["sparks", "mirror"], dials: [("Welt heat", 1, 0.3, 2, "%"), ("Whip speed", 1, 0.5, 2, "x")], still: 0.35),
    Effect(id: 6, name: "Ash crumble", about: "The face crumbles to ash from your finger and re-forms; the label stays sharp.",
           life: 2.4, window: 2.1, uses: ["reach"], dials: [("Ash flakes", 1, 0, 2.5, "%"), ("Re-form speed", 1, 0.5, 2.5, "x")], still: -1),
    Effect(id: 10, name: "Hellfire ring", about: "Flame catches where you press and runs both ways round the outline, licking up off the edge, then dies back to a scorched rim.",
           life: 1.6, window: 1, uses: [], dials: [("Flame height", 1, 0, 2, "x"), ("Run speed", 1, 0.5, 2.5, "x")], still: 0.25),
    Effect(id: 11, name: "Exhaust backfire", about: "Flame barks out of one end and blasts across the face, each pop with a muzzle flash and a spit of soot.",
           life: 1.4, window: 1, uses: ["reach", "mirror"], dials: [("Pops", 3, 1, 4, "n"), ("Flame curl", 0.8, 0, 2, "x")], still: 0.05),
    Effect(id: 12, name: "Heat shockwave", about: "A ripple of hot air runs across the face and bends the control itself; a heat haze hangs after.",
           life: 1.5, window: 0.9, uses: [], dials: [("Ripples", 2, 1, 3, "n"), ("Haze after", 1, 0, 2, "%")], still: 0.2),
    Effect(id: 13, name: "Flame wipe", about: "A ragged burning front crosses the face like burning paper, low flames riding it, char and embers left behind.",
           life: 3.2, window: 1, uses: ["mirror"], dials: [("Sweep speed", 1, 0.4, 2.5, "x"), ("Flame height", 1, 0.3, 2, "x")], still: 0.35),
    Effect(id: 14, name: "Molten drip", about: "Glowing beads swell on the lower lip, neck into teardrops, let go and fall a short way, cooling as they go.",
           life: 2.4, window: 1.6, uses: [], dials: [("Drips", 4, 1, 7, "n"), ("Drip speed", 1, 0.4, 2.5, "x")], still: 0.6),
    Effect(id: 15, name: "Spark grinder", about: "A white-hot contact point drags along the edge, cutting a glowing line in a fountain of sparks.",
           life: 1.2, window: 1, uses: ["sparks", "mirror"], dials: [("Spray angle", 40, 10, 80, "deg"), ("Grind travel", 0.8, 0, 1.5, "%")], still: 0.4),
    Effect(id: 16, name: "Cinder spiral", about: "Embers wind round the control on a tightening helix, passing behind it and in front, lifting on the heat.",
           life: 2.2, window: 1.6, uses: ["mirror"], dials: [("Turns", 1.5, 0.5, 3, "x"), ("Rise height", 1, 0.3, 2, "x")], still: 0.5),
    Effect(id: 17, name: "Penance glow", about: "Heat soaks in from your finger: the steel takes temper colours in bands round a dull-red core, holds, then cools.",
           life: 4.5, window: 2, uses: [], dials: [("Hold", 0.5, 0, 2, "s"), ("Temper colours", 1, 0, 1.5, "%")], still: 0.8),
    Effect(id: 18, name: "Chain wrap", about: "A forged chain coils round the control and crawls tight with flame running along it, glows, then cools and lets go.",
           life: 1.8, window: 1.2, uses: ["reach", "mirror"], dials: [("Wraps", 1.6, 1, 2.5, "x"), ("Chain size", 1, 0.6, 1.6, "x")], still: 0.55),
  ]
  static let dd: [Effect] = [
    Effect(id: 0, name: "Channel surge", about: "Light races both ways round the engraved channel from your finger and meets on the far side.",
           life: 7, window: 1.2, uses: [], dials: [("Surge speed", 1, 0.4, 2.5, "x"), ("Afterglow", 1, 0.3, 2.5, "x")], still: -1),
    Effect(id: 1, name: "Rune seal", about: "A ring of runes flares round the icon and turns.",
           life: 2.4, window: 0.8, uses: ["reach"], dials: [("Runes", 8, 4, 14, "n"), ("Spin", 1, 0, 3, "x")], still: 0.15),
    Effect(id: 2, name: "Hand blast", about: "A turbulent beam of green energy and dark smoke is thrown across the face from one end.",
           life: 2.4, window: 1, uses: ["reach", "smoke", "mirror"], dials: [("Turbulence", 1, 0, 2, "%"), ("Beam width", 1, 0.5, 1.8, "x")], still: 0.2),
    Effect(id: 4, name: "Smoke engulf", about: "Dark smoke rolls in over both edges, a green filament flares inside, then it clears from the centre.",
           life: 2.8, window: 1.2, uses: ["reach", "smoke"], dials: [("Roll speed", 1, 0.5, 2.5, "x"), ("Filaments", 1, 0, 2.5, "%")], still: 0.4),
    Effect(id: 20, name: "Eldritch lightning", about: "Forked green arcs crack across the face between points on the rim, re-striking as they flicker.",
           life: 1.1, window: 0.9, uses: ["reach"], dials: [("Bolts", 3, 1, 6, "n"), ("Branching", 0.8, 0, 1.5, "%")], still: 0.05),
    Effect(id: 21, name: "Sigil orbit", about: "Glyphs ride an orbit hugging the control, bright in front and dim behind, then draw inward and flash.",
           life: 1.8, window: 1.4, uses: ["mirror"], dials: [("Glyphs", 8, 4, 14, "n"), ("Orbit speed", 1, 0.3, 2.5, "x")], still: 0.4),
    Effect(id: 22, name: "Forge strike", about: "A hammer blow on the iron: a white flash, a shock ring over the metal, sparks, and a glowing dent.",
           life: 3, window: 1, uses: ["sparks", "smoke"], dials: [("Impact heat", 1, 0, 1.5, "%"), ("Dent", 0.8, 0, 1.5, "%")], still: 0.1),
    Effect(id: 23, name: "Hex shield", about: "A lattice of hexagonal light locks over the face, rippling out from your finger, then breaks up cell by cell.",
           life: 1.6, window: 1.2, uses: [], dials: [("Cell size", 1, 0.4, 2, "x"), ("Ripple speed", 1, 0.4, 2.5, "x")], still: 0.3),
    Effect(id: 24, name: "Arcane chains", about: "Dark iron chains carrying green energy coil round the control, lock with a flash and dissolve into motes.",
           life: 1.8, window: 1.2, uses: ["reach", "mirror"], dials: [("Wraps", 1.5, 1, 2.5, "x"), ("Chain size", 1, 0.6, 1.6, "x")], still: 0.55),
    Effect(id: 25, name: "Spectral wisps", about: "Ribbons of dark smoke with green-lit cores peel up off the face and curl, staying low over it.",
           life: 2.2, window: 1.4, uses: ["smoke"], dials: [("Wisps", 3, 1, 6, "n"), ("Curl", 1, 0, 2, "%")], still: 0.5),
    Effect(id: 26, name: "Energy vortex", about: "Thin green filaments and dark smoke twist across the face, draw in and collapse with a flash.",
           life: 1.4, window: 1.2, uses: ["smoke", "mirror"], dials: [("Spin speed", 1, 0.3, 2.5, "x"), ("Arms", 3, 2, 6, "n")], still: 0.4),
    Effect(id: 27, name: "Glyph inscription", about: "Runes are cut one after another along the frame (round it on small buttons), each flaring as it is cut, then all flash.",
           life: 2.4, window: 1.2, uses: ["mirror"], dials: [("Glyphs", 6, 3, 12, "n"), ("Write speed", 1, 0.4, 2.5, "x")], still: 0.7),
  ]
  static let grSeek: [Effect] = [
    Effect(id: 0, name: "Link ignition", about: "The links catch one by one as the wheel travels and cool behind it.",
           life: 4.5, window: 1, uses: [], dials: [("Trail embers", 1, 0, 2.5, "%")], still: 0.3),
    Effect(id: 30, name: "Flame wake", about: "A tall wake of flame follows the wheel along the chain.",
           life: 4.5, window: 1, uses: ["sparks"], dials: [("Flame height", 1, 0, 2, "x")], still: 0.3),
    Effect(id: 31, name: "Spark spray", about: "The wheel throws sparks that arc, fall back onto the chain and bounce.",
           life: 4.5, window: 1, uses: ["sparks"], dials: [("Spray height", 1, 0.3, 2, "x")], still: 0.3),
    Effect(id: 32, name: "Heat shockwave", about: "The wheel lands with a ripple of hot air that bends the chain and the picture just round it.",
           life: 4.5, window: 1, uses: [], dials: [("Size", 1, 0.4, 2, "x")], still: 0.3),
  ]
  static let ddSeek: [Effect] = [
    Effect(id: 0, name: "Channel surge", about: "A pulse of light runs the channel from where you were to where you land.",
           life: 4.5, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 33, name: "Sigil landing", about: "The channel surges and a sigil stamps flat onto the rail where the stud lands.",
           life: 4.5, window: 1, uses: [], dials: [("Sigil size", 1, 0.5, 2, "x")], still: 0.3),
    Effect(id: 34, name: "Lightning run", about: "A bolt arcs along the rail from where you were to where you land.",
           life: 4.5, window: 1, uses: [], dials: [("Branching", 0.8, 0, 1.5, "%")], still: 0.3),
    Effect(id: 35, name: "Smoke burst", about: "Dark smoke bursts round the stud where it lands.",
           life: 4.5, window: 1, uses: ["smoke"], dials: [("Size", 1, 0.4, 2, "x")], still: 0.3),
  ]
  static let grVolume: [Effect] = [
    Effect(id: 40, name: "Heat fill", about: "The bar heats from the left as you set it, hottest at the ember.",
           life: 1.6, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 41, name: "Spark trail", about: "The ember throws sparks as you drag.",
           life: 1.6, window: 1, uses: ["sparks"], dials: [("Spark speed", 1, 0.4, 2, "x")], still: 0.3),
    Effect(id: 42, name: "Flame lick", about: "Low flames run along the filled part while you drag.",
           life: 1.6, window: 1, uses: [], dials: [("Flame height", 1, 0.2, 2, "x")], still: 0.3),
  ]
  static let ddVolume: [Effect] = [
    Effect(id: 43, name: "Energy fill", about: "A pulse runs the channel to the stud each time you set it.",
           life: 1.6, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 44, name: "Rune ticks", about: "Runes along the rail light up to the level.",
           life: 1.6, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 45, name: "Smoke trail", about: "The stud trails dark smoke as you drag.",
           life: 1.6, window: 1, uses: ["smoke"], dials: [], still: 0.3),
  ]
  static let im: [Effect] = [
    Effect(id: 50, name: "Plates part", about: "The armour splits along its seams from your finger, light floods out from underneath, then the plates slam shut and lock with a small recoil.",
           life: 2.2, window: 1, uses: ["reach"], dials: [("Gap", 1, 0.4, 2, "x"), ("Hold open", 1, 0.3, 2.5, "x")], still: 0.12),
    Effect(id: 52, name: "Repulsor blast", about: "Light builds in the seams as it charges, then a flash, the plates kick open and a pressure ring bends the lacquer as it crosses the face.",
           life: 1.4, window: 1, uses: ["reach", "mirror"], dials: [("Charge time", 1, 0.4, 2, "x"), ("Pressure", 1, 0.5, 2, "x")], still: 0.32),
    Effect(id: 53, name: "Unibeam flare", about: "The emitter flares white with a long anamorphic streak and the whole face takes its cold cyan reflection.",
           life: 1.6, window: 1, uses: [], dials: [("Cold reflection", 1, 0.4, 2.2, "x"), ("Flare size", 1, 0.5, 2, "x")], still: 0.15),
    Effect(id: 54, name: "Thruster burn", about: "The lower seam opens and a thick blue-white jet with shock diamonds fires along the lower face, heating the lacquer above it.",
           life: 1.2, window: 1, uses: ["mirror"], dials: [("Jet width", 3, 1, 6, "n"), ("Jet length", 1, 0.4, 1.6, "x")], still: 0.3),
    Effect(id: 55, name: "Target lock", about: "Gold clamps close in on the corners, bite with two white-hot pulses and leave a cyan tick in each corner.",
           life: 1.4, window: 1, uses: [], dials: [("Bracket size", 1, 0.5, 1.6, "x"), ("Lock pulses", 1, 1, 3, "n")], still: 0.45),
    Effect(id: 56, name: "Scan sweep", about: "A crisp cyan scan line sweeps the face there and back; seams, bevels and screws light up behind it as a contour drawing and fade.",
           life: 2, window: 1.4, uses: ["mirror"], dials: [("Sweep time", 1, 0.5, 2, "x"), ("Contour glow", 1, 0, 1.5, "%")], still: 0.5),
    Effect(id: 57, name: "Micro-missiles", about: "Tiny projectiles with bright heads run along the face on curved trails and pop in a small cyan ring before the edge.",
           life: 1.6, window: 1, uses: ["reach", "sparks"], dials: [("Missiles", 4, 1, 8, "n"), ("Curve", 1, 0, 2, "x")], still: 0.35),
    Effect(id: 59, name: "Power surge", about: "Every seam charges with a rising flicker, then one branching discharge crosses the face, the plate jumps and the seams glow on.",
           life: 1.6, window: 1.1, uses: [], dials: [("Build-up", 1, 0.4, 2.5, "x"), ("Jolt", 1, 0, 2, "%")], still: 0.38),
    Effect(id: 60, name: "Cooling vents", about: "The whole face becomes a louvre: wide slats tilt open on a blue glow, heat shimmers, then they close. On a ring, the sectors open like an iris.",
           life: 2.2, window: 1.4, uses: [], dials: [("Slats", 3, 3, 5, "n"), ("Heat", 1, 0.3, 2, "%")], still: 0.5),
    Effect(id: 61, name: "Shield pulse", about: "A thin energy shell wakes along the rim with a bright edge, and ripples from your finger bend the plate.",
           life: 1.6, window: 1.2, uses: ["reach"], dials: [("Ripples", 2, 1, 4, "n"), ("Lattice", 1, 0.5, 2, "x")], still: 0.3),
    Effect(id: 62, name: "Showroom glint", about: "A wide studio highlight slides across the whole face and trim, flake flaring inside it; on a ring it sweeps round the rim and over the glass.",
           life: 1.2, window: 1, uses: ["mirror"], dials: [("Highlight width", 1, 0.4, 2.2, "x"), ("Flake flare", 1, 0, 2, "%")], still: 0.3),
    Effect(id: 63, name: "Hologram lift", about: "The centre plate rises on its mounts, light floods out from the cavity beneath with scan lines running through it, and it settles back down.",
           life: 1.8, window: 1.3, uses: [], dials: [("Lift height", 1, 0.4, 1.8, "x"), ("Scan lines", 1, 0, 2, "%")], still: 0.5),
  ]
  static let imSeek: [Effect] = [
    Effect(id: 70, name: "Charge run", about: "A bright charge runs the conduit from where you were to where you land and flashes at the emitter.",
           life: 4.5, window: 1, uses: [], dials: [("Head size", 1, 0.4, 2, "x")], still: 0.3),
    Effect(id: 71, name: "Repulsor wake", about: "The rail plates part behind the emitter and a tight ion trail runs through the gap; it lands as a soft bloom of light.",
           life: 4.5, window: 1, uses: [], dials: [("Wake length", 1, 0.4, 2, "x")], still: 0.3),
    Effect(id: 72, name: "Target track", about: "A reticle of curved brackets closes on the emitter while you drag, with range ticks either side, and bites where you land.",
           life: 4.5, window: 1, uses: [], dials: [("Bracket size", 1, 0.5, 1.6, "x")], still: 0.3),
  ]
  static let imVolume: [Effect] = [
    Effect(id: 80, name: "Charge fill", about: "A pulse charges the conduit up to the emitter each time you set it.",
           life: 1.6, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 81, name: "Power cells", about: "Eight cells along the rail light up to the level, one after another.",
           life: 1.6, window: 1, uses: [], dials: [], still: 0.3),
    Effect(id: 82, name: "Thruster", about: "The emitter becomes a nozzle: a plume with shock diamonds fires back along the rail while you set the volume.",
           life: 1.6, window: 1, uses: [], dials: [("Jet length", 1, 0.4, 2, "x")], still: 0.3),
  ]
  static let grSignature: [String: Int] = ["vol": 2, "next": 1, "speed": 4, "isa": 0, "settings": 6, "back": 2, "play": 0, "fwd": 2, "audio": 1, "subs": 6, "fill": 0, "full": 4, "pip": 13, "volS": 40, "seek": 0]
  static let grStart: [String: Double] = ["height": 0.45, "inten": 0.75, "flick": 1, "wind": 0, "turb": 1, "embers": 1, "wisps": 1, "black": 0, "haze": 1, "heat": 1, "idleI": 0.6, "idle": 1, "style": 0, "region": 0, "knob": 0, "sw": 0, "cust": 0]
  static let grSliders: [(key: String, dial: Dial)] = [("height", ("Flame height", 0.45, 0, 1, "%")), ("inten", ("Flame intensity", 0.75, 0.4, 1.2, "%")), ("flick", ("Flicker speed", 1, 0.4, 2.2, "x")), ("wind", ("Wind", 0, -1, 1, "wind")), ("turb", ("Turbulence", 1, 0.3, 2, "%")), ("embers", ("Embers", 1, 0, 2.5, "%")), ("wisps", ("Smoke wisps", 1, 0, 2, "%")), ("black", ("Black smoke", 0, 0, 1.2, "%")), ("haze", ("Heat haze", 1, 0, 2, "%")), ("heat", ("Control heat", 1, 0, 2, "%")), ("idleI", ("Ambient level", 0.6, 0.15, 1.2, "%"))]
  static let grSwatches: [(name: String, hex: String)] = [("Hellfire", "FF7A2A"), ("Brimstone red", "FF3A16"), ("Soul fire", "4F8CFF"), ("White heat", "FFE2A8"), ("Witch green", "3CFF8A"), ("Violet", "B45CFF")]
  static let grPresets: [Preset] = [
    Preset(name: "Hellfire", about: "The signature burn", values: ["height": 0.45, "inten": 0.75, "flick": 1, "wind": 0, "turb": 1, "embers": 1, "wisps": 1, "black": 0, "haze": 1, "heat": 1, "style": 0, "sw": 0, "cust": 0]),
    Preset(name: "Embers", about: "Low coals, many sparks", values: ["height": 0.18, "inten": 0.55, "flick": 0.7, "wind": 0, "turb": 0.9, "embers": 2.2, "wisps": 0.6, "black": 0, "haze": 0.6, "heat": 0.8, "style": 3, "sw": 0, "cust": 0]),
    Preset(name: "Backdraft", about: "Tall, windblown, sooty", values: ["height": 1, "inten": 1.15, "flick": 1.6, "wind": 0.55, "turb": 1.6, "embers": 1.8, "wisps": 1.4, "black": 0.85, "haze": 1.6, "heat": 1.4, "style": 0, "sw": 0, "cust": 0]),
    Preset(name: "Soul fire", about: "Blue spirit flame", values: ["height": 0.55, "inten": 0.9, "flick": 1.1, "wind": 0, "turb": 1.1, "embers": 1, "wisps": 1, "black": 0, "haze": 1, "heat": 1, "style": 0, "sw": 2, "cust": 0]),
    Preset(name: "Smoulder", about: "Mostly smoke and glow", values: ["height": 0.15, "inten": 0.5, "flick": 0.5, "wind": 0, "turb": 0.8, "embers": 0.6, "wisps": 1.8, "black": 0.5, "haze": 0.8, "heat": 0.7, "style": 1, "sw": 0, "cust": 0]),
    Preset(name: "Brimstone", about: "Deep red, leaning", values: ["height": 0.75, "inten": 1, "flick": 1.2, "wind": -0.35, "turb": 1.3, "embers": 1.3, "wisps": 1, "black": 0.4, "haze": 1.2, "heat": 1.2, "style": 0, "sw": 1, "cust": 0]),
  ]
  static let ddSignature: [String: Int] = ["vol": 1, "next": 2, "speed": 4, "isa": 0, "settings": 1, "back": 2, "play": 0, "fwd": 2, "audio": 4, "subs": 1, "fill": 0, "full": 2, "pip": 23, "volS": 43, "seek": 33]
  static let ddStart: [String: Double] = ["plume": 0.45, "amount": 0.55, "drift": 9, "wind": 0, "turb": 1, "motes": 1, "fil": 1, "runes": 0.35, "idle": 1, "surge": 1, "mix": 1, "sw": 0, "cust": 0]
  static let ddSliders: [(key: String, dial: Dial)] = [("plume", ("Plume height", 0.45, 0, 1, "%")), ("amount", ("Smoke amount", 0.55, 0.1, 1.2, "%")), ("drift", ("Drift speed", 9, 3, 22, "x9")), ("wind", ("Wind", 0, -1, 1, "wind")), ("turb", ("Turbulence", 1, 0.3, 2, "%")), ("motes", ("Motes", 1, 0, 2.5, "%")), ("fil", ("Filament glow", 1, 0, 2, "%")), ("runes", ("Rune glow", 0.35, 0, 1, "%"))]
  static let ddSwatches: [(name: String, hex: String)] = [("Doom green", "33E08A"), ("Emerald", "19C46A"), ("Toxic lime", "A6FF3A"), ("Arcane violet", "9B5CFF"), ("Ice", "3AD8FF"), ("Blood", "FF3A4A")]
  static let ddPresets: [Preset] = [
    Preset(name: "Witchfire", about: "The signature smoke", values: ["plume": 0.45, "amount": 0.55, "drift": 9, "wind": 0, "turb": 1, "motes": 1, "fil": 1, "runes": 0.35, "mix": 1, "sw": 0, "cust": 0]),
    Preset(name: "Whisper", about: "A faint green breath", values: ["plume": 0.25, "amount": 0.3, "drift": 5, "wind": 0, "turb": 0.8, "motes": 0.6, "fil": 0.6, "runes": 0.2, "mix": 0, "sw": 0, "cust": 0]),
    Preset(name: "Black mist", about: "Soot with green edges", values: ["plume": 0.7, "amount": 0.85, "drift": 7, "wind": 0, "turb": 1.1, "motes": 0.8, "fil": 0.8, "runes": 0.5, "mix": 2, "sw": 0, "cust": 0]),
    Preset(name: "Maelstrom", about: "Heavy, fast, windblown", values: ["plume": 1, "amount": 1.1, "drift": 16, "wind": 0.4, "turb": 1.7, "motes": 2, "fil": 1.8, "runes": 0.9, "mix": 1, "sw": 0, "cust": 0]),
    Preset(name: "Arcane", about: "Violet sorcery", values: ["plume": 0.5, "amount": 0.6, "drift": 10, "wind": 0, "turb": 1.1, "motes": 1.2, "fil": 1.3, "runes": 0.5, "mix": 1, "sw": 3, "cust": 0]),
    Preset(name: "Toxic", about: "Lime vapour", values: ["plume": 0.6, "amount": 0.7, "drift": 11, "wind": 0.15, "turb": 1.3, "motes": 1.4, "fil": 1.4, "runes": 0.45, "mix": 0, "sw": 2, "cust": 0]),
  ]
  static let imSignature: [String: Int] = ["vol": 52, "next": 54, "speed": 56, "isa": 50, "settings": 61, "back": 57, "play": 50, "fwd": 57, "audio": 53, "subs": 55, "fill": 59, "full": 62, "pip": 63, "volS": 80, "seek": 70, "scene": 61]
  static let imStart: [String: Double] = ["out": 0.8, "seam": 1, "pulse": 1, "gloss": 1, "flake": 1, "wear": 0.3, "move": 1, "detail": 0.6, "glint": 1, "amb": 1, "idle": 1, "knob": 0, "region": 0, "sw": 0, "cust": 0]
  static let imSliders: [(key: String, dial: Dial)] = [("out", ("Reactor output", 0.8, 0.2, 1.6, "%")), ("seam", ("Seam glow", 1, 0, 2, "%")), ("pulse", ("Pulse speed", 1, 0.3, 2.5, "x")), ("amb", ("Ambient level", 1, 0.15, 1.5, "%")), ("gloss", ("Lacquer gloss", 1, 0, 1.6, "%")), ("flake", ("Metal flake", 1, 0, 2, "%")), ("wear", ("Edge wear", 0.3, 0, 1, "%")), ("glint", ("Glints", 1, 0, 2, "%")), ("move", ("Plate movement", 1, 0, 2, "%")), ("detail", ("Panel detail", 0.6, 0, 1, "%"))]
  static let imSwatches: [(name: String, hex: String)] = [("Arc blue", "62C8FF"), ("Cold white", "E8F2FF"), ("Cyan", "3AE8FF"), ("Solar gold", "FFC45A"), ("Ultraviolet", "8A6BFF"), ("Crimson", "FF3A3A")]
  static let imPresets: [Preset] = [
    Preset(name: "Hot rod", about: "Red lacquer, gold, arc blue", values: ["out": 0.8, "seam": 1, "pulse": 1, "gloss": 1, "flake": 1, "wear": 0.3, "move": 1, "detail": 0.6, "glint": 1, "sw": 0, "cust": 0], colours: ["lac": "8E1418", "trim": "C9A14A"]),
    Preset(name: "Night ops", about: "Satin black, deep blue", values: ["out": 0.55, "seam": 0.7, "pulse": 0.8, "gloss": 0.45, "flake": 0.3, "wear": 0.12, "move": 0.8, "detail": 0.8, "glint": 0.6, "sw": 0, "cust": 1], colours: ["lac": "16171B", "trim": "464A52", "cc": "3A7BFF"]),
    Preset(name: "Prototype", about: "Bare brushed silver, worn", values: ["out": 0.9, "seam": 1.1, "pulse": 1.2, "gloss": 0.7, "flake": 0.15, "wear": 0.9, "move": 1.3, "detail": 1, "glint": 0.8, "sw": 1, "cust": 0], colours: ["lac": "A2A6AC", "trim": "8C8C88"]),
    Preset(name: "Deep space", about: "Midnight blue, silver, cyan", values: ["out": 0.9, "seam": 1.2, "pulse": 0.8, "gloss": 1.25, "flake": 1.7, "wear": 0.15, "move": 0.8, "detail": 0.7, "glint": 1.3, "sw": 2, "cust": 0], colours: ["lac": "13234A", "trim": "B8BCC2"]),
    Preset(name: "Heavy plate", about: "Gunmetal, bronze, solar gold", values: ["out": 1.1, "seam": 1.2, "pulse": 0.7, "gloss": 0.4, "flake": 0.4, "wear": 0.75, "move": 1.6, "detail": 1, "glint": 0.5, "sw": 3, "cust": 0], colours: ["lac": "3A3D42", "trim": "9A6A3A"]),
    Preset(name: "Pearl", about: "White lacquer, gold, cyan", values: ["out": 0.8, "seam": 0.9, "pulse": 1, "gloss": 1.2, "flake": 0.8, "wear": 0.08, "move": 1, "detail": 0.5, "glint": 1.2, "sw": 2, "cust": 0], colours: ["lac": "E6E2DA", "trim": "C9A14A"]),
  ]
  /// Iron Man's armour: lacquer.
  static let lacquers: [(name: String, hex: String)] = [("Hot rod red", "8E1418"), ("Satin black", "16171B"), ("Bare silver", "A2A6AC"), ("Midnight", "13234A"), ("Gunmetal", "3A3D42"), ("Pearl white", "E6E2DA")]
  /// Iron Man's armour: trim.
  static let trims: [(name: String, hex: String)] = [("Gold", "C9A14A"), ("Gunmetal", "464A52"), ("Silver", "B8BCC2"), ("Bronze", "9A6A3A"), ("Titanium", "8C8C88"), ("Black chrome", "2A2C30")]
  static let shared: [(key: String, dial: Dial)] = [("dur", ("Duration", 1, 0.4, 2.5, "dur")), ("str", ("Strength", 1, 0, 2, "%")), ("reach", ("Size and reach", 1, 0.5, 2, "%")), ("glow", ("Glow", 1, 0, 2, "%")), ("sparks", ("Sparks and embers", 1, 0, 2.5, "%")), ("smoke", ("Smoke", 1, 0, 2, "%")), ("delay", ("Delay", 0, 0, 0.8, "s")), ("echo", ("Echoes", 0, 0, 4, "n")), ("gap", ("Echo gap", 0.4, 0.15, 1.2, "s")), ("idleL", ("Idle level", 1, 0, 2, "%")), ("rspin", ("Rotor spin", 1, 0, 3, "x")), ("rheat", ("Rotor heat", 1, 0, 2, "%"))]
  static let glyphs: [(stem: Bool, strokes: [[Double]])] = [
    (true, [[0, -1, 0.6, -0.55], [-0.6, -1, 0, -0.45]]),
    (true, [[0, 0.1, 0.6, -0.4], [0, -0.15, 0.6, 0.35]]),
    (true, [[0.6, 0.2, 0.6, 1], [-0.6, 1, 0, 0.45]]),
    (false, [[-0.6, -1, 0, -0.45], [0, -1, 0.6, -0.55]]),
    (true, [[0, 0.1, 0.6, -0.4], [-0.6, -1, 0, -0.45]]),
    (true, [[0.6, 1, 0, 0.45], [0, -0.15, -0.6, 0.35]]),
    (true, [[0.6, 1, 0, 0.45], [0.6, -1, 0, -0.45]]),
    (true, [[-0.55, -0.2, 0.55, -0.2], [0.6, 0.2, 0.6, 1]]),
    (false, [[0, -0.15, 0.6, 0.35], [0, -1, 0.6, -0.55]]),
    (true, [[-0.6, 1, 0, 0.45], [0, 0.55, -0.6, 0.1]]),
    (true, [[0, -1, 0.6, -0.55], [-0.55, -0.2, 0.55, -0.2]]),
    (true, [[0, 0.1, 0.6, -0.4], [0, -0.15, 0.6, 0.35]]),
    (true, [[0.6, 1, 0, 0.45], [0, -0.15, -0.6, 0.35]]),
    (false, [[0, 0.55, -0.6, 0.1], [0, -1, 0.6, -0.55]]),
    (true, [[0, -0.15, -0.6, 0.35], [0.6, 0.2, 0.6, 1]]),
    (true, [[0, -0.15, -0.6, 0.35], [-0.6, 1, 0, 0.45]]),
  ]
  /// Dials that would show no difference, as "theme:effect:dial": never offered, only on plates, not on rings, not on the play disc.
  static let hidden: Set<String> = ["dd:0:1", "dd:20:1", "dd:21:0", "dd:21:1", "dd:22:rspin", "dd:22:smoke", "dd:22:sparks", "dd:23:0", "dd:24:glow", "dd:25:glow", "dd:25:smoke", "dd:26:1", "dd:26:glow", "dd:26:smoke", "dd:27:1", "dd:27:glow", "dd:2:0", "dd:2:reach", "dd:2:smoke", "dd:4:0", "dd:4:1", "dd:T0:glow", "dd:T0:reach", "dd:T33:glow", "dd:T33:reach", "dd:T34:glow", "dd:T35:glow", "gr:0:0", "gr:11:glow", "gr:12:0", "gr:12:glow", "gr:13:1", "gr:13:glow", "gr:16:1", "gr:17:glow", "gr:18:glow", "gr:1:sparks", "gr:2:glow", "gr:6:0", "gr:6:glow", "gr:T0:glow", "gr:T30:glow", "gr:T30:sparks", "gr:T31:0", "gr:T31:glow", "gr:T31:reach", "gr:T32:0", "gr:T32:glow", "gr:T32:reach", "gr:V41:glow", "gr:V42:0", "gr:V42:glow", "im:56:glow", "im:57:sparks", "im:59:1", "im:60:glow", "im:61:glow", "im:62:glow", "im:T72:0", "im:T72:reach", "im:V82:0"]
  static let platesOnly: Set<String> = ["dd:1:0", "dd:1:1", "dd:20:1", "dd:20:reach", "dd:23:0", "dd:23:glow", "dd:24:glow", "dd:24:reach", "dd:26:0", "dd:26:glow", "dd:2:0", "dd:2:1", "dd:2:glow", "dd:2:reach", "dd:4:1", "dd:4:glow", "dd:4:reach", "dd:4:smoke", "gr:0:0", "gr:0:1", "gr:0:glow", "gr:0:reach", "gr:10:0", "gr:11:1", "gr:12:0", "gr:12:1", "gr:13:glow", "gr:15:0", "gr:16:0", "gr:16:1", "gr:18:reach", "gr:1:0", "gr:1:glow", "gr:2:0", "gr:4:0", "gr:4:1", "gr:4:glow", "gr:6:1", "gr:6:dur", "gr:6:glow", "im:50:0", "im:52:glow", "im:54:0", "im:54:glow", "im:55:glow", "im:57:1", "im:57:glow", "im:57:reach", "im:59:glow", "im:60:1", "im:61:0", "im:61:reach", "im:62:str"]
  static let notOnRings: Set<String> = ["dd:0:0", "dd:0:1", "dd:0:dur", "dd:0:glow", "dd:22:0", "dd:22:1", "dd:24:0", "dd:25:1", "dd:26:dur", "dd:27:0", "gr:0:dur", "gr:0:glow", "gr:11:1", "gr:13:0", "gr:13:dur", "gr:15:sparks", "gr:16:1", "gr:17:1", "gr:1:1", "gr:4:0", "im:52:1", "im:53:0", "im:54:dur", "im:55:0", "im:55:1", "im:57:str", "im:61:1"]
  static let notOnPlay: Set<String> = ["dd:0:0", "dd:0:1", "dd:0:glow", "dd:0:rheat", "dd:1:rheat", "dd:1:rspin", "dd:20:rheat", "dd:20:rspin", "dd:21:glow", "dd:21:rheat", "dd:22:rheat", "dd:23:rheat", "dd:24:rheat", "dd:25:rheat", "dd:26:rheat", "dd:26:rspin", "dd:27:0", "dd:27:glow", "dd:27:rheat", "dd:27:rspin", "dd:2:rheat", "dd:2:rspin", "dd:4:rheat", "dd:4:rspin", "gr:10:rheat", "gr:10:rspin", "gr:12:rspin", "gr:13:rheat", "gr:13:rspin", "gr:14:0", "gr:15:0", "gr:15:rspin", "gr:1:rheat", "gr:1:rspin", "gr:2:1", "gr:4:0", "gr:4:dur", "gr:6:0", "im:50:glow", "im:50:rspin", "im:52:0", "im:52:1", "im:53:rspin", "im:54:1", "im:54:rspin", "im:55:0", "im:55:1", "im:57:0", "im:59:rspin", "im:61:1", "im:62:0", "im:63:rspin"]
}
