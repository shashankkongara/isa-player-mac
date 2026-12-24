
class Component extends DCLogic {
  constructor(p){ super(p); this.state = {look:'im', playing:true, fillOn:true, rev:0};
    this.t = 1337; this.vol = .7; this.muted = false; this.volDrag = 0;
    this.btn = {}; KEYS.forEach((k) => { this.btn[k] = this.fresh(); }); this.parts = []; this.ptr = null; this.hov = null; this.down = null; this.rects = {}; this.conts = []; this.kinds = {};
    this.kx = null; this.vel = 0; this.trail = null; this.seekH = 0; this.rot = 0; this.T = 0; this.clock = 0; this.last = 0; this.drag = false; this.acc = 0; this.queue = []; this.clip = null; this.toast = ''; this.lastKey = 'play';
    this.opts = {gr:this.defTheme('gr'), dd:this.defTheme('dd'), im:this.defTheme('im')}; this.imChase = 0; this.imPow = 1; this.imSurge = 0; this.imLastT = null;
    this.ui = {layout:'info', sel:{gr:'play', dd:'play', im:'play'}, preset:{gr:0, dd:0, im:0}, backdrop:'dusk', reduce:0, focus:0, auto:1, favs:[]};
    try { var sv = JSON.parse(localStorage.getItem(STORE) || 'null'); if (sv) this.load(sv); } catch (e) {}
    this.stageEl = null; this.stageRef = (el) => { this.stageEl = el; }; }
  defTheme(th){ var o = clone(GDEF[th]); o.ctl = {}; KEYS.forEach((k) => { o.ctl[k] = ctlDef(th, k); }); return o; }
  /* accept saved or imported settings, keeping only known keys and valid effect ids */
  cleanTheme(th, src){ var o = this.defTheme(th); if (!src || typeof src !== 'object') return o;
    Object.keys(GDEF[th]).forEach((key) => { if (src[key] !== undefined && typeof src[key] === typeof GDEF[th][key]) o[key] = src[key]; });
    KEYS.forEach((k) => { var s = src.ctl && src.ctl[k]; if (!s || typeof s !== 'object') return; var d = o.ctl[k];
      Object.keys(d).forEach((key) => { if (key !== 'sp' && s[key] !== undefined && typeof s[key] === typeof d[key]) d[key] = s[key]; });
      if (s.sp && typeof s.sp === 'object') Object.keys(s.sp).forEach((id) => { if (Array.isArray(s.sp[id])) d.sp[id] = s.sp[id].map(Number).slice(0, 3); });
      if (!fxList(th, k).some((f) => f.id === d.fx)) d.fx = SIG[th][k]; });
    return o; }
  load(sv){ if (sv.opts) { this.opts.gr = this.cleanTheme('gr', sv.opts.gr); this.opts.dd = this.cleanTheme('dd', sv.opts.dd); this.opts.im = this.cleanTheme('im', sv.opts.im); }
    if (sv.ui) { var u = sv.ui; if (LAYOUTS.some((l) => l.id === u.layout)) this.ui.layout = u.layout; if (u.sel) ['gr','dd','im'].forEach((th) => { if (KEYS.indexOf(u.sel[th]) >= 0) this.ui.sel[th] = u.sel[th]; });
      if (u.preset) this.ui.preset = Object.assign(this.ui.preset, u.preset); if (BACKDROPS.some((b) => b[0] === u.backdrop)) this.ui.backdrop = u.backdrop;
      this.ui.reduce = u.reduce ? 1 : 0; this.ui.auto = u.auto === 0 ? 0 : 1; if (Array.isArray(u.favs)) this.ui.favs = u.favs.filter((f) => f && f.name && f.data).slice(0, 12); }
    if (sv.look === 'dd' || sv.look === 'gr' || sv.look === 'im') this.state.look = sv.look; if (!sv.opts || !sv.opts.im) this.state.look = 'im'; }
  fresh(){ return {h:0, ff:0, fT:-1, fEl:0, cT:0, ix:0, iy:0, bp:0, ch:0, press:0, spin:0, spinV:0, gp:0, gI:0, a0:0, dir:0, sw:1, on:0, act:0, aT:-1, el:0, side:1, lit:0, cd:null}; }
  th(){ return this.state.look; }
  ctl(k, th){ return this.opts[th || this.state.look].ctl[k]; }
  spv(k, i, th){ th = th || this.state.look; var c = this.ctl(k, th), f = fxOf(th, k, c.fx), d = f.sp[i]; if (!d) return 1; var a = c.sp[f.id]; return a && a[i] != null ? a[i] : d[1]; }
  save(silent){ try { localStorage.setItem(STORE, JSON.stringify({v:8, look:this.state.look, opts:this.opts, ui:this.ui})); } catch (e) {} if (!silent) this.setState({rev: this.state.rev + 1}); }
  componentDidMount(){
    this.mq = window.matchMedia('(prefers-reduced-motion: reduce)');
    this.onPM = (e) => this.pmove(e); this.onPD = (e) => this.pdown(e); this.onPU = (e) => this.pup(e);
    this.onClick = (e) => this.click(e); this.onKey = (e) => this.key(e); this.onInput = (e) => this.input(e, false); this.onChange = (e) => this.input(e, true);
    window.addEventListener('pointermove', this.onPM); window.addEventListener('pointerdown', this.onPD); window.addEventListener('pointerup', this.onPU); window.addEventListener('pointercancel', this.onPU);
    document.addEventListener('click', this.onClick); document.addEventListener('keydown', this.onKey); document.addEventListener('input', this.onInput); document.addEventListener('change', this.onChange);
    this.onResize = () => this.size(); window.addEventListener('resize', this.onResize);
    this.size(); this.restart(); }
  componentWillUnmount(){ cancelAnimationFrame(this.raf); clearTimeout(this.seqT); ['pointermove','pointerdown','pointerup','pointercancel','resize'].forEach((n, i) => window.removeEventListener(n, [this.onPM, this.onPD, this.onPU, this.onPU, this.onResize][i]));
    document.removeEventListener('click', this.onClick); document.removeEventListener('keydown', this.onKey); document.removeEventListener('input', this.onInput); document.removeEventListener('change', this.onChange); }
  componentDidUpdate(){ this.size(); }
  reduced(){ return !!(this.ui.reduce || (this.mq && this.mq.matches)); }
  restart(){ cancelAnimationFrame(this.raf); this.last = 0; var loop = (ms) => { if (this.manual) return; this.tick(ms/1000); this.raf = requestAnimationFrame(loop); }; this.raf = requestAnimationFrame(loop); }
  size(){ var s = this.stageEl; if (!s) return; this.boundEl = s; var focus = !!this.ui.focus; this.dpr = Math.min(focus ? 3 : 2, (window.devicePixelRatio || 1)*(focus ? 1.5 : 1)); var W = s.clientWidth, H = s.clientHeight, d = this.dpr;
    this.vis = s.querySelector('canvas[data-gl]'); this.fr = s.querySelector('canvas[data-front]'); if (!this.vis || !this.fr) return;
    var key = W + 'x' + H + '@' + d + ':' + this.ui.backdrop, changed = key !== this.sizeKey; this.sizeKey = key; this.W = W; this.H = H;
    [this.vis, this.fr].forEach((c) => { if (c.width !== Math.round(W*d) || c.height !== Math.round(H*d)) { c.width = Math.round(W*d); c.height = Math.round(H*d); } }); this.vctx = this.vis.getContext('2d'); this.fctx = this.fr.getContext('2d');
    if (!this.glc) { this.glc = document.createElement('canvas'); }
    if (changed) { this.glc.width = Math.round(W*d); this.glc.height = Math.round(H*d); this.filmC = document.createElement('canvas'); paintFilm(this.filmC, W, H, Math.min(d, 2), this.ui.backdrop);
      this.filmB = document.createElement('canvas'); this.filmB.width = Math.round(W*Math.min(d, 2)/2); this.filmB.height = Math.round(H*Math.min(d, 2)/2); var b = this.filmB.getContext('2d'); b.filter = 'blur(' + Math.round(9*Math.min(d, 2)) + 'px)'; b.drawImage(this.filmC, 0, 0, this.filmB.width, this.filmB.height);
      if (!this.gl) this.initGL(); this.upload(); }
    if (!this.gl) s.classList.add('fallback');
    this.measure(); }
  initGL(){ var gl = this.glc.getContext('webgl', {premultipliedAlpha:false, alpha:false, antialias:false, preserveDrawingBuffer:true}); if (!gl) return; this.gl = gl;
    var sh = (type, src) => { var o = gl.createShader(type); gl.shaderSource(o, src); gl.compileShader(o); if (!gl.getShaderParameter(o, gl.COMPILE_STATUS)) console.error(gl.getShaderInfoLog(o)); return o; };
    var pr = gl.createProgram(); gl.attachShader(pr, sh(gl.VERTEX_SHADER, VS)); gl.attachShader(pr, sh(gl.FRAGMENT_SHADER, FS)); gl.linkProgram(pr);
    if (!gl.getProgramParameter(pr, gl.LINK_STATUS)) { console.error(gl.getProgramInfoLog(pr)); this.gl = null; return; } gl.useProgram(pr); this.pr = pr;
    var b = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, b); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1,-1,1,-1,-1,1,1,1]), gl.STATIC_DRAW);
    var loc = gl.getAttribLocation(pr, 'p'); gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, 2, gl.FLOAT, false, 0, 0);
    this.u = {}; ['res','k','tm','gm','rm','film','filmB','bR','bA','bB','bC','bD','bE','bF','bG','bH','bI','sk','kn','tr','ptr','o1','o2','o3','o4','o5','o6','cR','cP','pe','pw','LC','GM','sq','sq2','vq','vq2'].forEach((n) => { this.u[n] = gl.getUniformLocation(pr, n); });
    this.tex = [gl.createTexture(), gl.createTexture()]; gl.uniform1i(this.u.film, 0); gl.uniform1i(this.u.filmB, 1);
    this.ua = {}; ['bR','bA','bB','bC','bD','bE','bF','bG','bH','bI'].forEach((n) => { this.ua[n] = new Float32Array(64); }); this.ua.cR = new Float32Array(16); this.ua.cP = new Float32Array(16); }
  upload(){ var gl = this.gl; if (!gl) return; [this.filmC, this.filmB].forEach((c, i) => { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, this.tex[i]);
      gl.texImage2D(gl.TEXTURE_2D, 0, gl.RGB, gl.RGB, gl.UNSIGNED_BYTE, c); [gl.TEXTURE_WRAP_S, gl.TEXTURE_WRAP_T].forEach((w) => gl.texParameteri(gl.TEXTURE_2D, w, gl.CLAMP_TO_EDGE));
      gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MIN_FILTER, gl.LINEAR); gl.texParameteri(gl.TEXTURE_2D, gl.TEXTURE_MAG_FILTER, gl.LINEAR); }); }
  /* geometry of the active layout only: controls, their kind (0 plate, 1 ring, 2 play disc, 3 flush cell, 4 timeline, 5 volume slider) and the containers */
  measure(){ var s = this.stageEl; if (!s) return; var lay = s.querySelector('[data-lay="' + this.ui.layout + '"]'); if (!lay) return; var b = s.getBoundingClientRect(); var z = b.width/s.clientWidth || 1; this.zoom = z; var r = {}, kd = {};
    lay.querySelectorAll('[data-k]').forEach((e) => { var q = e.getBoundingClientRect(); if (q.width < 1) return; var sv = e.querySelector('svg:not(.i-pl)') || e.querySelector('svg'), si = sv ? sv.getBoundingClientRect() : null, k = e.dataset.k;
      var rad = parseFloat(getComputedStyle(e).borderTopLeftRadius) || 0;
      r[k] = {x:(q.left - b.left)/z, y:(q.top - b.top)/z, w:q.width/z, h:q.height/z, icx: si && si.width ? (si.left + si.width/2 - b.left)/z : null, rad: Math.min(rad, q.height/z/2)}; var rg = document.createRange(); rg.selectNodeContents(e); var lq = rg.getBoundingClientRect(); if (lq.width > 1) r[k].lb = [(lq.left - b.left)/z, (lq.top - b.top)/z, (lq.right - b.left)/z, (lq.bottom - b.top)/z]; kd[k] = parseInt(e.dataset.kind || '0'); });
    var cs = []; lay.querySelectorAll('[data-cont]').forEach((e) => { var q = e.getBoundingClientRect(); var rad = parseFloat(getComputedStyle(e).borderTopLeftRadius) || 0; cs.push({x:(q.left - b.left)/z, y:(q.top - b.top)/z, w:q.width/z, h:q.height/z, rad:Math.min(rad, q.height/z/2), el:e}); });
    this.rects = r; this.kinds = kd; this.conts = cs.slice(0, 4);
    this.btnEls = {}; lay.querySelectorAll('[data-k]').forEach((e) => { this.btnEls[e.dataset.k] = e; }); }
  /* JS-side kind: rings and the disc are circles, everything else a box */
  kd(k){ var v = this.kinds[k]; return v === 1 ? 1 : v === 2 ? 2 : 0; }
  geo(k){ var r = this.rects[k]; if (!r) return null; var kind = this.kd(k), cx = r.x + r.w/2, cy = r.y + r.h/2, R = kind === 1 ? r.w/2 - 3.5 : kind === 2 ? r.w/2 : Math.min(r.w, r.h)/2;
    return {x:r.x, y:r.y, w:r.w, h:r.h, cx:cx, cy:cy, R:R, rt: kind === 1 ? R*.87 : R*.88, rad: kind ? R : (r.rad || 11), circ: kind > 0, kind:kind, flush: this.kinds[k] === 3}; }
  rel(e){ var s = this.stageEl; if (!s) return null; var b = s.getBoundingClientRect(), z = this.zoom || 1; var p = {x:(e.clientX - b.left)/z, y:(e.clientY - b.top)/z}; return (p.x >= 0 && p.y >= 0 && p.x <= this.W && p.y <= this.H) ? p : null; }
  hitKey(p){ if (!p) return null; for (var k of KEYS) { var r = this.rects[k]; if (!r || k === 'seek' || k === 'volS') continue; var kd = this.kd(k); if (kd) { if (Math.hypot(p.x - r.x - r.w/2, p.y - r.y - r.h/2) <= r.w/2) return k; } else if (p.x >= r.x && p.x <= r.x + r.w && p.y >= r.y && p.y <= r.y + r.h) return k; } return null; }
  onSeek(p){ var r = this.rects.seek; return p && r && p.x >= r.x - 6 && p.x <= r.x + r.w + 6 && p.y >= r.y - 8 && p.y <= r.y + r.h + 8; }
  onVol(p){ var r = this.rects.volS; return p && r && p.x >= r.x - 4 && p.x <= r.x + r.w + 4 && p.y >= r.y - 4 && p.y <= r.y + r.h + 4; }
  pmove(e){ if (this.sl) { this.slMove(e); return; } this.ptr = this.rel(e); this.hov = this.hitKey(this.ptr); if (this.onVol(this.ptr)) this.hov = 'volS';
    if (this.drag && this.ptr) this.seekTo(this.ptr.x, false); if (this.vdrag && this.ptr) this.volTo(this.ptr.x); }
  pdown(e){ var sl = e.target && e.target.closest && e.target.closest('[data-sl]'); if (sl && sl.dataset.sl) { this.slStart(sl, e); return; }
    var p = this.rel(e); if (!p) return; this.ptr = p;
    if (this.onSeek(p)) { this.drag = true; this.seekTo(p.x, true); this.dragFrom = this.t; } else if (this.onVol(p)) { this.vdrag = true; this.volTo(p.x); this.trigger('volS'); } else this.down = this.hitKey(p); }
  pup(e){ if (this.sl) { this.slEnd(); return; } if (this.drag && this.dragFrom != null && Math.abs(this.t - this.dragFrom) > 1) { var r0 = this.rects.seek, dir = this.t >= this.dragFrom ? 1 : -1, back = r0 ? 24/r0.w*DUR : 2; this.drag = false; this.startTrail(Math.max(0, Math.min(DUR, this.t - dir*back)), this.t); if (this.trail) this.trail.land = 1; } this.dragFrom = null; this.drag = false; this.vdrag = false; this.down = null; }
  seekTo(x, jump){ var r = this.rects.seek; if (!r) return; var to = clamp01((x - r.x)/r.w)*DUR; if (jump && Math.abs(to - this.t)/DUR*r.w > 30) { this.startTrail(this.t, to); } this.t = to; this.timeLabels(); }
  volTo(x){ var r = this.rects.volS; if (!r) return; var v = clamp01((x - r.x - 5)/(r.w - 10)); this.volMove = Math.abs(v - this.vol); this.vol = v; this.muted = false; var s = this.btn.volS; if (s.aT > .3) { s.el = .05; s.aT = .05; } }
  startTrail(a, b){ var r = this.rects.seek; if (!r) return; var x0 = r.x + r.w*a/DUR, x1 = r.x + r.w*b/DUR, dir = x1 >= x0 ? 1 : -1, vx0 = Math.abs(x1 - x0) < 120 ? Math.max(r.x, Math.min(r.x + r.w, x1 - dir*120)) : x0;
    this.trail = {x0: x0, x1: x1, vx0: vx0, t:0, I:1, short: Math.abs(x1 - x0) < 120}; this.trigger('seek'); }
  skip(d){ var from = this.t, to = Math.max(0, Math.min(DUR, from + d)); this.startTrail(from, to); this.t = to; this.timeLabels(); }
  fmt(s){ s = Math.round(s); var m = Math.floor(s/60), x = s % 60; return (m < 10 ? '0' : '') + m + ':' + (x < 10 ? '0' : '') + x; }
  timeLabels(){ var s = this.stageEl; if (!s) return; var a = this.fmt(this.t), b = '-' + this.fmt(DUR - this.t); s.querySelectorAll('[data-tn]').forEach((e) => { if (e.textContent !== a) e.textContent = a; }); s.querySelectorAll('[data-tl]').forEach((e) => { if (e.textContent !== b) e.textContent = b; }); }
  /* clicks: stage controls by data-k, studio by data-a */
  click(e){ var t = e.target; if (!t || !t.closest) return; var a = t.closest('[data-a]'); if (a) { this.act(a.dataset.a, a.dataset.v, a); return; }
    var k = t.closest('[data-k]'); if (k && this.stageEl && this.stageEl.contains(k)) { var key = k.dataset.k; if (key === 'seek' || key === 'volS') return; this.fire(key); } }
  key(e){ var t = e.target; if (!t || !t.closest) return; var sl = t.closest('[data-sl]');
    if (sl && sl.dataset.sl && (e.key === 'ArrowLeft' || e.key === 'ArrowRight' || e.key === 'ArrowUp' || e.key === 'ArrowDown')) { e.preventDefault(); var d = this.slDef(sl.dataset.sl); if (!d) return; var st = (d.max - d.min)/(d.fmt === 'n' ? (d.max - d.min) : 40)*(e.key === 'ArrowLeft' || e.key === 'ArrowDown' ? -1 : 1); this.slSet(sl.dataset.sl, this.slGet(sl.dataset.sl) + st); this.save(); this.autoPrev(sl.dataset.sl); return; }
    var k = t.closest('[data-k]'); if (k && (k.dataset.k === 'seek' || k.dataset.k === 'volS') && (e.key === 'ArrowLeft' || e.key === 'ArrowRight')) { e.preventDefault(); var dir = e.key === 'ArrowLeft' ? -1 : 1;
      if (k.dataset.k === 'seek') this.skip(15*dir); else { this.vol = clamp01(this.vol + .1*dir); this.trigger('volS'); } } }
  input(e, commit){ var t = e.target; if (!t || !t.dataset) return; if (t.dataset.io !== undefined) { this.ioText = t.value; return; }
    if (t.dataset.col === 'theme') { var o = this.opts[this.th()]; o.cc = t.value; o.cust = 1; if (commit) this.save(); }
    else if (t.dataset.col === 'lac' || t.dataset.col === 'trim') { var oi = this.opts.im; oi[t.dataset.col] = t.value; this.ui.preset.im = -1; if (commit) this.save(); }
    else if (t.dataset.col === 'ctl') { var c = this.ctl(this.ui.sel[this.th()]); c.col = t.value; c.colOn = 1; if (commit) { this.save(); this.autoPrev('col'); } }
    else if (t.dataset.file !== undefined && commit && t.files && t.files[0]) { var rd = new FileReader(); rd.onload = () => { this.importText(String(rd.result)); }; rd.readAsText(t.files[0]); t.value = ''; } }
