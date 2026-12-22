'use strict';
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const I = {
 vol:'<path d="M4 9h4l5-4v14l-5-4H4z"/><path d="M16.5 8.5a5 5 0 0 1 0 7M19 6a8.5 8.5 0 0 1 0 12"/>', audio:'<path d="M5 10v4M9 7v10M13 4v16M17 8v8M21 11v2"/>',
 subs:'<rect x="3" y="5" width="18" height="14" rx="2.5"/><path d="M7 12h4M13 12h4M7 15.5h7"/>', isa:'<path d="M10 3l1.8 5.2L17 10l-5.2 1.8L10 17l-1.8-5.2L3 10l5.2-1.8z"/><path d="M18 15l.8 2.2L21 18l-2.2.8L18 21l-.8-2.2L15 18l2.2-.8z"/>',
 fill:'<rect x="3" y="6" width="18" height="12" rx="2.5"/><rect x="6" y="9" width="12" height="6" rx="1" fill="currentColor"/>', settings:'<path d="M4 8h9M17.4 8H20M4 16h2.6M11.4 16H20"/><circle cx="15" cy="8" r="2.4"/><circle cx="9" cy="16" r="2.4"/>',
 full:'<path d="M4 9V4h5M20 9V4h-5M4 15v5h5M20 15v5h-5"/>', next:'<path d="M6 5.5v13l9-6.5z" fill="currentColor"/><path d="M18.5 5.5v13"/>', pip:'<rect x="3" y="5" width="18" height="14" rx="2.5"/><rect x="12" y="11.5" width="6.5" height="5" rx="1" fill="currentColor"/>',
 back:'<path d="M5 12a7 7 0 1 0 2.2-5.1"/><path d="M7 3v4h4"/><text x="12" y="15" font-size="7.4" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none">15</text>', fwd:'<path d="M19 12a7 7 0 1 1-2.2-5.1"/><path d="M17 3v4h-4"/><text x="12" y="15" font-size="7.4" font-weight="700" text-anchor="middle" fill="currentColor" stroke="none">15</text>'};
const icon = (k, s = 20) => k === 'play' ? `<svg class="pa" width="24" height="24" viewBox="0 0 24 24" fill="currentColor"><rect x="6" y="5" width="4" height="14" rx="1.2"/><rect x="14" y="5" width="4" height="14" rx="1.2"/></svg><svg class="pl" width="24" height="24" viewBox="0 0 24 24" fill="currentColor"><path d="M8 5.5v13l10.5-6.5z"/></svg>`
 : `<svg width="${s}" height="${s}" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round">${I[k]}</svg>`;

/* ---- the four bar layouts, as in the app. Kinds: 0 plate, 1 cell, 2 ring, 3 disc, 4 rail ---- */
const b = (k, kind, w, h, r, body) => `<button class="c k${kind}" data-k="${k}" data-kind="${kind}" data-r="${r}" aria-label="${NAMES[k]}" style="width:${w}px;height:${h}px">${body}</button>`;
const plate = (k, w, label) => b(k, 0, w, 50, 12, icon(k === 'speed' ? 'settings' : k) + `<span>${label || NAMES[k]}</span>`);
const cell = (k, w = 44, h = 44) => b(k, 1, w, h, 11, k === 'speed' ? '<b>1×</b>' : icon(k));
const ring = (k, s = 48) => b(k, 2, s, s, s / 2, icon(k, s * .54));
const disc = (s) => b('play', 3, s, s, s / 2, icon('play'));
const rail = '<div class="row"><span class="tm now"></span><div class="c rail" data-k="seek" data-kind="4" data-r="5" role="slider" tabindex="0" aria-label="Timeline" aria-valuemin="0" aria-valuemax="100"></div><span class="tm left"></span></div>';
const vol = (w) => `<div class="c rail" data-k="volS" data-kind="4" data-r="5" role="slider" tabindex="0" aria-label="Volume" aria-valuemin="0" aria-valuemax="100" style="width:${w}px;flex:none"></div>`;
const gp = (...x) => `<div class="grp">${x.join('')}</div>`;
const VIEW = {
 info: () => `<div class="bar info">${rail}<div class="row sp">${gp(cell('vol'), vol(104), plate('next', 104), plate('speed', 108, '1× speed'))}${gp(ring('back'), disc(66), ring('fwd'))}${gp(plate('audio', 108), plate('subs', 126), plate('isa', 112), cell('settings'), cell('fill'), cell('full'))}</div></div>`,
 pill: () => `<div class="bar pill">${rail}<div class="box">${gp(cell('vol'), vol(96), cell('audio'), cell('subs'))}${gp(cell('back'), disc(56), cell('fwd'))}${gp(cell('speed'), cell('isa'), cell('fill'), cell('settings'), cell('full'))}</div></div>`,
 panel: () => `<div class="bar panel box">${rail}<div class="row sp">${gp(cell('vol'), vol(100), plate('subs', 122), plate('audio', 104))}${gp(ring('back', 46), disc(60), ring('fwd', 46))}${gp(plate('speed', 108, '1× speed'), plate('isa', 108), cell('fill'), cell('pip'), cell('full'))}</div></div>`,
 capsules: () => `<div class="bar caps">${rail}<div class="row sp"><div class="box">${cell('back')}${disc(54)}${cell('fwd')}${cell('next')}</div><div class="box">${cell('vol')}${vol(110)}</div><div class="box">${cell('audio')}${cell('subs')}${cell('speed')}</div><div class="box">${cell('isa')}${cell('fill')}${cell('full')}</div></div></div>`};

/* ---- state ---- */
const KEY = 'isa-hero-studio-1';
const own = (th, k) => { const o = {fx: THEMES[th].sig[k], curve: 0, mirror: 0, sp: {}}; OWN.forEach((d) => o[d[0]] = d[2]); return o; };
const fresh = (th) => { const t = THEMES[th], o = {body: t.body, light: t.light, all: {}, ctl: {}}; WIDE.forEach((d) => o[d[0]] = d[2]); Object.keys(NAMES).forEach((k) => o.ctl[k] = own(th, k)); return o; };
var st = {th: 'titan', lay: 'info', sel: 'isa', scene: 0, playing: 1, at: .34, vol: .7, o: {}};
Object.keys(THEMES).forEach((k) => st.o[k] = fresh(k));
const merge = (d) => { if (!d) return; for (const k of ['th', 'lay', 'sel', 'scene', 'at', 'vol']) if (k in d) st[k] = d[k]; for (const t in d.o || {}) if (st.o[t]) { const {ctl, ...r} = d.o[t]; Object.assign(st.o[t], r); for (const c in ctl || {}) if (st.o[t].ctl[c]) Object.assign(st.o[t].ctl[c], ctl[c]); } };
try { merge(JSON.parse(localStorage.getItem(KEY))); } catch (e) {}
const save = () => { try { localStorage.setItem(KEY, JSON.stringify(st)); } catch (e) {} };
const O = () => st.o[st.th], T = () => THEMES[st.th], isRail = (k) => k === 'seek' || k === 'volS';
const fxOf = (k) => isRail(k) ? T().rail[O().ctl[k].fx] : T().fx[O().ctl[k].fx];
const special = (k) => { const c = O().ctl[k], f = fxOf(k); return [3, 4].map((i) => f[i] ? (c.sp[c.fx + ':' + i] ?? f[i][1]) : 1); };
const hex = (h) => [1, 3, 5].map((i) => parseInt(h.substr(i, 2), 16) / 255);

/* ---- drawing ---- */
const stage = $('#stage'), cv = $('#gl'), gl = cv.getContext('webgl', {alpha: true, premultipliedAlpha: true, antialias: false, preserveDrawingBuffer: true});
let prog = {}, buf, items = {}, U = 1, dpr = 1, SW = 1200, SHt = 500;
const reduce = matchMedia('(prefers-reduced-motion: reduce)');
function program(k) {
 if (prog[k]) return prog[k];
 const mk = (t, s) => { const x = gl.createShader(t); gl.shaderSource(x, s); gl.compileShader(x); if (!gl.getShaderParameter(x, gl.COMPILE_STATUS)) throw new Error(k + ': ' + gl.getShaderInfoLog(x)); return x; };
 const p = gl.createProgram(); gl.attachShader(p, mk(gl.VERTEX_SHADER, VERT)); gl.attachShader(p, mk(gl.FRAGMENT_SHADER, COMMON + SH[k])); gl.bindAttribLocation(p, 0, 'q'); gl.linkProgram(p);
 if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(p));
 const u = {}; for (const n of 'H P O E Z K R T S V A F M W X D G Q C B'.split(' ')) u[n] = gl.getUniformLocation(p, n); return prog[k] = {p, u};
}
function measure() {
 const s = $('#fit').getBoundingClientRect(); U = s.width / SW; dpr = Math.min(devicePixelRatio || 1, 2);
 const w = Math.round(s.width * dpr), h = Math.round(s.height * dpr); if (cv.width !== w || cv.height !== h) { cv.width = w; cv.height = h; }
 const old = items; items = {};
 $$('#bar .c').forEach((el, i) => { const r = el.getBoundingClientRect(), k = el.dataset.k, kind = +el.dataset.kind; items[k] = Object.assign({hov: 0, a: -1, px: 0, py: 0, from: 0, land: -1, drag: 0, q: []}, old[k], {el, kind, rad: +el.dataset.r, w: r.width / U, h: r.height / U, x: (r.left - s.left) / U, y: (r.top - s.top) / U, seed: 1 + i * 1.37}); });
}
const curve = (x, c) => c === 1 ? Math.pow(x, .62) : c === 2 ? Math.pow(x, 1.5) : c === 3 ? x + .16 * Math.sin(x * 6.2832) : x;
let clock = 0, last = 0, manual = false;
function draw() {
 const t = T(), o = O(), g = program(st.th), u = g.u; gl.viewport(0, 0, cv.width, cv.height); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); gl.useProgram(g.p);
 gl.enable(gl.BLEND); gl.blendFunc(gl.ONE, gl.ONE_MINUS_SRC_ALPHA); gl.uniform2f(u.Z, SW, SHt); gl.uniform1f(u.X, U * dpr); gl.uniform1f(u.T, reduce.matches ? 2 : clock); gl.uniform1f(u.W, st.playing); gl.uniform3fv(u.C, hex(o.light)); gl.uniform3fv(u.B, hex(o.body)); gl.uniform4f(u.G, o.rest, o.texture, o.shine, o.edge);
 for (const k in items) {
  const i = items[k], c = o.ctl[k], rl = i.kind === 4; let hw = i.w / 2, hh = i.h / 2, A = -1; const f = fxOf(k), s = special(k);
  if (!rl && i.a >= 0) { const L = f[2] * c.dur; let a = i.a - c.delay; const n = c.echo; if (a >= 0) { const e = Math.min(n, Math.floor(a / c.gap)); a -= e * c.gap; if (reduce.matches) A = i.a < 1.4 ? .4 : -1; else if (a < L) A = curve(a / L, c.curve) * f[2]; else if (e >= n) i.a = -1; } }
  const at = (k === 'seek' ? st.at : st.vol) * i.w;
  gl.uniform2f(u.H, hw, hh); gl.uniform2f(u.O, i.x + hw, i.y + hh); gl.uniform2f(u.P, i.px, i.py); gl.uniform2f(u.E, s[0], s[1]); gl.uniform1f(u.K, i.kind); gl.uniform1f(u.R, Math.min(i.rad, hh)); gl.uniform1f(u.S, i.seed); gl.uniform1f(u.V, i.hov); gl.uniform1f(u.A, A); gl.uniform1f(u.F, c.fx); gl.uniform1f(u.M, c.mirror);
  gl.uniform4f(u.D, c.strength, c.reach, c.glow, 1); gl.uniform4f(u.Q, at, i.from, rl && i.land >= 0 && !reduce.matches ? i.land / c.dur : -1, i.drag); gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4);
 }
}
function tick(dt) {
 clock += dt * O().speed; if (st.playing) st.at = Math.min(1, st.at + dt / DUR);
 for (const k in items) { const i = items[k]; const h = hot === k ? 1 : 0; i.hov += (h - i.hov) * (1 - Math.exp(-dt / (h ? .06 : .22))); if (i.a >= 0) i.a += dt; if (i.land >= 0) { i.land += dt; if (i.land > 4 * O().ctl[k].dur) i.land = -1; } i.drag += ((drag === k ? 1 : 0) - i.drag) * (1 - Math.exp(-dt / .09)); }
}
const mmss = (s) => `${Math.floor(s / 3600)}:${String(Math.floor(s / 60) % 60).padStart(2, '0')}:${String(Math.floor(s % 60)).padStart(2, '0')}`;
function times() { for (const k of ['seek', 'volS']) items[k]?.el.setAttribute('aria-valuenow', Math.round((k === 'seek' ? st.at : st.vol) * 100));  const n = $('#bar .now'), l = $('#bar .left'); if (n) { n.textContent = mmss(st.at * DUR); l.textContent = '−' + mmss((1 - st.at) * DUR); } }
let seen = true; new IntersectionObserver((e) => { seen = e[0].isIntersecting; }).observe(stage);
function loop(ms) { requestAnimationFrame(loop); if (manual) return; const dt = Math.min(.05, (ms - last) / 1000 || .016); last = ms; if (!seen || document.hidden) return; tick(dt); draw(); if ((ms / 500 | 0) !== loop.s) { loop.s = ms / 500 | 0; times(); } }

/* ---- pressing ---- */
let hot = null, drag = null;
function fire(k, x, y) { const i = items[k]; if (!i) return; i.px = x ?? 0; i.py = y ?? 0; i.a = 0; }
function jump(k, to) { const i = items[k]; if (!i) return; i.from = (k === 'seek' ? st.at : st.vol) * i.w; if (k === 'seek') st.at = to; else st.vol = to; i.land = 0; times(); }
function setAt(k, e) { const r = items[k].el.getBoundingClientRect(), v = Math.max(0, Math.min(1, (e.clientX - r.left) / r.width)); if (k === 'seek') st.at = v; else st.vol = v; times(); }
stage.addEventListener('pointerover', (e) => { const c = e.target.closest('.c'); if (e.pointerType !== 'touch') hot = c ? c.dataset.k : null; });
stage.addEventListener('pointerleave', () => hot = null);
stage.addEventListener('pointerdown', (e) => { const c = e.target.closest('.c'); if (!c) return; const k = c.dataset.k, i = items[k];
 if (i.kind === 4) { drag = k; i.from = (k === 'seek' ? st.at : st.vol) * i.w; i.land = -1; c.setPointerCapture(e.pointerId); setAt(k, e); } else { const r = c.getBoundingClientRect(); fire(k, (e.clientX - r.left) / U - i.w / 2, (e.clientY - r.top) / U - i.h / 2); c.dataset.done = 1; } pick(k); });
stage.addEventListener('pointermove', (e) => { if (drag) setAt(drag, e); });
const up = () => { if (drag) { items[drag].land = 0; drag = null; save(); } }; stage.addEventListener('pointerup', up); stage.addEventListener('pointercancel', up);
stage.addEventListener('click', (e) => { const c = e.target.closest('button.c'); if (!c) return; const k = c.dataset.k; if (!c.dataset.done) { fire(k); pick(k); } delete c.dataset.done; if (k === 'play') { st.playing ^= 1; stage.classList.toggle('paused', !st.playing); } if (k === 'back') jump('seek', Math.max(0, st.at - 15 / DUR)); if (k === 'fwd') jump('seek', Math.min(1, st.at + 15 / DUR)); });
stage.addEventListener('keydown', (e) => { const c = e.target.closest('.rail'); if (!c) return; const d = {ArrowLeft: -.02, ArrowRight: .02}[e.key]; if (!d) return; e.preventDefault(); const k = c.dataset.k; jump(k, Math.max(0, Math.min(1, (k === 'seek' ? st.at : st.vol) + d))); });

/* ---- the page ---- */
const fmt = (v, d) => d[4] >= 4 && Number.isInteger(d[2]) ? Math.round(v) : /Delay|Time/.test(d[1]) ? v.toFixed(2) + ' s' : /Repeats/.test(d[1]) ? Math.round(v) : Math.round(v * 100) + '%';
const slider = (id, d, v) => { const whole = (d[4] >= 4 && Number.isInteger(d[2])) || d[1] === 'Repeats'; return `<label class="dial"><span>${d[1]}</span><output>${fmt(v, d)}</output><input type="range" id="${id}" min="${d[3]}" max="${d[4]}" step="${whole ? 1 : .01}" value="${v}" style="--v:${(v - d[3]) / (d[4] - d[3]) * 100}%"></label>`; };
const spDial = (f, i) => ['', ...f[i]];
function stageHtml() { $('#bar').innerHTML = VIEW[st.lay](); $('#under').innerHTML = VIEW[st.lay]().replace(/ data-k="/g, ' data-u="'); if (!$(`[data-k=${st.sel}]`, stage)) st.sel = 'play'; stage.dataset.th = st.th; stage.classList.toggle('paused', !st.playing); times(); measure(); }
function ui() {
 const f0 = document.activeElement, tag = f0?.id ? '#' + f0.id : f0?.closest?.('main,nav,.tools') ? Object.entries(f0.dataset).map(([a, v]) => `[data-${a}="${v}"]`).join('') : '';
 const t = T(), o = O(), k = st.sel, c = o.ctl[k], list = isRail(k) ? t.rail : t.fx, f = fxOf(k); document.body.dataset.th = st.th; document.body.style.setProperty('--ac', o.light); document.body.style.setProperty('--bd', o.body);
 $('#themes').innerHTML = Object.entries(THEMES).map(([id, x]) => `<button data-th="${id}" aria-pressed="${id === st.th}" style="--a:${st.o[id].light};--b:${st.o[id].body}"><i></i><b>${x.name}</b><span>${x.line}</span></button>`).join('');
 $('#lays').innerHTML = Object.entries(LAYOUTS).map(([id, n]) => `<button data-lay="${id}" aria-pressed="${id === st.lay}">${n}</button>`).join('');
 $('#presets').innerHTML = t.presets.map((p, i) => { const q = p[2]; return `<button data-pre="${i}" aria-pressed="${o.pre === i}" style="--a:${q.light || t.light};--b:${q.body || t.body}"><i></i><b>${p[0]}</b><span>${p[1]}</span></button>`; }).join('');
 const sw = (key, arr) => arr.map(([n, h]) => `<button class="sw" data-col="${key}" data-h="${h}" aria-pressed="${o[key] === h}" aria-label="${n}" title="${n}" style="background:${h}"></button>`).join('') + `<label class="sw any" title="Any colour"><input type="color" id="own-${key}" value="${o[key]}" aria-label="Any colour"></label>`;
 $('#lights').innerHTML = sw('light', t.colors); $('#bodies').innerHTML = sw('body', t.bodies);
 $('#wide').innerHTML = WIDE.map((d) => slider('w-' + d[0], d, o[d[0]])).join('');
 $('#ctl').innerHTML = $$('#bar .c').map((e) => e.dataset.k).map((x) => `<button data-sel="${x}" aria-pressed="${x === k}">${NAMES[x]}</button>`).join('');
 $('#fxs').innerHTML = list.map((x, i) => `<button data-fx="${i}" aria-pressed="${i === c.fx}"><b>${x[0]}</b><span>${x[1]}</span></button>`).join('');
 const own = isRail(k) ? OWN.filter((d) => /strength|reach|glow|dur/.test(d[0])) : OWN.filter((d) => d[0] !== 'gap' || c.echo > 0), sp = special(k);
 $('#own').innerHTML = [3, 4].filter((i) => f[i]).map((i) => slider('s-' + i, spDial(f, i), sp[i - 3])).join('') + own.map((d) => slider('o-' + d[0], d, c[d[0]])).join('');
 $('#more').hidden = isRail(k); $('#curves').innerHTML = CURVES.map((n, i) => `<button data-curve="${i}" aria-pressed="${i === c.curve}">${n}</button>`).join(''); $('#mirror').setAttribute('aria-pressed', !!c.mirror);
 $('#selname').textContent = NAMES[k]; $('#fxname').textContent = f[0];
 if (tag && !document.activeElement?.matches(tag)) $(tag)?.focus({preventScroll: true});
}
function pick(k) { if (st.sel !== k) { st.sel = k; ui(); save(); } }
function show(k) { if (stage.scrollWidth > stage.clientWidth && !isRail(k)) stage.scrollTo({left: (items[k].x + items[k].w / 2) * U - stage.clientWidth / 2, behavior: reduce.matches ? 'auto' : 'smooth'}); if (isRail(k)) { const v = k === 'seek' ? st.at : st.vol; jump(k, v > .55 ? .25 : .8); } else fire(k, items[k].kind === 0 ? -items[k].w * .18 : 0, 0); }
document.addEventListener('click', (e) => { const x = e.target.closest('button'); if (!x || x.classList.contains('c')) return; const d = x.dataset, o = O(), c = o.ctl[st.sel];
 if (d.th) { st.th = d.th; stageHtml(); ui(); show(st.sel); } else if (d.lay) { st.lay = d.lay; stageHtml(); ui(); } else if (d.sel) { pick(d.sel); show(d.sel); } else if (d.fx) { c.fx = +d.fx; ui(); show(st.sel); }
 else if (d.pre) { const f = fresh(st.th), p = T().presets[d.pre][2]; for (const w of WIDE) o[w[0]] = f[w[0]]; o.body = f.body; o.light = f.light; for (const q in o.ctl) for (const z of OWN) o.ctl[q][z[0]] = z[2]; o.pre = +d.pre; for (const q in p) if (q in o) o[q] = p[q]; else for (const z in o.ctl) o.ctl[z][q] = p[q]; ui(); show(st.sel); }
 else if (d.col) { o[d.col] = d.h; o.pre = -1; ui(); } else if (d.curve) { c.curve = +d.curve; ui(); show(st.sel); } else if (x.id === 'mirror') { c.mirror ^= 1; ui(); show(st.sel); } else if (x.id === 'again') show(st.sel); else if (x.id === 'tour') tour();
 else if (x.id === 'everywhere') { for (const q in o.ctl) if (isRail(q) === isRail(st.sel)) o.ctl[q] = JSON.parse(JSON.stringify(c)); ui(); say('Used on every ' + (isRail(st.sel) ? 'slider' : 'button')); }
 else if (x.id === 'mix') { for (const q in o.ctl) o.ctl[q].fx = Math.floor(Math.random() * (isRail(q) ? T().rail.length : T().fx.length)); ui(); tour(); } else if (x.id === 'reset') { st.o[st.th] = fresh(st.th); ui(); say(T().name + ' is back to its own settings'); }
 else if (x.id === 'copy') navigator.clipboard.writeText(JSON.stringify({theme: st.th, layout: st.lay, ...o})).then(() => say('Settings copied. Paste them in the chat.'), () => say('Copying was blocked here')); else if (d.scene) { st.scene = +d.scene; film(); }
 save(); });
document.addEventListener('input', (e) => { const x = e.target, o = O(), c = o.ctl[st.sel], [g, k] = [x.id[0], x.id.slice(2)]; if (x.id.startsWith('own-')) { o[x.id.slice(4)] = x.value; document.body.style.setProperty(x.id === 'own-light' ? '--ac' : '--bd', x.value); save(); return; } if (x.type !== 'range') return; const v = +x.value; let d;
 if (g === 'w') { o[k] = v; d = WIDE.find((z) => z[0] === k); } else if (g === 'o') { c[k] = v; d = OWN.find((z) => z[0] === k); } else { c.sp[c.fx + ':' + k] = v; d = spDial(fxOf(st.sel), +k); }
 x.style.setProperty('--v', (v - x.min) / (x.max - x.min) * 100 + '%'); x.previousElementSibling.textContent = fmt(v, d); save(); });
document.addEventListener('change', (e) => { if (e.target.type === 'range') { if (e.target.id[0] !== 'w') show(st.sel); if (e.target.id === 'o-echo') ui(); } if (e.target.type === 'color') ui(); });
let sayT; function say(s) { $('#say').textContent = s; clearTimeout(sayT); sayT = setTimeout(() => $('#say').textContent = '', 3500); }
let tours = []; function tour() { tours.forEach(clearTimeout); tours = Object.keys(items).map((k, n) => setTimeout(() => items[k] && show(k), n * 420)); }

/* ---- a film to sit behind it, painted here ---- */
function film() {
 const c = $('#film'), x = c.getContext('2d'), w = c.width = 1200, h = c.height = 500; let r = 7; const rn = () => (r = (r * 16807) % 2147483647) / 2147483647;
 const P = [['#20304f', '#8d5f77', '#f0b088', '#101728', '#ffe3bd'], ['#a9cbe0', '#dfe9ea', '#f6eee0', '#3f6470', '#ffffff'], ['#05070d', '#0c1626', '#1c2c40', '#03050a', '#dfe9ff']][st.scene];
 let g = x.createLinearGradient(0, 0, 0, h * .8); g.addColorStop(0, P[0]); g.addColorStop(.6, P[1]); g.addColorStop(1, P[2]); x.fillStyle = g; x.fillRect(0, 0, w, h);
 g = x.createRadialGradient(850, 210, 0, 850, 210, 300); g.addColorStop(0, P[4]); g.addColorStop(.11, P[4]); g.addColorStop(.13, P[4] + '55'); g.addColorStop(1, P[4] + '00'); x.fillStyle = g; x.fillRect(0, 0, w, h);
 for (let l = 0; l < 5; l++) { x.beginPath(); x.moveTo(0, h); const y0 = 235 + l * 45, a = 60 - l * 6; for (let i = 0; i <= w; i += 4) x.lineTo(i, y0 + Math.sin(i * .006 * (1 + l * .3) + l * 2.1) * a * .6 + Math.sin(i * .021 + l * 5) * a * .22 + (rn() - .5) * 3); x.lineTo(w, h); x.globalAlpha = .35 + l * .16; x.fillStyle = P[3]; x.fill(); } x.globalAlpha = 1;
 for (let i = 0; i < 70; i++) { const px = rn() * w, s = 14 + rn() * 34, py = 440 + rn() * 50; x.fillStyle = P[3]; x.beginPath(); x.moveTo(px, py - s * 2.4); x.lineTo(px + s * .42, py); x.lineTo(px - s * .42, py); x.fill(); }
 g = x.createLinearGradient(0, 230, 0, h); g.addColorStop(0, '#0000'); g.addColorStop(1, '#000a'); x.fillStyle = g; x.fillRect(0, 0, w, h);
 $$('[data-scene]').forEach((q) => q.setAttribute('aria-pressed', +q.dataset.scene === st.scene));
}
function boot() { if (!gl) { $('#say').textContent = 'This studio needs WebGL, which is switched off in this browser.'; return; } buf = gl.createBuffer(); gl.bindBuffer(gl.ARRAY_BUFFER, buf); gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 1, -1, -1, 1, 1, 1]), gl.STATIC_DRAW); gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
 film(); stageHtml(); ui(); new ResizeObserver(measure).observe($('#fit')); document.fonts?.ready.then(measure); requestAnimationFrame(loop); }
boot();
/* for the picture tool: shot('titan','info','isa',0,.4) draws one chosen moment */
window.studio = {st, fresh, items: () => items, set(th, lay) { manual = true; st.th = th; st.lay = lay; st.at = .34; st.playing = 1; stageHtml(); ui(); }, tick, draw, fire, jump, measure, O, hover: (k) => hot = k, drag: (k) => drag = k, clock: (v) => clock = v, own};
