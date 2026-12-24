
  /* a press: the control does its job, then its effect is scheduled (delay and echoes) */
  fire(k){ this.lastKey = k; if (k === 'play') this.setState({playing: !this.state.playing}); else if (k === 'fwd') this.skip(15); else if (k === 'back') this.skip(-15);
    else if (k === 'fill') this.setState({fillOn: !this.state.fillOn}); else if (k === 'vol') this.muted = !this.muted;
    if (k !== 'seek') this.trigger(k); }
  trigger(k){ var c = this.ctl(k), red = this.reduced(), n = red ? 0 : Math.round(c.echo), d0 = red ? 0 : c.delay;
    for (var e = 0; e <= n; e++) { if (e === 0 && d0 <= 0) this.fireFx(k, 0); else this.queue.push({k:k, t:this.clock + d0 + e*c.gap, e:e}); } }
  cpal(k){ var c = this.ctl(k); return c.colOn ? palOf(c.col) : null; }
  /* where a cast (Doom hand blast, exhaust backfire) can go: sideways if the row has room, otherwise up and slightly right */
  cast(k, r, need, rc, mirror){ var lg = 1e4, rg = 1e4, maxR = 0, minL = 1e4, cy = r.y + r.h/2, cx = r.x + r.w/2;
    KEYS.forEach((k2) => { var q = this.rects[k2]; if (!q || k2 === 'seek') return; maxR = Math.max(maxR, q.x + q.w); minL = Math.min(minL, q.x); if (k2 === k || Math.abs(q.y + q.h/2 - cy) > 24) return;
      if (q.x + q.w <= r.x) lg = Math.min(lg, r.x - q.x - q.w); else if (q.x >= r.x + r.w) rg = Math.min(rg, q.x - r.x - r.w); });
    lg = Math.min(lg, r.x - minL + 14); rg = Math.min(rg, maxR + 14 - r.x - r.w); var d = rg >= lg ? 1 : -1; if (mirror && (d > 0 ? lg : rg) >= need) d = -d;
    if (Math.max(lg, rg) >= need && (d > 0 ? rg : lg) >= need) return [d*rc, 0, d > 0 ? r.x + r.w - 2 : r.x + 2, cy];
    d = mirror ? -1 : 1; var dx = d*.6, dy = -1, l = Math.hypot(dx, dy)/.44; return [dx/l*rc, dy/l*rc, cx + d*r.w*.18, r.y + 3]; }
  fireFx(k, e){ var n0 = this.parts.length; this.fireFx0(k, e); for (var i = n0; i < this.parts.length; i++) if (!this.parts[i].k) this.parts[i].k = k; }
  fireFx0(k, e){ var s = this.btn[k], g = this.geo(k); if (!s || !g) return; var th = this.state.look, G = th === 'gr', red = this.reduced(), c = this.ctl(k), f = fxOf(th, k, c.fx), act = f.id;
    var r = this.rects[k], kind = g.kind, cx = g.cx, cy = g.cy;
    var p = this.ptr && this.hitKey(this.ptr) === k && e === 0 ? this.ptr : {x:cx, y:r.y + r.h*.62};
    s.act = act; s.el = 0; s.aT = 0; s.win = f.win; s.life = f.life; s.rm = f.rm; s.side = (p.x - r.x) < r.w/2 ? 1 : -1; if (c.mirror) s.side = -s.side; s.ix = p.x - r.x; s.iy = kind ? p.y - r.y : 0; s.cd = null;
    if (k === 'seek' || k === 'volS') return;
    var sp = c.sparks*Math.min(1.6, c.str), sm = c.smoke*Math.min(1.6, c.str), rc = c.reach, pal = this.cpal(k), D = c.dur;
    var P = (o) => { if (this.parts.length > 420) return; o.ts = 1/D; if (pal) o.pal = pal; this.parts.push(o); }, N = (n) => Math.round(n*sp), M = (n) => Math.round(n*sm);
    if ((!G && act === 2) || (G && act === 11)) { s.cd = this.cast(k, r, G ? 70 : 120, rc, !!c.mirror); s.side = s.cd[0] >= 0 ? 1 : -1; }
    if (kind === 1) { s.a0 = (k === 'back' || k === 'fwd') ? -Math.PI/2 : Math.PI/2; s.dir = k === 'fwd' ? 1 : k === 'back' ? -1 : 0; }
    if (kind === 2) { s.a0 = -Math.PI/2; s.dir = 1; s.spinV = 11*(k === 'play' ? c.rspin : 1); }
    if (!kind) { s.a0 = 0; s.dir = 0; }
    if (act === 0) { s.fT = 0; s.fEl = 0; s.bp = 0; s.ch = 1; s.gp = 0; s.sw = 0;
      if (!G && !red && kind !== 1) this.smoke(kind === 2 ? cx : p.x, kind === 2 ? r.y + 4 : r.y + 2, M(6), D);
      if (kind === 1 && G && !red) this.shed(cx, cy, s.a0, s.dir, g.R, N(16), P);
      if (kind === 2 && G && !red) this.sparks(cx, cy, g.R*.82, N(26), P);
      if (G && !red) for (var i = 0; i < M(3); i++) P({g:6, x:(kind ? cx : p.x) + rnd(-8, 8), y:r.y + rnd(-2, 4), vx:rnd(-4, 4), vy:rnd(-14, -8), T:1, age:-.45 - i*.16, life:rnd(1.3, 1.8), s:rnd(6, 9), ph:rnd(0, 6.3)}); }
    else { s.fT = -1; s.ff = 0; s.bp = 0; s.ch = 0; s.gp = 0; s.gI = 0; s.sw = 1; }
    if (red || act === 0) return;
    if (th === 'im') { this.imFire(k, s, g, c, f, p, r, P); return; }
    var R = g.R, ox = kind ? cx : p.x, circ = g.circ, es = this.spv(k, 1);
    var spark = (x, y, vx, vy, del, life, T) => P({g:2, x:x, y:y, vx:vx, vy:vy, T:T || rnd(.8, 1), age:-del, life:life || rnd(.2, .45), s:.35 + Math.pow(Math.random(), 2)*.7, ph:0, l:rnd(.01, .022)});
    var ember = (x, y, vx, vy, del, life, sz) => P({g:0, x:x, y:y, vx:vx, vy:vy, T:rnd(.6, .95), age:-del, life:life || rnd(.8, 1.6), s:(.35 + Math.pow(Math.random(), 2)*1.2)*(sz || 1), ph:rnd(0, 6.3), l:rnd(.01, .03), drag:2.4});
    var puff = (x, y, vx, vy, del, sz) => P({g:G ? 6 : 5, x:x, y:y, vx:vx, vy:vy, T:1, age:-del, life:rnd(1.1, 1.6), s:sz || rnd(6, 9), ph:rnd(0, 6.3), drag:G ? 0 : 2.4, gl:G ? 0 : rnd(.3, .7)});
    var mote = (x, y, vx, vy, del) => P({g:1, x:x, y:y, vx:vx, vy:vy, T:rnd(.7, .95), age:-del, life:rnd(.6, 1.1), s:rnd(.7, 1.3), ph:rnd(0, 6.3), free:1});
    if (G) {
      if (act === 1) { var ex = kind ? cx + Math.cos(s.a0)*g.rt : (s.side > 0 ? r.x + r.w - 6 : r.x + 6), ey = kind ? cy + Math.sin(s.a0)*g.rt : cy + (r.h/2 - 13)*Math.sin(1.5*Math.PI + .6);
        for (var i = 0; i < N(14); i++) spark(ex, ey, (s.side*rnd(40, 200)*(kind ? 0 : 1) + (kind ? rnd(-120, 120) : 0))*rc, rnd(-160, 20)*rc, .13 + rnd(0, .05)/D); }
      else if (act === 2) { var sv = Math.max(.32, Math.min(1, Math.min(r.w, r.h*2.2)/120)); var hwx = kind ? R + 6 : r.w/2 + 4, hwy = kind ? R + 6 : r.h/2 + 8; for (var i = 0; i < N(56); i++) { var a = rnd(-Math.PI*1.08, Math.PI*.08) + (kind ? rnd(-.5, .5) : 0), u = .3 + .75*Math.sqrt(Math.random()), fx2 = Math.cos(a), fy2 = Math.sin(a); P({g:0, x:ox + fx2*3, y:cy + fy2*2, vx:fx2*u*hwx*2.5*rc*(ox > cx + 8 || ox < cx - 8 ? 1.15 : 1), vy:fy2*u*hwy*2.6*rc - rnd(4, 14), T:rnd(.74, 1), age:-rnd(0, .04), life:rnd(.9, 1.7), s:(.55 + Math.pow(Math.random(), 2)*1.5)*es*(sv < .6 ? .85 : 1.15), ph:rnd(0, 6.3), l:rnd(.01, .03), drag:2.6}); }
        for (var i = 0; i < N(14); i++) { var a = rnd(-Math.PI, Math.PI), v = rnd(110, 260)*rc*sv; spark(ox, cy, Math.cos(a)*v, Math.sin(a)*v - 40*sv, rnd(0, .04), rnd(.18, .4)); }
        for (var i = 0; i < M(3); i++) puff(ox + rnd(-6, 6), r.y + rnd(0, 6), rnd(-6, 6), rnd(-14, -8), .3 + i*.12); }
      else if (act === 4) { for (var i = 0; i < N(9); i++) { var u = i/8, del = .38/this.spv(k, 1)*(1 - Math.sqrt(1 - u)), x, y;
          if (kind) { var a = s.a0 + (s.dir || 1)*u*Math.PI*2; x = cx + Math.cos(a)*R; y = cy + Math.sin(a)*R; } else { x = s.side > 0 ? r.x + 6 + (r.w - 12)*u : r.x + r.w - 6 - (r.w - 12)*u; y = r.y + r.h - 11; }
          spark(x, y, -s.side*rnd(30, 140)*(kind ? 0 : 1) + (kind ? rnd(-90, 90) : 0), rnd(-150, -30), del, rnd(.15, .35)); }
        for (var i = 0; i < M(5); i++) { var u = (i + .5)/5, x = kind ? cx + rnd(-R, R) : (s.side > 0 ? r.x + r.w*u : r.x + r.w*(1 - u)); P({g:6, x:x, y:r.y + r.h*.4, vx:rnd(-5, 5), vy:rnd(-12, -6), T:1, age:-(.08 + u*.4/this.spv(k, 1)), life:rnd(1.2, 1.7), s:rnd(5, 8), ph:rnd(0, 6.3)}); } }
      else if (act === 6) { for (var i = 0; i < Math.round(30*this.spv(k, 0)); i++) { var x = kind ? cx + rnd(-R, R) : r.x + rnd(6, r.w - 6), y = kind ? cy + rnd(-R*.5, R*.8) : (i % 2 ? r.y + rnd(3, 8) : r.y + r.h - rnd(3, 8)), dd = Math.hypot(x - ox, y - cy)/(kind ? R : r.w*.6*rc);
          P({g:4, x:x, y:y, vx:rnd(-12, 12), vy:rnd(-10, 6), T:1, age:-(.08 + Math.min(1, dd)*.55 + rnd(0, .12)), life:rnd(.9, 1.5), s:rnd(1.3, 2.8), ph:rnd(0, 6.3)}); }
        for (var i = 0; i < N(8); i++) { var x = kind ? cx + rnd(-R, R) : r.x + rnd(8, r.w - 8); ember(x, r.y + r.h*rnd(.75, .95), rnd(-10, 10), rnd(-30, -10), rnd(1.15, 1.8), rnd(.6, 1.2)); }
        for (var i = 0; i < M(4); i++) P({g:6, x:ox + rnd(-14, 14), y:cy, vx:rnd(-6, 6), vy:rnd(-10, -4), T:1, age:-(.2 + i*.1), life:rnd(1.2, 1.7), s:rnd(7, 10), ph:rnd(0, 6.3)}); }
      else if (act === 10) { for (var i = 0; i < N(26); i++) { var o = outlinePt(g, circ, Math.random(), 2), a = o[2] - Math.PI/2, v = rnd(50, 150)*rc; ember(o[0], o[1], Math.cos(a)*v, Math.sin(a)*v - 30, rnd(.02, .18)/this.spv(k, 1), rnd(.6, 1.3)); }
        for (var i = 0; i < M(4); i++) puff(cx + rnd(-R, R)*(circ ? 1 : 2), r.y - 4, rnd(-5, 5), rnd(-14, -8), .45 + i*.12, rnd(7, 10)); }
      else if (act === 11) { var np = Math.round(this.spv(k, 0)), hw = circ ? R : r.w/2, mx = cx - s.side*(hw - 3), my = circ ? cy + R*.25 : cy + r.h*.15; for (var j = 0; j < np; j++) { for (var i = 0; i < N(7); i++) { var v = rnd(90, 220)*rc; spark(mx, my, s.side*v, rnd(-70, 10), j*.22 + rnd(0, .04), rnd(.15, .32)); }
          for (var i = 0; i < M(2); i++) puff(mx + s.side*rnd(6, hw), my - 2, s.side*rnd(8, 20), rnd(-10, -5), j*.22 + .12, rnd(4, 6)); } }
      else if (act === 13) { var spd = this.spv(k, 0); for (var i = 0; i < N(22); i++) { var u = Math.random(), x = s.side > 0 ? r.x + r.w*u : r.x + r.w*(1 - u); ember(x, (circ ? cy - R*.8 : r.y) + rnd(-2, 3), rnd(-10, 10), rnd(-80, -30)*rc, u*.6/spd, rnd(.7, 1.5)); }
        for (var i = 0; i < M(4); i++) { var u = (i + .5)/4; puff(s.side > 0 ? r.x + r.w*u : r.x + r.w*(1 - u), r.y, rnd(-4, 4), rnd(-14, -8), u*.6/spd + .2, rnd(6, 9)); } }
      else if (act === 17) { for (var i = 0; i < M(4); i++) puff(cx + rnd(-r.w*.3, r.w*.3), r.y, rnd(-4, 4), rnd(-12, -6), .6 + i*.25, rnd(7, 10)); for (var i = 0; i < N(8); i++) ember(cx + rnd(-r.w*.4, r.w*.4), r.y + 2, rnd(-8, 8), rnd(-40, -15), .4 + rnd(0, .6), rnd(1, 1.8)); }
      else if (act === 18) { for (var i = 0; i < N(12); i++) { var o = outlinePt(g, circ, Math.random(), 2); spark(o[0], o[1], rnd(-60, 60), rnd(-80, 10), .92 + rnd(0, .1), rnd(.25, .5)); } }
    } else {
      if (act === 2) { var o2x = cx - s.side*((circ ? R : r.w/2) - 4), o2y = cy + (circ ? R*.15 : g.flush && r.w < 80 ? (r.w > r.h*1.2 ? 2 : r.h*.04) : r.h*.3), ux = s.side, uy = 0, px2 = 0, py2 = ux*.15;
        for (var i = 0; i < M(10); i++) { var v = rnd(25, 70)*rc, off = rnd(-1, 1)*(circ ? R*.2 : Math.min(r.h*.08, 3))*this.spv(k, 1); P({g:5, x:o2x + s.side*rnd(4, (circ ? R : r.w*.5)), y:o2y + off, vx:ux*v, vy:off*.5 - rnd(1, 4), T:1, age:-rnd(.04, .2), life:rnd(.8, 1.2), s:rnd(4, 7), ph:rnd(0, 6.3), drag:3.2, gl:rnd(.5, 1.1)}); }
        for (var i = 0; i < N(8); i++) { var v = rnd(60, 130)*rc*(circ ? .6 : Math.min(1, r.w/150)); P({g:1, x:o2x, y:o2y, vx:ux*v + px2*rnd(-40, 40), vy:uy*v + py2*rnd(-40, 40), T:rnd(.7, .95), age:-rnd(.04, .14), life:rnd(.35, .55), s:rnd(.7, 1.2), ph:rnd(0, 6.3), drag:2.2}); } }
      else if (act === 1) { for (var i = 0; i < N(8); i++) { var a = rnd(0, 6.3), rr = (kind === 1 ? 12 : kind === 2 ? 22 : 9)*rc + 8; mote((kind ? cx : (r.icx || r.x + 24)) + Math.cos(a)*rr, cy + Math.sin(a)*rr, Math.cos(a)*30, Math.sin(a)*30 - 10, rnd(.05, .2)); } }
      else if (act === 4) { for (var i = 0; i < M(3); i++) puff(cx + rnd(-r.w*.3, r.w*.3), r.y, rnd(-4, 4), rnd(-12, -6), .9 + i*.1, rnd(7, 10)); }
      else if (act === 0) {}
      else if (act === 20) { for (var i = 0; i < N(10); i++) mote(cx + rnd(-r.w*.4, r.w*.4), (circ ? cy - R : r.y) + 1, rnd(-30, 30), rnd(-70, -20), rnd(0, .2)); }
      else if (act === 21) { for (var i = 0; i < 8; i++) { var a = rnd(0, 6.3); mote(cx + Math.cos(a)*6, cy + Math.sin(a)*4, Math.cos(a)*60*rc, Math.sin(a)*40*rc - 10, 1.15/this.spv(k, 1)*.9); } }
      else if (act === 22) { var ipx = kind ? p.x : p.x, ipy = cy + (kind ? 0 : r.h*.15), floor = r.y + r.h + 6;
        for (var i = 0; i < N(24); i++) { var a = -Math.PI/2 + rnd(-1.2, 1.2), v = rnd(120, 320)*rc; P({g:2, x:ipx, y:ipy, vx:Math.cos(a)*v, vy:Math.sin(a)*v, T:rnd(.85, 1), age:-rnd(0, .03), life:rnd(.5, .9), s:.4 + Math.random()*.6, ph:0, l:rnd(.01, .02), floor:floor}); }
        for (var i = 0; i < M(3); i++) puff(ipx + rnd(-8, 8), ipy - 6, rnd(-6, 6), rnd(-14, -8), .15 + i*.12, rnd(7, 10)); }
      else if (act === 24) { for (var i = 0; i < N(16); i++) { var o = outlinePt(g, circ, Math.random(), 6*rc); mote(o[0], o[1], rnd(-25, 25), rnd(-45, -10), .95 + rnd(0, .15)); } }
      else if (act === 26) { for (var i = 0; i < N(10); i++) { var a = rnd(0, 6.3); mote(cx + Math.cos(a)*4, cy + Math.sin(a)*3, Math.cos(a)*90, Math.sin(a)*60 - 10, 1.08 + rnd(0, .05)); } }
      else if (act === 25) { for (var i = 0; i < N(6); i++) mote(cx + rnd(-r.w*.35, r.w*.35), r.y, rnd(-10, 10), rnd(-60, -30), rnd(.1, .5)); }
    } }
  remap(el, D, win, cv){ var u = el/(win*D); if (u >= 1) return win + (el - win*D)/D;
    var w = cv === 1 ? 1 - Math.pow(1 - u, 1.8) : cv === 2 ? Math.pow(u, 1.7) : cv === 3 ? (u < .3 ? u/.3*.55 : u < .75 ? .55 + (u - .3)/.45*.15 : .7 + (u - .75)/.25*.3) : u; return win*w; }

  tick(now){
    var dt = this.last ? Math.min(.05, Math.max(0, now - this.last)) : 1/60; this.last = now; var red = this.reduced(); if (!red) this.T += dt; this.clock += dt; if (this.state.look === 'im' && this.imStep) this.imStep(dt, red);
    if (this.state.playing && !this.drag) { this.acc += dt; if (this.acc >= 1) { this.acc -= 1; this.t = Math.min(DUR, this.t + 1); this.timeLabels(); } }
    if (!this.stageEl) return; if (this.boundEl !== this.stageEl) this.size();
    this.frame = (this.frame || 0) + 1; if (this.frame % 30 === 0) this.measure();
    if (this.queue.length) { var keep = []; this.queue.forEach((q) => { if (this.clock >= q.t) this.fireFx(q.k, q.e); else keep.push(q); }); this.queue = keep; }
    var G = this.state.look === 'gr', r = this.rects, T = this.T, th = this.state.look;
    if (this.volSweep) { var vs = this.volSweep; vs.t += dt/.7; var nv = vs.from + (vs.to - vs.from)*easeInOut(vs.t); this.volMove = Math.abs(nv - this.vol)*3; this.vol = nv; if (vs.t >= 1) this.volSweep = null; }
    { var sp0 = Math.abs(this.vel || 0); this.dgI = approach(this.dgI || 0, this.drag ? Math.min(1, .45 + sp0/260) : 0, dt, .06, .25); if (Math.abs(this.vel || 0) > 8) this.dgDir = Math.sign(this.vel); if (!this.dgDir) this.dgDir = 1; }
    this.volDrag = approach(this.volDrag, this.vdrag ? 1 : 0, dt, .08, .4); this.volMove = (this.volMove || 0)*Math.exp(-dt/.08);
    KEYS.forEach((k) => { var s = this.btn[k], c = this.ctl(k), kind = this.kd(k); var hv = (this.hov === k) ? 1 : 0; s.h = approach(s.h, hv, dt, .28, .75); s.press = approach(s.press, this.down === k && this.hov === k ? 1 : 0, dt, .05, .12);
      s.on = approach(s.on, k === 'fill' && this.state.fillOn ? 1 : 0, dt, .5, 1.2);
      if (s.fT >= 0) { s.fEl += dt; var t = red ? s.fEl : this.remap(s.fEl, c.dur, 1.6, c.curve); s.fT = t; var st = Math.min(c.str, 1.8);
        s.ff = (1 - Math.exp(-t/.08))*Math.exp(-Math.max(0, t - .45)/1.05)*st;
        s.bp = red ? 1 : (1 - Math.exp(-t/.38))*Math.min(1.6, c.reach); s.ch = (t < 1.4 ? 1 : Math.exp(-(t - 1.4)/1.1))*(G ? this.spv(k, 1) : 1); s.gp = red ? 1 : easeInOut(t/.45); s.gI = (t < .55 ? 1 : Math.exp(-(t - .55)/1.1))*Math.min(st, 1.5); s.sw = red ? 1 : easeOut(t/(k === 'play' ? .42 : kind === 1 ? .6 : .34));
        if (t > 7) { s.fT = -1; s.ff = 0; s.bp = 0; s.ch = 0; s.gp = 0; s.gI = 0; s.sw = 1; } }
      s.lit = 0;
      if (s.aT >= 0) { s.el += dt; var a = red ? s.rm : this.remap(s.el, c.dur, s.win, c.curve); s.aT = a < 0 ? 0 : a; var st2 = Math.min(c.str, 1.5);
        if (th === 'im' && a >= 0) s.lit = (red ? .6 : clamp01(a/.06)*Math.exp(-Math.max(a - s.win*.5, 0)/.4)*.7)*st2;
        else if (!G && a >= 0) { var l = 0; if (red) l = s.act ? .6 : 0; else if (s.act === 1) l = clamp01(a/.06)*Math.exp(-Math.max(a - .25, 0)/.6)*.9; else if (s.act === 2) l = clamp01(a/.05)*Math.exp(-a/.6)*.7;
            else if (s.act === 4) l = a < .55 ? 0 : clamp01((a - .55)/.2)*Math.exp(-Math.max(a - .9, 0)/.7); else if (s.act >= 20) l = clamp01(a/.08)*Math.exp(-Math.max(a - s.win*.6, 0)/.4)*.6;
          s.lit = l*st2; }
        if (s.el > s.life*c.dur || (red && a < 0)) s.aT = -1; }
      var cTt = Math.max(s.ff*.98, s.h*(k === 'play' ? .36 : .45))*(k === 'play' ? c.rheat : 1); s.cT = approach(s.cT, cTt, dt, .09, k === 'play' ? 1.5 : 1.0);
      if (!red) { s.spinV *= Math.exp(-dt/.85); s.spin += s.spinV*dt; } });
    var sr = r.seek, kx = this.kx, cs = this.ctl('seek');
    if (sr) { var tx = sr.x + sr.w*this.t/DUR, nk;
      if (this.trail) { var tr = this.trail; tr.t += dt/cs.dur; var u = red ? 1 : easeOut(tr.t/.5); nk = tr.x0 + (tr.x1 - tr.x0)*u; tr.hx = tr.vx0 + (tr.x1 - tr.vx0)*u; tr.I = tr.t < .5 ? 1 : Math.exp(-(tr.t - .5)/.75); if (tr.t > 4.5) { this.trail = null; } }
      else nk = (kx == null || this.drag) ? tx : kx + (tx - kx)*(1 - Math.exp(-dt/.08));
      var v = kx == null ? 0 : (nk - kx)/Math.max(dt, 1e-3); this.vel = approach(this.vel, v, dt, .05, .18); if (kx != null) this.rot += (nk - kx)/9; this.kx = nk;
      this.seekH = approach(this.seekH, (this.onSeek(this.ptr) || this.drag) ? 1 : 0, dt, .15, .4); }
    this.spawn(G, dt, red);
    this.renderGL(G, T);
    this.drawFront(G, dt, T, red);
    var lab = [239, 231, 222];
    KEYS.forEach((k) => { var el = this.btnEls && this.btnEls[k]; if (!el || k === 'seek' || k === 'volS') return; var s = this.btn[k], c = this.ctl(k);
      var fxh = s.aT >= 0 && s.act >= 10 ? clamp01(1 - s.aT/(s.win*1.3))*.55*Math.min(c.str, 1.5) : 0;
      var ht = G ? clamp01(s.ff*.95 + s.h*.38 + s.cT*.25 + s.on*.12 + fxh) : clamp01(s.ff*.8 + s.h*.42 + s.gI*s.gp*.3 + s.on*.15 + s.lit*.6 + fxh*.6);
      ht = clamp01(ht*(.45 + .55*Math.min(c.glow, 1.8)) + s.h*.1);
      if (Math.abs((el._h == null ? -1 : el._h) - ht) > .004) { el.style.setProperty('--heat', ht.toFixed(3)); el._h = ht; } if (Math.abs((el._p == null ? -1 : el._p) - s.press) > .01) { el.style.setProperty('--press', s.press.toFixed(2)); el._p = s.press; }
      var shv = (this.state.look === 'im' && s.aT >= 0 && [53,54,59,60,62].indexOf(s.act) >= 0) ? clamp01(1 - s.aT/(s.win*1.2)) : 0; if (Math.abs((el._sh == null ? -1 : el._sh) - shv) > .02) { el.style.setProperty('--sh', shv.toFixed(2)); el._sh = shv; }
      var a = s.aT, ov = false;
      if (a >= 0 && !red) {
        if (!G && s.act === 22) { var dip = a < .02 ? 0 : Math.exp(-(a - .02)/.12)*this.spv(k, 1); if (dip > .02) { el.style.transform = 'translateY(' + (s.press + dip*1.8).toFixed(2) + 'px)'; ov = true; } }
        else if (G && s.act === 17) { var hold = this.spv(k, 0), env = clamp01(a/.5)*(1 - clamp01((a - .5 - hold)/1.3)); if (env > .02) { var cc = bbP(.3 + .5*env, this.cpal(k) || this.palG), m = lerpc(lab, cc, clamp01(env*.6)); el.style.color = 'rgb(' + m.join(',') + ')'; ov = true; } } }
      if (ov) el._ov = true; else if (el._ov) { el.style.color = ''; el.style.textShadow = ''; el.style.transform = ''; el._ov = false; } });
  }

  spawn(G, dt, red){ if (red || !this.rects.seek) return; if (this.state.look === 'im') { this.imSpawn(dt); return; } var r = this.rects, o = this.opts[G ? 'gr' : 'dd'];
    var emit = (rate, fn) => { var n = rate*dt; while (n > 1) { fn(); n--; } if (Math.random() < n) fn(); };
    KEYS.forEach((k) => { if (k === 'seek' || k === 'volS') return; var s = this.btn[k], g = this.geo(k); if (!g) return; var c = this.ctl(k), kind = g.kind, cx = g.cx, cy = g.cy, q = r[k], pal = this.cpal(k), sp = c.sparks, pp = (x, y, f, tk) => this.particle(G, x, y, f, tk, pal, c.dur), n0 = this.parts.length, tag = () => { for (var i = n0; i < this.parts.length; i++) if (!this.parts[i].k) this.parts[i].k = k; n0 = this.parts.length; };
      if (kind === 0) { var spr = (s.bp*1.1 + .08)*q.w; emit((G ? 34 : 0)*s.ff*sp, () => { var x = s.ix + q.x + (Math.random() - .5)*2*spr*Math.pow(Math.random(), .7); x = Math.max(q.x + 6, Math.min(q.x + q.w - 6, x)); pp(x, q.y + rnd(-2, 4), 1); });
        if (G && this.ptr && s.h > .3) emit(1.2*s.h, () => pp(Math.max(q.x + 8, Math.min(q.x + q.w - 8, this.ptr.x + rnd(-22, 22))), q.y + 1, .7)); }
      else if (kind === 2) { var R = g.R; emit((G ? 26 : 8)*s.ff*sp, () => { var a = s.dir ? s.a0 + s.dir*rnd(0, s.sw*Math.PI*2) : s.a0 + (Math.random() < .5 ? -1 : 1)*rnd(0, s.sw*Math.PI); if (Math.sin(a) > .2) a = -a; pp(cx + Math.cos(a)*R, cy + Math.sin(a)*R, 1); }); }
      tag(); if (o.idle && c.idle) { if (G && o.embers > 0) emit(.9*o.idleI*o.embers*c.idleL*(kind === 2 ? 1.5 : 1), () => { var x = kind ? cx + rnd(-12, 12) : q.x + rnd(10, q.w - 10); pp(x, kind ? cy - g.R + 1 : q.y + 1, .4, .72); });
        if (!G && o.motes > 0) emit(.3*o.motes*c.idleL, () => pp(kind ? cx + rnd(-10, 10) : q.x + rnd(8, q.w - 8), kind ? cy - g.R + 2 : q.y + 2, .5)); }
      n0 = this.parts.length; if (s.aT >= 0 && G) { var pal2 = pal;
        if (s.act === 15 && s.aT < .85) { var u = clamp01(s.aT/.8), tv = this.spv(k, 1), ang = this.spv(k, 0)*Math.PI/180, cpx, cpy, tx, ty;
          if (g.circ) { var a0 = -Math.PI/2 - s.side*.5, a1 = a0 + s.side*tv*u*2.4; cpx = cx + Math.cos(a1)*g.R; cpy = cy + Math.sin(a1)*g.R; tx = -Math.sin(a1)*s.side; ty = Math.cos(a1)*s.side; }
          else { var xs = Math.max(q.x + 8, Math.min(q.x + q.w - 8, q.x + s.ix)); cpx = Math.max(q.x + 8, Math.min(q.x + q.w - 8, xs + s.side*tv*q.w*.5*u)); cpy = q.y + 1; tx = s.side; ty = 0; }
          emit(240*sp*Math.min(c.str, 1.5), () => { if (this.parts.length > 420) return; var base = Math.atan2(-Math.abs(ty) - .35, -tx), a = base - ang*.5*Math.sign(tx || 1) + rnd(-ang, ang)*.5, v = rnd(140, 380)*c.reach;
            this.parts.push({g:2, x:cpx, y:cpy, vx:Math.cos(a)*v, vy:Math.sin(a)*v, T:rnd(.85, 1), age:0, life:rnd(.2, .5), s:.3 + Math.pow(Math.random(), 2)*.7, ph:0, l:rnd(.012, .024), ts:1/c.dur, pal:pal2}); }); }
        } tag(); });
    var sy = r.seek.y + r.seek.h/2, cs = this.ctl('seek'), si = cs.idle ? cs.idleL : 0, spS = cs.sparks, palS = this.cpal('seek');
    if (this.trail && this.trail.I > .05) { var tr = this.trail, hx = tr.hx == null ? this.kx : tr.hx; var dr = Math.sign(tr.x1 - tr.x0 || 1), te = cs.fx === 0 ? this.spv('seek', 0) : 1;
      emit((G ? 60 : 0)*tr.I*spS*te, () => this.particle(G, hx - dr*Math.pow(Math.random(), 1.6)*Math.min(160, Math.abs(hx - tr.vx0) + 10), sy + rnd(-3, 2), rnd(.5, 1.1), 1, palS));
      if (G && cs.fx === 31 && tr.t < .65) { var sh = this.spv('seek', 0), ramp = clamp01(tr.t/.05)*(1 - clamp01((tr.t - .4)/.25)); emit(260*spS*ramp, () => { if (this.parts.length > 420) return; var low = Math.random() < .45, a = low ? Math.PI*(dr > 0 ? 1 : 0) - dr*rnd(.12, .5) : -Math.PI/2 - dr*rnd(.35, 1.1), v = (low ? rnd(120, 260) : rnd(110, 240))*sh, big = Math.random() < .15; this.parts.push({g:2, x:hx + rnd(-2, 2), y:sy - 1.5, vx:Math.cos(a)*v, vy:Math.sin(a)*v, T:rnd(.88, 1), age:0, life:rnd(.3, .7)*(big ? 1.4 : 1), s:big ? rnd(.8, 1.1) : .3 + Math.random()*.45, ph:0, l:rnd(.014, .026), floor:sy - .5, pal:palS}); }); } }
    if (G && cs.fx === 31 && (this.dgI || 0) > .05 && this.kx != null) { var dd = this.dgDir || 1, shd = this.spv('seek', 0); emit(170*spS*this.dgI*Math.min(cs.str, 1.5), () => { if (this.parts.length > 420) return; var a = -Math.PI/2 - dd*rnd(.15, .75) + rnd(-.25, .25), v = rnd(110, 250)*shd, big = Math.random() < .18; this.parts.push({g:2, x:this.kx + rnd(-2, 2), y:sy - 4, vx:Math.cos(a)*v, vy:Math.sin(a)*v, T:rnd(.88, 1), age:0, life:rnd(.35, .7)*(big ? 1.4 : 1), s:big ? rnd(.8, 1.1) : .3 + Math.random()*.45, ph:0, l:rnd(.014, .026), floor:sy - .5, pal:palS}); }); }
    var spd = Math.abs(this.vel); if (G && spd > 60) emit(Math.min(40, spd*.05)*spS, () => this.particle(G, this.kx - Math.sign(this.vel)*Math.pow(Math.random(), 1.5)*rnd(0, 40) + rnd(-5, 5), sy + rnd(-6, 3), rnd(.35, 1.1), 1, palS));
    if (G && this.kx != null) emit((.5 + (o.idle && o.embers ? 1.4*o.idleI*o.embers : 0))*si, () => this.particle(G, this.kx - Math.pow(Math.random(), 1.5)*70 + rnd(-4, 4), sy - 5, .45, .8, palS));
    if (G && this.kx != null) { var sx0 = r.seek.x, sx1 = r.seek.x + r.seek.w, kx = this.kx, rate = o.inten*(o.style === 3 ? 7 : o.style === 1 ? 3 : 2.2)*o.embers*si;
      emit(rate, () => { var x; if (o.region === 2) x = sx0 + Math.random()*(sx1 - sx0); else if (o.region === 1) x = kx - Math.pow(Math.random(), 1.4)*150; else x = kx - Math.pow(Math.random(), 1.6)*(kx - sx0); if (x < sx0 + 4) return; this.particle(G, x, sy - 3, o.style === 3 ? .55 : .7, o.style === 3 ? .8 : 1, palS); }); }
    if (!G && this.kx != null && o.idle && o.motes > 0) emit(.6*o.motes*si, () => this.particle(G, this.kx - rnd(0, 120), sy + rnd(-2, 3), .5, 1, palS));
    var vr = r.volS, cv = this.ctl('volS'), vb = this.btn.volS;
    var vmv = vb.aT >= 0 ? Math.max(Math.min(1, this.volMove*60), vb.aT < .7 ? .85*(1 - vb.aT/.7) : 0) : 0;
    if (vr && vb.aT >= 0 && vmv > .02) { var kxv = vr.x + 5 + (vr.w - 10)*this.vol, kyv = vr.y + vr.h/2, palV = this.cpal('volS');
      if (cv.fx === 41) emit(240*cv.sparks*cv.str*vmv, () => { var big = Math.random() < .2, a = -Math.PI/2 + rnd(-1.2, 1.2), v = rnd(70, 200)*this.spv('volS', 0); if (this.parts.length < 420) this.parts.push({g:2, x:kxv + rnd(-2, 2), y:kyv - 2, vx:Math.cos(a)*v, vy:Math.sin(a)*v, T:rnd(.88, 1), age:0, life:rnd(.3, .6)*(big ? 1.4 : 1), s:big ? rnd(.8, 1.1) : .35 + Math.random()*.55, ph:0, l:rnd(.014, .026), floor:kyv + 2, pal:palV, ts:1/cv.dur}); });
      /* Doom smoke trail (45): the plume is drawn by the shader along the fill (no particle puffs, which read as beads) */ } }
  sparks(x, y, R, n, P){ var ca = -Math.PI*.25; for (var i = 0; i < n; i++) { var a = ca + rnd(-.18, .18), sp = rnd(110, 320), tx = -Math.sin(a), ty = Math.cos(a), j = rnd(-.45, .25);
      P({g:2, x:x + Math.cos(a)*R, y:y + Math.sin(a)*R, vx:(tx*Math.cos(j) - ty*Math.sin(j))*sp, vy:(tx*Math.sin(j) + ty*Math.cos(j))*sp - rnd(20, 80), T:rnd(.8, 1), age:-Math.pow(Math.random(), 1.5)*.32, life:rnd(.22, .55), s:.4 + Math.pow(Math.random(), 2)*.9, ph:0, l:rnd(.012, .026)}); } }
  shed(x, y, a0, dir, R, n, P){ for (var i = 0; i < n; i++) { var del = Math.pow(Math.random(), 1.3)*.34, a = a0 + (dir || (Math.random() < .5 ? -1 : 1))*(del/.34)*Math.PI*1.1 + rnd(-.1, .1), d2 = dir || 1, sp = rnd(70, 200), tx = -Math.sin(a)*d2, ty = Math.cos(a)*d2;
      P({g:2, x:x + Math.cos(a)*R, y:y + Math.sin(a)*R, vx:tx*sp + Math.cos(a)*rnd(10, 60), vy:ty*sp + Math.sin(a)*rnd(10, 60) - rnd(10, 50), T:rnd(.75, .95), age:-del, life:rnd(.2, .45), s:.35 + Math.pow(Math.random(), 2)*.7, ph:0, l:rnd(.01, .02)}); } }
  particle(G, x, y, f, tk, pal, D){ if (this.parts.length > 380) return; tk = tk || 1; var o;
    if (G) o = {g:0, x:x, y:y, vx:rnd(-22, 22), vy:rnd(-75, -22)*f, T:rnd(.45, .82)*(.85 + .15*f)*tk, age:-rnd(0, .04), life:rnd(.9, 2.4), s:.3 + Math.pow(Math.random(), 2.2)*1.3, ph:rnd(0, 6.3), l:rnd(.008, .03)};
    else o = {g:1, x:x, y:y, vx:rnd(-8, 8), vy:rnd(-34, -14)*f, T:rnd(.6, .95), age:0, life:rnd(1.4, 2.8), s:rnd(.7, 1.3), ph:rnd(0, 6.3)};
    if (pal) o.pal = pal; this.parts.push(o); }
  smoke(x, y, n, D){ for (var i = 0; i < n; i++) this.parts.push({g:3, x:x + rnd(-10, 10), y:y + rnd(-2, 3), vx:rnd(-5, 5), vy:rnd(-11, -6), T:1, age:-i*.06, life:rnd(1.1, 1.4), s:rnd(9, 13), ph:rnd(0, 6.3), ts:1/(D || 1)}); }
