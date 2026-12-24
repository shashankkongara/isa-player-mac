
  /* ---------- the front canvas: particles and the drawn effects (chains, lightning, glyphs), always behind the labels ---------- */
  pcol(o, G, T){ var p = o.pal || (G ? this.palG : this.palP); return bbP(T, p); }
  drawFront(G, dt, T, red){ var c = this.fctx; if (!c) return; var tp = this.themePal(this.state.look); this.palG = (G || this.state.look === 'im') ? tp : PAL_GR[0]; this.palP = G ? tp : (tp === PAL_DD ? {e:[4,2,2.7], w:[.5,1,.66], s:6.5, c:PAL_DD.c} : tp); var d = this.dpr; c.setTransform(d,0,0,d,0,0); c.clearRect(0, 0, this.W, this.H); var r = this.rects, od = this.opts.dd, th = this.state.look;
    var acc = this.palP ? this.palP.c.map((v) => Math.round(v*255)) : [60,235,130], ac = (a) => 'rgba(' + acc.join(',') + ',' + a + ')', hiC = (a) => 'rgba(' + acc.map((v) => Math.round(v*.3 + 255*.7)).join(',') + ',' + a + ')';
    this.ac = ac; this.hiC = hiC;
    var IM = th === 'im', cs = this.ctl('seek'); if (IM) this.imFront(c, red, T);
    if (!G && !IM) { var pg = this.geo('play'), ps = this.btn.play, cp = this.ctl('play'); if (pg) { var cx = pg.cx, cy = pg.cy, n = 18, sc = pg.R/38, rot = -Math.PI/2 + (red ? 0 : ps.spin*.04), rg = od.runes*(cp.idle ? cp.idleL : 0);
        for (var i = 0; i < n; i++) { var a = rot + i/n*Math.PI*2, g = GLYPHS[i % 16], x = cx + Math.cos(a)*25.6*sc, y = cy + Math.sin(a)*25.6*sc;
          var surge = cp.fx === 0, ssp = surge ? this.spv('play', 0, 'dd') : 1, sag = surge ? this.spv('play', 1, 'dd') : 1, since = red ? 1 : ps.fT - i*.028/ssp, lit = ps.fT >= 0 && since > 0 ? clamp01(since/.07)*Math.exp(-Math.max(0, since - .45)/sag)*Math.min(cp.str, 1.5)*(.5 + .5*cp.glow) : 0; lit = Math.max(lit, ps.h*.35, ps.lit*.85, rg*.32*(.85 + .15*Math.sin(T*.7 + i*.9)))*Math.min(2, .12 + .88*cp.rheat);
          glyph(c, x, y + .5, a, 2.3*sc, g); c.strokeStyle = 'rgba(210,225,218,.17)'; c.lineWidth = .8; c.stroke();
          glyph(c, x, y, a, 2.3*sc, g); c.strokeStyle = 'rgba(0,0,0,.75)'; c.lineWidth = 1.1; c.stroke();
          if (lit > .01) { c.save(); c.globalCompositeOperation = 'lighter'; glyph(c, x, y, a, 2.3*sc, g); c.strokeStyle = ac(Math.min(1, .5*lit)); c.lineWidth = 3.6*Math.max(1, sc); c.stroke(); c.strokeStyle = hiC(Math.min(1, lit)); c.lineWidth = 1.1; c.stroke(); c.restore(); } } }
      var cs = this.ctl('seek');
      if (this.trail && r.seek) { var tr0 = this.trail, sy = r.seek.y + r.seek.h/2;
        if (cs.fx === 33) { var ta = tr0.t - (tr0.land ? .05 : .42); if (ta > -.05 && ta < 1.1) { var e = red ? .6 : clamp01((ta + .05)/.08)*Math.exp(-Math.max(0, ta - .15)/.35)*Math.min(cs.str, 1.6); c.save(); c.translate(this.kx, sy); c.scale(1, .5); this.sigil(c, 0, 0, Math.min(1.4, e*1.25), red ? 0 : ta, (14 + 8*clamp01(ta/.25))*this.spv('seek', 0), 10, .9, cs.glow*1.2); c.restore(); var fl = red ? 0 : Math.exp(-Math.max(0, ta)/.09)*clamp01((ta + .05)/.05)*Math.min(cs.str, 1.6); if (fl > .01) { c.save(); c.globalCompositeOperation = 'lighter'; var gq = c.createRadialGradient(this.kx, sy, 0, this.kx, sy, 16); gq.addColorStop(0, this.hiC(Math.min(1, .9*fl))); gq.addColorStop(.4, this.ac(.35*fl)); gq.addColorStop(1, this.ac(0)); c.fillStyle = gq; c.fillRect(this.kx - 16, sy - 16, 32, 32); c.restore(); } } }
        if (cs.fx === 34 && tr0.t < .7 && !red) { var e = clamp01(tr0.t/.05)*(1 - clamp01((tr0.t - .35)/.35))*Math.min(cs.str, 1.6); var hx = tr0.hx == null ? this.kx : tr0.hx; this.bolt(c, tr0.vx0, sy, hx, sy, Math.floor(this.clock*20), e, this.spv('seek', 0), 10, cs.glow); } } }
    /* timeline drag looks drawn over the rail: Doom's sigil turns under the stud, or a bolt crawls along the rail behind it */
    if (!red && r.seek && (this.dgI || 0) > .02 && this.kx != null) { var dsy = r.seek.y + r.seek.h/2, dI = this.dgI, dd = this.dgDir || 1, dsp = Math.min(1, Math.abs(this.vel || 0)/400);
      if (!G && cs.fx === 33) { c.save(); c.translate(this.kx, dsy); c.scale(1, .42); this.sigil(c, 0, 0, Math.min(1.2, .85*dI*Math.min(cs.str, 1.6)), this.clock*1.4, 10 + 9*this.spv('seek', 0), 10, 1.4, cs.glow); c.restore(); }
      if (!G && cs.fx === 34) { var L = 60 + 150*dsp; this.bolt(c, this.kx - dd*L, dsy + Math.sin(this.clock*7)*1.5, this.kx - dd*8, dsy, Math.floor(this.clock*18), Math.min(1.3, dI*Math.min(cs.str, 1.6)), this.spv('seek', 0), 7, cs.glow); if (Math.floor(this.clock*9) % 2) this.bolt(c, this.kx - dd*8, dsy, this.kx - dd*(20 + L*.5), dsy - 7 - 6*dsp, Math.floor(this.clock*18) + 5, dI*.7, .4, 4, cs.glow); } }
    /* press effects drawn over the controls */
    if (!red) KEYS.forEach((k) => { var s = this.btn[k], g = this.geo(k); if (!g || s.aT < 0 || k === 'seek' || k === 'volS') return; var a = s.aT, cc = this.ctl(k), q = r[k], pal = this.cpal(k); if ([1, 18, 2, 20, 21, 24].indexOf(s.act) < 0) return; this.clipK(c, k); c.globalAlpha = Math.min(1, cc.str*1.3);
      if (G) {
        if (s.act === 1) this.lash(c, q, g, s, a, pal, cc, k);
        else if (s.act === 18) this.chain(c, g, s, a, false, pal, cc, k);
      } else {
        if (s.act === 1) { var e = clamp01(a/.06)*Math.exp(-Math.max(0, a - .2)/.45)*Math.min(cc.str, 1.6), icx = g.kind ? g.cx : (q.icx || q.x + 24); var pl = g.kind === 0 && !g.flush; this.sigil(c, icx, g.cy, e*(pl ? 1.35 : 1), a*this.spv(k, 1), Math.min((g.kind === 1 ? 12 : g.kind === 2 ? 22 : pl ? Math.min(13, q.h*.32) : 9)*cc.reach, (g.circ ? g.R : q.h/2) + (pl ? 12 : 8) - 15), Math.round(this.spv(k, 0)), 1, cc.glow, pal);
          if (pl) this.sealBand(c, q, g, icx, a, e, Math.round(this.spv(k, 0)), this.spv(k, 1), cc); }
        else if (s.act === 2) this.blast(c, g, s, a, cc, pal, k);
        else if (s.act === 20) this.lightning(c, g, s, a, cc, k, pal);
        else if (s.act === 21) this.orbit(c, g, s, a, cc, k, pal);
        else if (s.act === 24) this.chain(c, g, s, a, true, pal, cc, k); } c.restore(); });
    var keep = [], lim = r.seek ? r.seek.y + r.seek.h/2 + 10 : -1e9, curK = null, clipped = false;
    for (var j = 0; j < this.parts.length; j++) { var o = this.parts[j], ddt = dt*(o.ts || 1); o.age += ddt; var u = Math.max(0, o.age)/o.life; if (u >= 1 || red) continue; keep.push(o);
      if (o.age < 0) continue;
      if (o.g >= 8) { if ((o.k || null) !== curK) { if (clipped) c.restore(); clipped = o.k ? this.clipK(c, o.k) : false; curK = o.k || null; } this.imPart(c, o, ddt, u); continue; }
      if ((o.k || null) !== curK) { if (clipped) c.restore(); clipped = o.k ? this.clipK(c, o.k) : false; curK = o.k || null; }
      if (o.g === 3 || o.g === 5 || o.g === 6) { var dg = o.drag || 1.2; o.vx += Math.sin(T*1.1 + o.ph + o.age*2.)*14*ddt; o.vx *= Math.exp(-dg*ddt); o.vy *= Math.exp(-(o.drag ? dg*.8 : .6)*ddt); if (o.g === 6) o.vy -= 4*ddt; if (o.dark) o.vy -= 16*ddt; o.x += o.vx*ddt; o.y += o.vy*ddt; o.s += (o.dark ? 6 : o.dense ? 7 : 9)*ddt;
        var fade = clamp01((o.y - o.s*.4 - lim)/14); if (o.g !== 3) fade = Math.max(fade, clamp01((o.y - lim + 60)/30)); if (o.free) fade = 1;
        var ain = Math.min(1, o.age/(o.free ? .12 : o.dense ? .35 : .25)), aout = Math.pow(1 - u, 1.4), gc = o.pal ? o.pal.c.map((v) => Math.round(v*235)) : acc;
        c.globalCompositeOperation = 'source-over';
        if (o.g === 3) { var sa = ain*aout*.11*fade, gr = c.createRadialGradient(o.x, o.y, 0, o.x, o.y, o.s); gr.addColorStop(0, 'rgba(' + gc.map((v) => Math.round(v*.5 + 40)).join(',') + ',' + sa + ')'); gr.addColorStop(.5, 'rgba(' + gc.map((v) => Math.round(v*.35 + 20)).join(',') + ',' + sa*.5 + ')'); gr.addColorStop(1, 'rgba(30,60,50,0)'); c.fillStyle = gr; }
        else if (o.g === 6) { var sa = ain*aout*.16*fade, gr = c.createRadialGradient(o.x, o.y, 0, o.x, o.y, o.s); gr.addColorStop(0, 'rgba(70,64,60,' + sa + ')'); gr.addColorStop(.6, 'rgba(50,46,43,' + sa*.45 + ')'); gr.addColorStop(1, 'rgba(30,28,26,0)'); c.fillStyle = gr; }
        else if (o.free) { var sa = Math.min(1, ain*aout*1.25*fade), ox2 = o.x + Math.cos(o.ph)*o.s*.3, oy2 = o.y - o.s*.15 + Math.sin(o.ph)*o.s*.2, gr = c.createRadialGradient(ox2, oy2, 0, o.x, o.y, o.s); if (o.dark) { gr.addColorStop(0, 'rgba(52,72,60,' + sa*.92 + ')'); gr.addColorStop(.45, 'rgba(22,34,27,' + sa*.85 + ')'); gr.addColorStop(.8, 'rgba(8,14,10,' + sa*.4 + ')'); gr.addColorStop(1, 'rgba(4,8,6,0)'); } else { gr.addColorStop(0, 'rgba(88,104,94,' + sa*.85 + ')'); gr.addColorStop(.4, 'rgba(50,62,55,' + sa*.72 + ')'); gr.addColorStop(.75, 'rgba(22,30,26,' + sa*.34 + ')'); gr.addColorStop(1, 'rgba(10,16,13,0)'); } c.fillStyle = gr; }
        else { var sa = ain*aout*(o.dense ? .7 : .5)*fade, gr = c.createRadialGradient(o.x, o.y - o.s*.15, 0, o.x, o.y, o.s); gr.addColorStop(0, 'rgba(4,10,7,' + sa + ')'); gr.addColorStop(.35, 'rgba(8,22,15,' + sa*.75 + ')'); gr.addColorStop(.7, 'rgba(' + gc.map((v) => Math.round(v*.2)).join(',') + ',' + sa*.3 + ')'); gr.addColorStop(1, 'rgba(16,40,30,0)'); c.fillStyle = gr; }
        c.beginPath(); c.arc(o.x, o.y, o.s, 0, Math.PI*2); c.fill();
        if (o.g === 5 && o.gl) { var ga = ain*aout*o.gl*(o.free ? .9 : .42)*fade*(o.dense ? .6 + .4*Math.sin(o.age*4 + o.ph) : .35 + .65*Math.exp(-o.age/.5)); if (ga > .004) { c.globalCompositeOperation = 'lighter'; var gx = o.x + Math.cos(o.ph)*o.s*.25, gy = o.y + Math.sin(o.ph)*o.s*.2, g2 = c.createRadialGradient(gx, gy, 0, gx, gy, o.s*.7); g2.addColorStop(0, 'rgba(' + gc.join(',') + ',' + ga + ')'); g2.addColorStop(.5, 'rgba(' + gc.map((v) => Math.round(v*.6)).join(',') + ',' + ga*.35 + ')'); g2.addColorStop(1, 'rgba(10,60,40,0)'); c.fillStyle = g2; c.beginPath(); c.arc(gx, gy, o.s*.7, 0, Math.PI*2); c.fill(); } }
        continue; }
      if (o.g === 4) { o.vy += 40*ddt; o.vx += Math.sin(T*3 + o.ph)*30*ddt; o.vx *= Math.exp(-2*ddt); o.x += o.vx*ddt; o.y += o.vy*ddt; var aa = Math.min(1, o.age*6)*(1 - u)*.75;
        c.globalCompositeOperation = 'source-over'; c.fillStyle = 'rgba(' + (o.ph > 4 ? '150,140,132' : '96,90,86') + ',' + aa + ')'; c.save(); c.translate(o.x, o.y); c.rotate(o.ph + o.age*3); c.fillRect(-o.s, -o.s*.45, o.s*2, o.s*.9); c.restore();
        if (o.age < .25) { c.globalCompositeOperation = 'lighter'; var ec = this.pcol(o, true, .6*(1 - o.age/.25)); c.fillStyle = 'rgba(' + ec.join(',') + ',' + (.8*(1 - o.age/.25)) + ')'; c.fillRect(o.x - o.s*.5, o.y - o.s*.3, o.s, o.s*.6); }
        continue; }
      var px0 = o.x, py0 = o.y;
      if (o.g === 7) { var an = o.a0 + o.turns*Math.PI*2*u, rx = o.rx*(1 - .3*u); o.x = o.cx + Math.cos(an)*rx; o.y = o.cy - o.rise*u + Math.sin(an)*rx*.28; o.T *= Math.exp(-ddt/1.2); var depth = .55 + .45*Math.sin(an);
        var col = this.pcol(o, G, o.T), al = Math.min(1, o.T*1.6)*Math.min(1, (1 - u)*3)*Math.min(1, o.age*10)*depth; c.globalCompositeOperation = 'lighter'; c.lineCap = 'round';
        c.strokeStyle = 'rgba(' + col.join(',') + ',' + al*.25 + ')'; c.lineWidth = o.s*3; c.beginPath(); c.moveTo(o.x, o.y); c.lineTo(px0, py0); c.stroke();
        c.strokeStyle = 'rgba(' + col.join(',') + ',' + al + ')'; c.lineWidth = o.s; c.beginPath(); c.moveTo(o.x, o.y); c.lineTo(px0, py0); c.stroke(); continue; }
      if (o.g === 2) { o.vy += 520*ddt; o.vx *= Math.exp(-2.2*ddt); o.T *= Math.exp(-ddt/.35); if (o.floor && o.y > o.floor && o.vy > 0) { o.y = o.floor; o.vy *= -.35; o.vx *= .6; } }
      else if (o.g === 0) { var dr = o.drag || 1.3; o.vy -= 50*o.T*ddt; o.vx += Math.sin(T*1.9 + o.ph + o.y*.045)*70*ddt + this.opts.gr.wind*40*ddt; o.vx *= Math.exp(-dr*ddt); o.vy *= Math.exp(-(o.drag ? dr*.7 : .8)*ddt); o.T *= Math.exp(-ddt/.8); }
      else { o.vy -= 6*ddt; o.vx += Math.sin(T*1.2 + o.ph)*22*ddt + this.opts.dd.wind*20*ddt; o.vx *= Math.exp(-(o.free ? 3 : 1.6)*ddt); o.vy *= Math.exp(-.5*ddt); o.T *= Math.exp(-ddt/1.4); }
      o.x += o.vx*ddt; o.y += o.vy*ddt;
      var col = this.pcol(o, o.g !== 1, o.T*(o.g === 1 ? .95 : 1.05)), al = Math.min(1, o.T*1.5)*Math.min(1, (1 - u)*2.5)*Math.min(1, o.age*(o.g === 2 ? 40 : 8)); if (o.g === 1 && r.seek && !o.free) al *= clamp01((o.y - r.seek.y - r.seek.h/2 - 10)/12);
      c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; var l = o.l || .02;
      c.strokeStyle = 'rgba(' + col.join(',') + ',' + (al*.22) + ')'; c.lineWidth = o.s*2.6; c.beginPath(); c.moveTo(o.x, o.y); c.lineTo(o.x - o.vx*l, o.y - o.vy*l); c.stroke();
      c.strokeStyle = 'rgba(' + col.join(',') + ',' + al + ')'; c.lineWidth = o.s; c.beginPath(); c.moveTo(o.x, o.y); c.lineTo(o.x - o.vx*l, o.y - o.vy*l); c.stroke(); }
    if (clipped) c.restore(); this.parts = keep; c.globalCompositeOperation = 'source-over'; }
  /* containment: a control's effects are clipped to its own outline plus a small margin, and never above the timeline */
  clipK(c, k){ var q = this.rects[k], g = this.geo(k); c.save(); if (!q || !g) return true; var mg = this.state.look === 'im' ? (g.kind === 0 && !g.flush ? 9 : g.circ ? 6 : 4) : g.kind === 0 && !g.flush ? 12 : 8, sk = this.rects.seek, top = sk ? sk.y + sk.h/2 + 8 : -1e9; c.beginPath();
    if (g.circ) c.arc(g.cx, g.cy, g.R + mg, 0, Math.PI*2); else { var x = q.x - mg, y = q.y - mg, w = q.w + 2*mg, h = q.h + 2*mg, rr = Math.min(h/2, (g.rad || 8) + mg); if (c.roundRect) c.roundRect(x, y, w, h, rr); else c.rect(x, y, w, h); }
    c.clip(); if (top > q.y - mg) { c.beginPath(); c.rect(q.x - 200, top, q.w + 400, 2000); c.clip(); } return true; }
  /* one forged link with depth: a cast shadow, a shaded metal body, a specular glint; heat glows from inside the steel (Ghost Rider) or green energy runs through dark iron (Doom) */
  link(c, x, y, ang, face, sz, hot, fade, pal, spectral, en){ if (fade < .01) return; c.save(); c.translate(x, y); c.rotate(ang); c.scale(sz, sz); c.lineCap = 'round';
    var shape = (dx, dy) => { c.beginPath(); if (face) c.ellipse(dx, dy, 4, 2.35, 0, 0, Math.PI*2); else { c.moveTo(-4.2 + dx, dy); c.lineTo(4.2 + dx, dy); } };
    c.globalCompositeOperation = 'source-over'; shape(.9, 1.7); c.strokeStyle = 'rgba(0,0,0,' + .32*fade + ')'; c.lineWidth = face ? 3.4 : 3.6; c.stroke(); shape(.45, .9); c.strokeStyle = 'rgba(0,0,0,' + .6*fade + ')'; c.lineWidth = face ? 2.3 : 2.6; c.stroke();
    var gr = c.createLinearGradient(0, -2.6, 0, 2.6), cool = 1 - clamp01(hot*.9);
    if (spectral) { gr.addColorStop(0, 'rgba(120,138,132,' + fade + ')'); gr.addColorStop(.45, 'rgba(40,48,45,' + fade + ')'); gr.addColorStop(1, 'rgba(8,12,10,' + fade + ')'); }
    else { var hc = bbP(.18 + .3*hot, pal || this.palG); gr.addColorStop(0, 'rgba(' + [150, 144, 138].map((v, i) => Math.round(v*cool + hc[i]*(1 - cool))).join(',') + ',' + fade + ')'); gr.addColorStop(.45, 'rgba(' + [58, 53, 50].map((v, i) => Math.round(v*cool + hc[i]*.55*(1 - cool))).join(',') + ',' + fade + ')'); gr.addColorStop(1, 'rgba(' + [20, 17, 16].map((v, i) => Math.round(v*cool + hc[i]*.25*(1 - cool))).join(',') + ',' + fade + ')'); }
    shape(0, 0); c.strokeStyle = gr; c.lineWidth = face ? 1.7 : 2.1; c.stroke();
    c.beginPath(); if (face) c.ellipse(0, 0, 4, 2.35, 0, Math.PI*1.08, Math.PI*1.62); else { c.moveTo(-3.4, -.5); c.lineTo(3.4, -.5); } c.strokeStyle = 'rgba(255,248,236,' + (spectral ? .35 : .55*cool + .2)*fade + ')'; c.lineWidth = .5; c.stroke();
    c.globalCompositeOperation = 'lighter';
    if (spectral) { var e = en == null ? .6 : en; if (e > .01) { shape(0, 0); c.strokeStyle = this.ac(Math.min(1, .28*e*fade)); c.lineWidth = face ? 3.6 : 4; c.stroke(); c.strokeStyle = this.hiC(Math.min(1, .9*e*fade)); c.lineWidth = face ? .6 : .7; c.stroke(); } }
    else if (hot > .03) { var col = bbP(.24 + .36*hot, pal || this.palG); shape(0, 0); c.strokeStyle = 'rgba(' + col.join(',') + ',' + Math.min(1, .85*hot)*fade + ')'; c.lineWidth = face ? 1.1 : 1.3; c.stroke(); c.strokeStyle = 'rgba(' + col.join(',') + ',' + .16*hot*fade + ')'; c.lineWidth = 4.6; c.stroke(); }
    c.restore(); }
  /* Ghost Rider chain lash: a hot chain whips through along the welt path and is gone */
  lash(c, q, g, s, a, pal, cc, k){ a *= this.spv(k, 1); var wh = this.spv(k, 0); var cx = g.cx, cy = g.cy, fl = !!g.flush, head = clamp01(a/(fl ? .24 : .18)), tail = fl ? clamp01((a - .34)/.5) : clamp01((a - .2)/.36); tail = tail*tail*(3 - 2*tail); var hd = 1 - Math.pow(1 - head, 2), kind = g.kind, orr = {x:q.x, y:q.y, w:q.w, h:q.h, rad:g.rad || 8}, u0 = s.side > 0 ? .5 + (q.h/2)/(2*(q.w + q.h)) : 0;
    var pt = (u) => { if (fl && !kind) { var o = outlinePt(orr, false, u0 + (s.side > 0 ? 1 : -1)*u*.98, -3.5); return [o[0], o[1], o[2] + (s.side > 0 ? 0 : Math.PI)]; } if (kind) { var rr = g.rt, an = s.a0 + (s.dir || 1)*u*Math.PI*2; return [cx + Math.cos(an)*rr, cy + Math.sin(an)*rr, an + Math.PI/2]; }
      var x = s.side > 0 ? q.x + q.w*u : q.x + q.w*(1 - u), amp = Math.max(2, q.h/2 - 13), y = cy + amp*Math.sin(u*Math.PI*1.5 + .6), y2 = cy + amp*Math.sin((u + .01)*Math.PI*1.5 + .6), x2 = s.side > 0 ? q.x + q.w*(u + .01) : q.x + q.w*(1 - u - .01); return [x, y, Math.atan2(y2 - y, x2 - x)]; };
    var len = kind ? Math.PI*2*g.rt : fl ? 2*(q.w + q.h) - 14 : q.w*1.1, n = Math.floor(len/6.5), wob = 1 - head, sz = g.flush || kind === 1 ? .85 : 1;
    for (var i = 0; i <= n; i++) { var u = i/n; if (u > hd || u < tail) continue; var p = pt(u), fade = clamp01((hd - u)*12)*clamp01((u - tail)*10 + .2), off = Math.sin(u*14 - a*40)*2.2*wob*(kind || fl ? 0 : 1), hot = Math.min(1.4, clamp01(1 - (hd - u)*2.2)*Math.min(cc.str, 1.5)*wh);
      this.link(c, p[0], p[1] + off, p[2], i % 2 === 0, sz, hot, fade, pal, false); }
    c.globalCompositeOperation = 'source-over'; }
  /* a chain coils round the outline (red-hot steel for Ghost Rider, dark iron carrying green energy for Doom), crawls as it tightens, bites, then lets go: the steel cools to grey, the spectral iron dissolves */
  chain(c, g, s, a, spectral, pal, cc, k){ var wraps = this.spv(k, 0), small = g.flush || g.kind === 1, sz = this.spv(k, 1)*Math.min(1.15, .8 + .2*cc.reach)*(small ? .78 : 1), pitch = 6.6*sz, dirn = (cc.mirror ? -1 : 1)*(s.side || 1);
    var inT = clamp01(a/.38), hd = 1 - Math.pow(1 - inT, 2), bite = a > .38 ? Math.exp(-(a - .38)/.25) : 0, rel = clamp01((a - .95)/.45), hold = 1 - rel*rel; if (hold <= .01) return;
    var mg = g.kind === 0 && !g.flush ? 12 : 8, m0 = 2.6*sz + 1.6*(1 - inT) - .9*bite + 1.5*rel, per = g.circ ? Math.PI*2*(g.R + m0) : 2*(g.w + g.h), n = Math.max(10, Math.floor(per*wraps/pitch)), crawl = dirn*(a*.05 + .04*inT), u0 = s.side > 0 ? .0 : .5;
    var str = Math.min(cc.str, 1.5), en0 = .55 + .45*bite;
    for (var i = 0; i <= n; i++) { var u = i/n*wraps; if (u/wraps > hd) break; var coil = Math.floor(u), m = Math.min(mg - 2.5*sz, m0 + coil*2*sz), p = outlinePt(g, g.circ, u0 + dirn*u + crawl, m), lead = clamp01((hd*wraps - u)*3);
      var hot = spectral ? 0 : Math.max(0, Math.min(.8, (.04 + .7*bite*bite + .7*(1 - lead)*inT)*str*(1 - rel*1.2)*(1 - .25*coil))), en = spectral ? en0*(.55 + .45*Math.sin(u*18 - a*14))*str*(1 - rel) : 0;
      var sag = rel*rel*3*(.6 + .4*Math.sin(i*1.7)), fade = hold*(spectral ? 1 - clamp01(rel*1.6 - (i % 3)*.1) : 1)*clamp01(lead*2 + .4);
      this.link(c, p[0], p[1] + sag, p[2] + (dirn < 0 ? Math.PI : 0) + rel*.4*Math.sin(i), i % 2 === 0, sz*(i % 2 === 0 ? 1.06 : .92), hot, fade, pal, spectral, en); }
    c.globalCompositeOperation = 'source-over'; }
  sigil(c, x, y, e, t, R0, n, spin, glow, pal){ if (e < .01) return; n = n || 8; spin = spin == null ? 1 : spin; glow = glow == null ? 1 : glow; var ac = this.ac, hi = this.hiC;
    c.save(); c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; var R = (R0 || 14) + 6*clamp01(t/.5), rot = t*.6*spin;
    c.beginPath(); c.arc(x, y, R, 0, Math.PI*2); c.strokeStyle = ac(Math.min(1, .22*e*glow)); c.lineWidth = 2.4; c.stroke(); c.strokeStyle = hi(Math.min(1, .55*e)); c.lineWidth = .7; c.stroke();
    for (var i = 0; i < n; i++) { var a = rot + i/n*Math.PI*2; glyph(c, x + Math.cos(a)*(R + 5.5), y + Math.sin(a)*(R + 5.5), a, 2.3, GLYPHS[(i*7 + 2) % 16]); c.strokeStyle = ac(Math.min(1, .3*e*glow)); c.lineWidth = 2; c.stroke(); c.strokeStyle = hi(Math.min(1, .8*e)); c.lineWidth = .7; c.stroke(); }
    var g = c.createRadialGradient(x, y, 0, x, y, R*1.4); g.addColorStop(0, hi(Math.min(1, .3*e*glow))); g.addColorStop(1, ac(0)); c.fillStyle = g; c.beginPath(); c.arc(x, y, R*1.4, 0, Math.PI*2); c.fill(); c.restore(); }
  /* Doom rune seal on a plate: the seal's runes run out from the icon round the whole frame, inside it, and light the rim as they pass */
  sealBand(c, q, g, icx, t, e, n, spin, cc){ if (e < .01) return; var ac = this.ac, hi = this.hiC, rr = {x:q.x, y:q.y, w:q.w, h:q.h, rad:g.rad || 8}, m = -4.5, P = 2*(q.w + q.h), N = Math.max(10, Math.round(P/15*Math.min(1.4, Math.max(.6, n/8)))), cov = clamp01(t/.32), u0 = clamp01((icx - q.x)/q.w)*q.w/P;
    c.save(); c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; var gl = cc.glow;
    c.beginPath(); for (var j = 0; j <= 64; j++) { var p = outlinePt(rr, false, j/64, -1.2); if (j) c.lineTo(p[0], p[1]); else c.moveTo(p[0], p[1]); }
    c.strokeStyle = ac(Math.min(1, .5*e*gl*cov)); c.lineWidth = 3; c.stroke(); c.strokeStyle = hi(Math.min(1, .7*e*cov)); c.lineWidth = .9; c.stroke();
    for (var i = 0; i < N; i++) { var du = ((i + .5)/N + 1) % 1, d2 = Math.min(du, 1 - du)*2; if (d2 > cov) continue; var u = u0 + du + t*.03*spin, p = outlinePt(rr, false, u, m), fl = Math.exp(-Math.max(0, cov - d2)/.25);
      glyph(c, p[0], p[1], p[2] - Math.PI/2, 2.1, GLYPHS[(i*5 + 3) % 16]); c.strokeStyle = ac(Math.min(1, (.35 + .5*fl)*e*gl)); c.lineWidth = 2.2; c.stroke(); c.strokeStyle = hi(Math.min(1, (.6 + .4*fl)*e)); c.lineWidth = .8; c.stroke(); }
    c.restore(); }
  /* Doom hand blast: a flare of energy where the cast leaves the control */
  blast(c, g, s, a, cc, pal, k){ var e = clamp01(a/.04)*Math.exp(-a/.32)*Math.min(cc.str, 1.6); if (e < .01) return; var sd = s.side || 1, sx = g.cx - sd*((g.circ ? g.R*.75 : g.w/2 - 7)), pan = g.flush && g.w < 80 && g.w > g.h*1.2, sy = g.cy + (g.circ ? g.R*.15 : pan ? 2 : g.flush && g.w < 80 ? g.h*.04 : g.h*.3), R = Math.min(g.h*(pan ? .3 : g.flush && g.w < 80 ? .6 : .45), 16)*(.7 + .3*this.spv(k, 0))*Math.min(1.3, cc.reach)*(.6 + .4*cc.glow);
    c.save(); c.beginPath(); if (g.circ) c.arc(g.cx, g.cy, g.R - 1, 0, Math.PI*2); else c.rect(g.cx - g.w/2 + 1, g.cy - g.h/2 + 1, g.w - 2, g.h - 2); c.clip(); c.globalCompositeOperation = 'lighter'; c.translate(sx, sy); c.rotate(sd > 0 ? 0 : Math.PI); c.scale(1, .45*this.spv(k, 1)); var gr = c.createRadialGradient(0, 0, 0, 0, 0, R); gr.addColorStop(0, this.hiC(Math.min(1, .85*e))); gr.addColorStop(.3, this.ac(.35*e)); gr.addColorStop(1, this.ac(0)); c.fillStyle = gr; c.beginPath(); c.arc(0, 0, R, 0, Math.PI*2); c.fill(); c.restore(); }
  /* a jagged bolt between two points, re-seeded every 50 ms so it crackles */
  bolt(c, x0, y0, x1, y1, seed, e, branch, amp, glow){ if (e < .01) return; var R = mulberry(seed*7919 + 13), pts = [[x0, y0], [x1, y1]];
    for (var lv = 0; lv < 5; lv++) { var np = [pts[0]]; for (var i = 1; i < pts.length; i++) { var a = pts[i - 1], b = pts[i], dx = b[0] - a[0], dy = b[1] - a[1], L = Math.hypot(dx, dy) || 1, off = (R() - .5)*amp*Math.pow(.55, lv)*2; np.push([(a[0] + b[0])/2 - dy/L*off, (a[1] + b[1])/2 + dx/L*off]); np.push(b); } pts = np; }
    var path = (P) => { c.beginPath(); c.moveTo(P[0][0], P[0][1]); for (var i = 1; i < P.length; i++) c.lineTo(P[i][0], P[i][1]); };
    c.save(); c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; c.lineJoin = 'round';
    path(pts); c.strokeStyle = this.ac(Math.min(1, .18*e*glow)); c.lineWidth = 7; c.stroke(); c.strokeStyle = this.ac(Math.min(1, .5*e)); c.lineWidth = 2.4; c.stroke(); c.strokeStyle = this.hiC(Math.min(1, e)); c.lineWidth = .9; c.stroke();
    var nb = Math.round(branch*3); for (var b = 0; b < nb; b++) { var i0 = 4 + Math.floor(R()*(pts.length - 8)), p = pts[i0], q = pts[Math.min(pts.length - 1, i0 + 4)], dx = q[0] - p[0], dy = q[1] - p[1], L = Math.hypot(dx, dy) || 1, ang = Math.atan2(dy, dx) + (R() < .5 ? -1 : 1)*rnd(.4, .9), bl = L*rnd(2, 4)*branch;
      var bp = [p]; for (var j = 1; j <= 5; j++) bp.push([p[0] + Math.cos(ang)*bl*j/5 + (R() - .5)*amp*.5, p[1] + Math.sin(ang)*bl*j/5 + (R() - .5)*amp*.5]);
      path(bp); c.strokeStyle = this.ac(Math.min(1, .35*e)); c.lineWidth = 1.6; c.stroke(); c.strokeStyle = this.hiC(Math.min(1, .6*e)); c.lineWidth = .6; c.stroke(); }
    c.restore(); }
  /* eldritch lightning: forked arcs crack across the face between points on the rim, re-striking every 50 ms; a crawling arc runs the outline */
  lightning(c, g, s, a, cc, k, pal){ var nb = Math.round(this.spv(k, 0)), br = this.spv(k, 1), seed = Math.floor(this.clock*20), env = clamp01(a/.03)*(1 - clamp01((a - .55)/.45))*Math.min(cc.str, 1.6), amp = Math.min(8, 3 + g.h*.12)*Math.min(1.3, cc.reach);
    for (var b = 0; b < nb; b++) { var R = mulberry(b*131 + Math.floor(seed/2)*17), vis = R() > .2 ? 1 : .25, u1 = R(), u2 = u1 + .28 + .44*R(), p1 = outlinePt(g, g.circ, u1, -1.5), p2 = outlinePt(g, g.circ, u2, -1.5);
      this.bolt(c, p1[0], p1[1], p2[0], p2[1], seed + b*31, env*vis, br*.6, amp, cc.glow); }
    var cr = clamp01(a/.05)*(1 - clamp01((a - .35)/.3)); if (cr > .01) { var u0 = (a*1.6*(s.side || 1)) % 1, pts = []; for (var i = 0; i <= 10; i++) { var p = outlinePt(g, g.circ, u0 + i*.012, .5); pts.push(p); } this.bolt(c, pts[0][0], pts[0][1], pts[10][0], pts[10][1], seed + 977, cr*Math.min(cc.str, 1.6), 0, 2.5, cc.glow); } }
  /* sigil orbit: glyphs ride an ellipse hugging the control, small and bright in front, dim behind, then draw inward and flash */
  orbit(c, g, s, a, cc, k, pal){ var n = Math.round(this.spv(k, 0)), spd = this.spv(k, 1), mg = g.kind === 0 && !g.flush ? 12 : 8, rx0 = (g.circ ? g.R : g.w/2) + mg*.45, ry0 = (g.circ ? g.R : g.h/2) + mg*.45, inn = clamp01((a - 1.05)/.3), sc = 1 - .8*inn*inn, rx = rx0*sc, ry = ry0*sc, rot = (cc.mirror ? -1 : 1)*a*4*spd, gs = g.circ || g.flush ? 3.6 : 4, small = g.circ || g.flush;
    var e = clamp01(a/.15)*(1 - clamp01((a - 1.3)/.15))*Math.min(cc.str, 1.6); if (e < .01) return; c.save(); c.lineCap = 'round';
    c.globalCompositeOperation = 'lighter'; c.beginPath(); c.ellipse(g.cx, g.cy, rx, ry, 0, 0, Math.PI*2); c.strokeStyle = this.ac(Math.min(1, (small ? .3 : .16)*e*cc.glow)); c.lineWidth = 1.2; c.stroke(); c.strokeStyle = this.ac(Math.min(1, (small ? .12 : .07)*e*cc.glow)); c.lineWidth = 5; c.stroke();
    if (small) for (var i = 0; i < n; i++) { var an = rot + i/n*Math.PI*2, tr = (cc.mirror ? 1 : -1)*Math.min(.9, .25*spd + .3); c.beginPath(); c.ellipse(g.cx, g.cy, rx, ry, 0, Math.min(an, an + tr), Math.max(an, an + tr)); c.strokeStyle = this.ac(Math.min(1, .35*e*cc.glow)); c.lineWidth = 2.4; c.stroke(); c.strokeStyle = this.hiC(Math.min(1, .35*e)); c.lineWidth = .8; c.stroke(); }
    for (var i = 0; i < n; i++) { var an = rot + i/n*Math.PI*2, x = g.cx + Math.cos(an)*rx, y = g.cy + Math.sin(an)*ry, depth = .3 + .7*(.5 + .5*Math.sin(an));
      c.globalCompositeOperation = 'source-over'; glyph(c, x, y, an + Math.PI/2, gs*(.75 + .25*depth), GLYPHS[(i*5 + 3) % 16]); c.strokeStyle = 'rgba(0,0,0,' + (.55*e*depth) + ')'; c.lineWidth = 3.4; c.stroke();
      c.globalCompositeOperation = 'lighter'; glyph(c, x, y, an + Math.PI/2, gs*(.75 + .25*depth), GLYPHS[(i*5 + 3) % 16]); c.strokeStyle = this.ac(Math.min(1, .32*e*depth*cc.glow)); c.lineWidth = 2.6; c.stroke(); c.strokeStyle = this.hiC(Math.min(1, 1.1*e*depth)); c.lineWidth = 1.1; c.stroke(); }
    if (a > 1.25) { var f = Math.exp(-(a - 1.3)/.1)*Math.min(cc.str, 1.6), R0 = Math.max(rx0, ry0), gr = c.createRadialGradient(g.cx, g.cy, 0, g.cx, g.cy, R0); gr.addColorStop(0, this.hiC(Math.min(1, .6*f))); gr.addColorStop(1, this.ac(0)); c.fillStyle = gr; c.beginPath(); c.arc(g.cx, g.cy, R0, 0, Math.PI*2); c.fill(); }
    c.restore(); c.globalCompositeOperation = 'source-over'; }
  themePal(th){ var o = this.opts[th], hexc = o.cust ? o.cc : SWATCH[th][o.sw] ? SWATCH[th][o.sw][1] : SWATCH[th][0][1];
    if (th === 'gr') return (!o.cust && o.sw < 3) ? PAL_GR[o.sw] : palOf(hexc);
    if (th === 'im') { if (!o.cust && o.sw === 0) return PAL_IM; var q = palOf(hexc); q.s = 6.5; return q; }
    if (!o.cust && o.sw === 0) return PAL_DD; var p = palOf(hexc); p.w = p.c.map((v) => .3 + .7*v); p.s = 6.5; return p; }
  renderGL(G, T){ if (this.state.look === 'im') return this.renderIM(T); var th = this.state.look, pal = this.themePal(th); this.palG = G ? pal : PAL_GR[0]; this.palP = G ? pal : (pal === PAL_DD ? {e:[4,2,2.7], w:[.5,1,.66], s:6.5, c:PAL_DD.c} : pal);
    var gl = this.gl; if (!gl) { if (this.vctx && this.filmC) { this.vctx.setTransform(1,0,0,1,0,0); this.vctx.drawImage(this.filmC, 0, 0, this.vis.width, this.vis.height); } return; }
    var U = this.ua, r = this.rects, red = this.reduced(), og = this.opts.gr, od = this.opts.dd, o = this.opts[th]; ['bR','bA','bB','bC','bD','bE','bF','bG','bH','bI'].forEach((n) => U[n].fill(0));
    KEYS.forEach((k, i) => { var q = r[k], s = this.btn[k], c = this.ctl(k); if (!q) return; var kind = this.kinds[k] || 0, jk = kind === 1 || kind === 2 ? kind : 0, ix = i*4;
      U.bR.set([q.x, q.y, q.w, q.h], ix); U.bA.set([kind === 2 ? q.w/2 : kind === 1 ? q.w/2 : (q.rad || 11), s.h, s.ff, G ? s.cT : s.gI], ix); U.bB.set([s.ix, s.iy, s.bp, kind], ix);
      U.bC.set([s.press, s.spin, (!G && jk < 2) ? (s.fT >= 0 ? s.fT + (red ? 1 : 0) : -1) : s.gp, s.ch], ix);
      if (k === 'volS') U.bD.set([this.muted ? 0 : this.vol, 0, this.volDrag, (c.fx === 44 && c.idle) ? 1 : 0], ix); else U.bD.set([s.on, s.a0, s.fT >= 0 ? s.sw : (G ? 1 : 0), s.dir], ix);
      U.bE.set([s.aT >= 0 ? s.act : (k === 'volS' ? c.fx : 0), s.aT >= 0 ? s.aT : -1, s.side, s.lit], ix); if (s.cd) U.bF.set(s.cd, ix);
      var f = fxOf(th, k, c.fx), sp = [0, 1, 2].map((j) => f.sp[j] ? this.spv(k, j) : 1);
      U.bG.set([c.str, c.reach, c.glow, c.smoke], ix); U.bH.set([sp[0], sp[1], sp[2], o.idle && c.idle ? c.idleL : 0], ix);
      if (c.colOn) { var pc = palOf(c.col); U.bI.set([pc.e[0], pc.e[1], pc.e[2], 1], ix); } });
    U.cR.fill(0); U.cP.fill(0); var idl = o.idle ? 1 : 0;
    this.conts.forEach((ct, j) => { var lit = 0; KEYS.forEach((k) => { var q = r[k], s = this.btn[k]; if (!q || q.x < ct.x - 2 || q.x + q.w > ct.x + ct.w + 2 || q.y < ct.y - 2 || q.y + q.h > ct.y + ct.h + 2) return; lit = Math.max(lit, s.h*.5, s.ff, s.gI*.8, s.lit, s.aT >= 0 && s.act >= 10 ? clamp01(1 - s.aT/1.4)*.6 : 0); });
      U.cR.set([ct.x, ct.y, ct.w, ct.h], j*4); U.cP.set([ct.rad, 0, lit, idl], j*4); });
    var sr = r.seek || {x:0, y:0, w:0, h:0}, sy = sr.y + sr.h/2, kx = this.kx == null ? sr.x : this.kx, tr = this.trail, cs = this.ctl('seek'), sb = this.btn.seek;
    gl.viewport(0, 0, this.glc.width, this.glc.height);
    gl.uniform2f(this.u.res, this.W, this.H); gl.uniform1f(this.u.k, this.glc.width/this.W); gl.uniform1f(this.u.tm, T % 600); gl.uniform1f(this.u.gm, G ? 0 : 1); gl.uniform1f(this.u.rm, red ? 1 : 0);
    ['bR','bA','bB','bC','bD','bE','bF','bG','bH','bI','cR','cP'].forEach((n) => gl.uniform4fv(this.u[n], U[n]));
    gl.uniform4f(this.u.sk, sr.x, sy, sr.w, kx); gl.uniform4f(this.u.kn, kx, this.vel, this.seekH, this.rot);
    gl.uniform4f(this.u.tr, tr ? tr.vx0 : 0, tr ? tr.x1 : 0, tr ? (red ? tr.t + .5 : tr.t) : 0, tr ? 1 : 0);
    var p = this.ptr; gl.uniform4f(this.u.ptr, p ? p.x : -999, p ? p.y : -999, red ? 0 : (this.dgI || 0)*(this.dgDir || 1), p ? 1 : 0);
    var ii = og.idle ? og.idleI : 0;
    gl.uniform4f(this.u.o1, og.style, og.inten, 3 + 11*og.height, og.region); gl.uniform4f(this.u.o2, og.knob ? 2 : 0, og.flick, og.sw, ii);
    gl.uniform4f(this.u.o3, og.wisps, og.embers, og.haze, G ? 1 : od.surge); gl.uniform4f(this.u.o4, od.idle ? od.amount : 0, od.mix, od.drift, od.runes);
    gl.uniform4f(this.u.o5, o.wind, o.turb, G ? og.black : 0, G ? og.heat : 1); gl.uniform4f(this.u.o6, 6 + 24*od.plume, od.fil, od.motes, cs.fx);
    gl.uniform4f(this.u.pe, pal.e[0], pal.e[1], pal.e[2], pal.s); gl.uniform4f(this.u.pw, pal.w[0], pal.w[1], pal.w[2], 0); gl.uniform4f(this.u.LC, pal.c[0], pal.c[1], pal.c[2], 1);
    var C = pal.c, gm = (G || pal === PAL_DD) ? [1,0,0, 0,1,0, 0,0,1] : [C[0]*.2 + .1, C[1]*.2 + .1, C[2]*.2 + .1, C[0]*.95, C[1]*.95, C[2]*.95, C[0]*.3 + .05, C[1]*.3 + .05, C[2]*.3 + .05]; gl.uniformMatrix3fv(this.u.GM, false, gm);
    gl.uniform4f(this.u.sq, sb.aT >= 0 ? cs.fx : -1, sb.aT >= 0 ? sb.aT : -1, cs.str, .5*this.spv('seek', 0)*cs.reach); gl.uniform4f(this.u.sq2, cs.glow, cs.smoke, cs.idle && o.idle ? cs.idleL : (cs.idle ? .35 : 0), this.spv('seek', 0));
    gl.uniform4f(this.u.vq, 0, 0, 0, 0); gl.uniform4f(this.u.vq2, 0, 0, 0, 0);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); var v = this.vctx; v.setTransform(1,0,0,1,0,0); v.drawImage(this.glc, 0, 0); }

  /* ---------- studio: sliders ---------- */
  slDef(id){ var th = this.state.look, parts = id.split(':'), t = parts[0], key = parts[1], o = this.opts[th], sel = this.ui.sel[th], c = o.ctl[sel];
    if (t === 'g') { var g = GSL[th].find((x) => x[0] === key); if (!g) return null; return {name:g[1], min:g[2], max:g[3], fmt:g[4], get: () => o[key], set: (v) => { o[key] = v; }}; }
    if (t === 'c') { var d = CD[key]; if (!d) return null; return {name:d[0], min:d[2], max:d[3], fmt:d[4], get: () => c[key], set: (v) => { c[key] = v; }}; }
    if (t === 's') { var f = fxOf(th, sel, c.fx), j = parseInt(key), sd = f.sp[j]; if (!sd) return null; return {name:sd[0], min:sd[2], max:sd[3], fmt:sd[4], get: () => this.spv(sel, j), set: (v) => { if (!c.sp[f.id]) c.sp[f.id] = f.sp.map((x) => x[1]); c.sp[f.id][j] = v; }}; }
    return null; }
  slGet(id){ var d = this.slDef(id); return d ? d.get() : 0; }
  slSet(id, v){ var d = this.slDef(id); if (!d) return; v = Math.max(d.min, Math.min(d.max, v)); if (d.fmt === 'n') v = Math.round(v); else v = Math.round(v*1000)/1000; d.set(v); }
  slTxt(d, v, id){ var f = d.fmt; if (f === '%') return Math.round(v*100) + '%'; if (f === 'x') return v.toFixed(2) + '×'; if (f === 's') return v.toFixed(2) + ' s'; if (f === 'n') return String(Math.round(v)); if (f === 'deg') return Math.round(v) + '°';
    if (f === 'wind') return Math.abs(v) < .04 ? 'Still' : (v < 0 ? 'Left ' : 'Right ') + Math.round(Math.abs(v)*100) + '%'; if (f === 'x9') return (v/9).toFixed(2) + '×';
    if (f === 'dur') { var th = this.state.look, sel = this.ui.sel[th], fx = fxOf(th, sel, this.ctl(sel).fx); return (fx.win*v).toFixed(2) + ' s'; } return v.toFixed(2); }
  slStart(el, e){ e.preventDefault(); var t = el.querySelector('.t'); if (!t) return; this.sl = {id: el.dataset.sl, el: el, tr: t.getBoundingClientRect()}; try { el.setPointerCapture && el.setPointerCapture(e.pointerId); } catch (x) {} this.slMove(e); }
  slMove(e){ var s = this.sl, d = this.slDef(s.id); if (!d) return; var u = clamp01((e.clientX - s.tr.left)/s.tr.width); this.slSet(s.id, d.min + (d.max - d.min)*u); var v = d.get();
    s.el.style.setProperty('--v', ((v - d.min)/(d.max - d.min)*100).toFixed(1)); var x = s.el.querySelector('.x'); if (x) x.textContent = this.slTxt(d, v, s.id); s.el.setAttribute('aria-valuenow', String(v)); }
  slEnd(){ var id = this.sl.id; this.sl = null; this.save(); this.autoPrev(id); }
  autoPrev(id){ if (!this.ui.auto || !id || id.indexOf('g:') === 0) return; clearTimeout(this.apT); this.apT = setTimeout(() => this.preview(this.ui.sel[this.state.look]), 60); }
  preview(k){ if (k === 'seek') { var to = (this.t + DUR*.3) % DUR; if (Math.abs(to - this.t) < DUR*.1) to = DUR*.2; this.startTrail(this.t, to); this.t = to; this.timeLabels(); return; }
    if (k === 'volS') { var from = this.vol, to2 = from > .5 ? from - .4 : from + .4; this.trigger('volS'); this.volSweep = {from:from, to:to2, t:0}; return; }
    this.lastKey = k; this.trigger(k); }
  say(msg){ this.toast = msg; clearTimeout(this.toastT); this.toastT = setTimeout(() => { this.toast = ''; this.setState({rev: this.state.rev + 1}); }, 2600); this.setState({rev: this.state.rev + 1}); }
  resetBtns(){ this.parts = []; this.trail = null; this.queue = []; KEYS.forEach((k) => { this.btn[k] = this.fresh(); }); }
  /* ---------- studio: actions ---------- */
  act(a, v, el){ var th = this.state.look, o = this.opts[th], sel = this.ui.sel[th], c = o.ctl[sel];
    if (a === 'theme') { if (v !== th) { this.resetBtns(); this.state.look = v; this.save(); } return; }
    if (a === 'layout') { if (v !== this.ui.layout) { this.resetBtns(); this.kx = null; this.ui.layout = v; var lk = LAYKEYS[v]; ['gr','dd','im'].forEach((t) => { if (lk.indexOf(this.ui.sel[t]) < 0) this.ui.sel[t] = 'play'; }); this.save(); if (this.ui.focus) setTimeout(() => { this.measure(); this.setState({rev:(this.state.rev || 0) + 1}); }, 80); } return; }
    if (a === 'seq') { if (this.seqOn) { this.seqOn = false; clearTimeout(this.seqT); this.save(); return; } this.seqOn = true; var list = LAYKEYS[this.ui.layout].slice(), i = 0;
      var go = () => { if (!this.seqOn) return; var k = list[i]; this.ui.sel[this.state.look] = k; this.preview(k); this.setState({rev: this.state.rev + 1}); i++; if (i < list.length) this.seqT = setTimeout(go, 1500); else { this.seqOn = false; this.seqT = setTimeout(() => this.setState({rev: this.state.rev + 1}), 1500); } }; go(); this.save(true); return; }
    if (a === 'backdrop') { this.ui.backdrop = v; this.save(); return; }
    if (a === 'reduce') { this.ui.reduce = this.ui.reduce ? 0 : 1; this.resetBtns(); this.save(); return; }
    if (a === 'focus') { this.ui.focus = this.ui.focus ? 0 : 1; this.save(); return; }
    if (a === 'replay' || a === 'preview') { this.preview(sel); return; }
    if (a === 'auto') { this.ui.auto = this.ui.auto ? 0 : 1; this.save(); return; }
    if (a === 'preset') { var pr = PRESETS[th][+v]; if (!pr) return; Object.assign(o, clone(pr.set)); this.ui.preset[th] = +v; this.save(); return; }
    if (a === 'swatch') { o.sw = +v; o.cust = 0; this.save(); return; }
    if (a === 'lac' || a === 'trim') { var Lt = a === 'lac' ? LAC : TRIM; if (!Lt[+v]) return; this.opts.im[a] = Lt[+v][1]; this.ui.preset.im = -1; this.save(); return; }
    if (a === 'opt') { var kv = v.split(':'); if (kv[1] === 't') o[kv[0]] = o[kv[0]] ? 0 : 1; else o[kv[0]] = +kv[1]; this.ui.preset[th] = -1; this.save(); return; }
    if (a === 'sel') { this.ui.sel[th] = v; this.save(); if (this.ui.auto) this.preview(v); return; }
    if (a === 'fx') { c.fx = +v; this.save(); this.autoPrev('fx'); return; }
    if (a === 'cset') { var kv = v.split(':'); if (kv[1] === 't') c[kv[0]] = c[kv[0]] ? 0 : 1; else c[kv[0]] = +kv[1]; this.save(); this.autoPrev('c'); return; }
    if (a === 'ctlCol') { c.colOn = +v; this.save(); this.autoPrev('c'); return; }
    if (a === 'copy') { this.clip = {fam: sel === 'seek' ? 'seek' : sel === 'volS' ? 'volS' : 'btn', data: clone(c)}; this.say('Copied ' + NAMES[sel] + ' (' + fxOf(th, sel, c.fx).name + ').'); return; }
    if (a === 'paste') { if (!this.clip) return; o.ctl[sel] = this.merge(th, sel, this.clip); this.save(); this.say('Pasted onto ' + NAMES[sel] + '.'); this.autoPrev('c'); return; }
    if (a === 'applyAll') { var src = {fam: sel === 'seek' ? 'seek' : sel === 'volS' ? 'volS' : 'btn', data: clone(c)}, n = 0; KEYS.forEach((k) => { if (k === sel || k === 'seek' || k === 'volS') return; o.ctl[k] = this.merge(th, k, src); n++; }); this.save(); this.say('Applied ' + NAMES[sel] + '\u2019s settings to ' + n + ' buttons.'); return; }
    if (a === 'resetCtl') { o.ctl[sel] = ctlDef(th, sel); this.save(); this.say(NAMES[sel] + ' reset.'); return; }
    if (a === 'shuffle') { KEYS.forEach((k) => { var L = fxList(th, k); o.ctl[k].fx = L[Math.floor(Math.random()*L.length)].id; }); this.save(); this.say('Effects shuffled. Press Play sequence to see them all.'); return; }
    if (a === 'signature') { KEYS.forEach((k) => { o.ctl[k].fx = SIG[th][k]; }); this.save(); this.say('Signature effects restored.'); return; }
    if (a === 'resetAll') { this.opts[th] = this.defTheme(th); this.ui.preset[th] = 0; this.save(); this.say('Theme reset to defaults.'); return; }
    if (a === 'favSave') { var inp = document.querySelector('[data-favname]'), nm = (inp && inp.value.trim()) || ((th === 'gr' ? 'Ghost Rider look ' : th === 'im' ? 'Iron Man look ' : 'Doom look ') + (this.ui.favs.length + 1)); this.ui.favs.unshift({name: nm.slice(0, 28), th: th, data: clone(o)}); this.ui.favs = this.ui.favs.slice(0, 12); if (inp) inp.value = ''; this.save(); this.say('Saved \u201c' + nm + '\u201d.'); return; }
    if (a === 'favLoad') { var fv = this.ui.favs[+v]; if (!fv) return; this.resetBtns(); this.state.look = fv.th; this.opts[fv.th] = this.cleanTheme(fv.th, fv.data); this.save(); this.say('Loaded \u201c' + fv.name + '\u201d.'); return; }
    if (a === 'favDel') { this.ui.favs.splice(+v, 1); this.save(); return; }
    if (a === 'export') { this.ioText = this.exportText(); this.say('Settings for all three themes are in the box below.'); setTimeout(() => { var ta = document.querySelector('[data-io]'); if (ta) { ta.value = this.ioText; ta.focus(); ta.select(); } }, 30); return; }
    if (a === 'download') { try { var blob = new Blob([this.exportText()], {type:'application/json'}), url = URL.createObjectURL(blob), aa = document.createElement('a'); aa.href = url; aa.download = 'isa-character-studio.json'; document.body.appendChild(aa); aa.click(); aa.remove(); setTimeout(() => URL.revokeObjectURL(url), 2000); this.say('Saved isa-character-studio.json.'); } catch (x) { this.say('This browser blocked the download; use Export JSON.'); } return; }
    if (a === 'import') { var ta2 = document.querySelector('[data-io]'); if (ta2) this.ioText = ta2.value; this.importText(this.ioText || ''); return; } }
  merge(th, k, src){ var d = ctlDef(th, k), s = src.data; Object.keys(d).forEach((key) => { if (key !== 'fx' && key !== 'sp' && s[key] !== undefined) d[key] = s[key]; }); d.sp = clone(s.sp || {});
    var fam = k === 'seek' ? 'seek' : k === 'volS' ? 'volS' : 'btn'; d.fx = fam === src.fam && fxList(th, k).some((f) => f.id === s.fx) ? s.fx : this.opts[th].ctl[k].fx; return d; }
  exportText(){ return JSON.stringify({app:'ISA character studio', version:8, theme:this.state.look, layout:this.ui.layout, opts:this.opts}, null, 1); }
  importText(txt){ var j; try { j = JSON.parse(txt); } catch (e) { this.say('That is not valid JSON.'); return; } if (!j || typeof j !== 'object') { this.say('Nothing to import.'); return; }
    var src = j.opts || j; if (!src.gr && !src.dd && !src.im) { this.say('No Ghost Rider, Doom or Iron Man settings found in that JSON.'); return; }
    if (src.gr) this.opts.gr = this.cleanTheme('gr', src.gr); if (src.dd) this.opts.dd = this.cleanTheme('dd', src.dd); if (src.im) this.opts.im = this.cleanTheme('im', src.im);
    if (LAYOUTS.some((l) => l.id === j.layout)) this.ui.layout = j.layout; if (j.theme === 'gr' || j.theme === 'dd' || j.theme === 'im') this.state.look = j.theme; this.resetBtns(); this.save(); this.say('Imported settings.'); }

  /* ---------- template values ---------- */
  row(id, wide){ var d = this.slDef(id); if (!d) return null; var v = d.get(); return {cls:'it sl' + (wide ? ' w' : ''), a:'', v:'', sl:id, ti:'0', role:'slider', name:d.name, txt:this.slTxt(d, v, id), pct:((v - d.min)/(d.max - d.min)*100).toFixed(1)}; }
  item(cls, name, a, v, txt){ return {cls:'it ' + cls, a:a || '', v:v || '', sl:'', ti: a ? '0' : '-1', role: a ? 'button' : 'presentation', name:name, txt:txt || '', pct:'0'}; }
  segs(list, cur, a, key){ return list.map((n, i) => this.item('so' + (i === 0 ? ' f' : '') + (i === list.length - 1 ? ' l' : '') + (cur === i ? ' on' : ''), n, a, key + ':' + i)); }
  /* which dials are offered for this effect on this control. A dial is shown only if its min vs max is obvious in a still frame
     (checked by tools/dials.py on plate, flush cell, ring and disc). HIDE: never; PLATE_ONLY: plates only; RING_ONLY: hidden on rings (name kept); DISC_HIDE: hidden on the play disc. */
  dialsShown(th, sel, f){
    var fam = sel === 'seek' ? 'seek' : sel === 'volS' ? 'volS' : 'btn', uses = ' ' + f.uses + ' ', gq = fam === 'btn' ? this.geo(sel) : null, plate = !gq || (gq.kind === 0 && !gq.flush);
    var id = (fam === 'seek' ? 'T' : fam === 'volS' ? 'V' : '') + f.id;
    var HIDE = {'gr:1:sparks':1, 'dd:22:sparks':1, 'dd:25:smoke':1, 'dd:26:smoke':1, 'dd:26:1':1, 'dd:2:smoke':1, 'gr:12:0':1, 'gr:T32:glow':1, 'gr:17:glow':1, 'gr:18:glow':1, 'dd:25:glow':1,
      'dd:27:1':1, 'gr:13:1':1, 'gr:V42:0':1, 'dd:T0:glow':1, 'dd:T0:reach':1, 'gr:T30:sparks':1, 'dd:22:smoke':1, 'dd:T33:reach':1, 'dd:2:0':1, 'dd:22:rspin':1, 'dd:T34:glow':1};
    var PLATE_ONLY = {'gr:0:0':1, 'gr:12:0':1, 'dd:4:1':1, 'dd:4:reach':1, 'gr:0:reach':1, 'gr:0:1':1, 'gr:2:0':1, 'gr:12:1':1,
      'dd:20:1':1, 'dd:23:0':1, 'dd:24:glow':1, 'dd:26:0':1, 'dd:26:glow':1, 'dd:2:0':1, 'dd:4:glow':1, 'dd:4:smoke':1, 'gr:13:glow':1, 'gr:6:glow':1, 'gr:10:0':1, 'dd:1:0':1, 'dd:2:reach':1, 'gr:16:1':1, 'gr:11:1':1},
      RING_ONLY = {'gr:0:glow':1, 'dd:0:dur':1, 'dd:0:0':1, 'dd:0:1':1, 'dd:0:glow':1, 'gr:11:1':1, 'gr:16:1':1, 'gr:4:0':1}, DISC_HIDE = {'dd:0:0':1, 'dd:0:1':1, 'gr:1:rspin':1, 'gr:10:rspin':1, 'gr:13:rspin':1, 'gr:15:rspin':1, 'gr:12:rspin':1, 'dd:27:glow':1, 'dd:2:rheat':1, 'dd:20:rheat':1, 'gr:4:0':1, 'gr:6:0':1, 'gr:15:0':1};
    /* AUTO: generated by tools/autohide16.py from the round-16 sweep (H everywhere, P plates only, R hidden on rings, D hidden on the play disc) */
    var AUTO = {"dd:22:rheat":"D","gr:1:0":"P","dd:0:1":"H","dd:0:glow":"D","dd:0:rheat":"D","dd:1:1":"P","dd:1:rheat":"D","dd:1:rspin":"D","dd:20:1":"H","dd:20:reach":"P","dd:20:rspin":"D","dd:21:0":"H","dd:21:1":"H","dd:21:rheat":"D","dd:22:0":"R","dd:22:1":"R","dd:23:0":"H","dd:23:rheat":"D","dd:24:0":"R","dd:24:glow":"H","dd:24:reach":"P","dd:24:rheat":"D","dd:25:1":"R","dd:25:rheat":"D","dd:26:dur":"R","dd:26:rheat":"D","dd:26:rspin":"D","dd:27:0":"RD","dd:27:glow":"H","dd:27:rheat":"D","dd:27:rspin":"D","dd:2:1":"P","dd:2:glow":"P","dd:2:reach":"H","dd:2:rspin":"D","dd:4:0":"H","dd:4:1":"H","dd:4:rheat":"D","dd:4:rspin":"D","gr:0:0":"H","gr:0:dur":"R","gr:0:glow":"P","gr:10:rheat":"D","gr:12:glow":"H","gr:13:0":"R","gr:13:dur":"R","gr:13:glow":"H","gr:13:rheat":"D","gr:14:0":"D","gr:15:0":"P","gr:15:sparks":"R","gr:16:0":"P","gr:16:1":"H","gr:17:1":"R","gr:18:reach":"P","gr:1:1":"R","gr:1:glow":"P","gr:1:rheat":"D","gr:2:1":"D","gr:4:0":"P","gr:4:1":"P","gr:4:dur":"D","gr:4:glow":"P","gr:6:0":"H","gr:6:1":"P","gr:6:dur":"P","gr:T0:glow":"H","gr:T31:0":"H","gr:T31:glow":"H","gr:T31:reach":"H","gr:T32:0":"H","gr:T32:reach":"H","dd:21:glow":"D","dd:T35:glow":"H","dd:T33:glow":"H","gr:11:glow":"H","gr:6:glow":"H","gr:T30:glow":"H","gr:2:glow":"H","gr:V41:glow":"H","gr:V42:glow":"H","dd:23:glow":"P","dd:26:glow":"H","im:52:0":"D","im:52:1":"RD","im:52:glow":"P","im:61:0":"P","im:61:1":"RD","im:61:glow":"H","im:61:reach":"P","im:T72:0":"H","im:T72:reach":"H","im:50:0":"P","im:50:glow":"D","im:50:rspin":"D","im:63:rspin":"D","im:55:0":"RD","im:55:1":"RD","im:55:glow":"P","im:56:glow":"H","im:57:0":"D","im:57:1":"P","im:57:glow":"P","im:57:reach":"P","im:57:sparks":"H","im:57:str":"R","im:V82:0":"H","im:53:0":"R","im:54:0":"P","im:54:1":"D","im:54:dur":"R","im:54:glow":"P","im:54:rspin":"D","im:59:1":"H","im:59:glow":"P","im:60:1":"P","im:60:glow":"H","im:62:0":"D","im:62:glow":"H","im:62:str":"P","im:53:rspin":"D","im:59:rspin":"D"}, au = (k, c) => (AUTO[k] || '').indexOf(c) >= 0;
    var ok = (n) => { var k = th + ':' + id + ':' + n; return !HIDE[k] && !au(k, 'H') && (plate || !au(k, 'P')) && !(gq && gq.kind === 1 && au(k, 'R')) && !(gq && gq.kind === 2 && au(k, 'D')) && (plate || !PLATE_ONLY[k]) && !(gq && gq.kind === 1 && RING_ONLY[k]) && !(gq && gq.kind === 2 && (DISC_HIDE[k] || (gq.R < 32 && th === 'gr' && n === 'rspin'))); };
    var out = []; if (ok('dur')) out.push('dur'); if (ok('glow')) out.push('glow');
    if (((uses.indexOf(' reach ') >= 0) || (fam === 'seek' && f.id !== 34)) && ok('reach')) out.push('reach');
    ['sparks', 'smoke'].forEach((n) => { if (uses.indexOf(' ' + n + ' ') >= 0 && ok(n)) out.push(n); });
    f.sp.forEach((x, j) => { if (ok(j)) out.push(j); }); if (sel === 'play') ['rspin', 'rheat'].forEach((n) => { if (ok(n)) out.push(n); }); return out; }
  renderVals(){ var th = this.state.look, G = th === 'gr', IM = th === 'im', ui = this.ui, o = this.opts[th], sel = ui.sel[th], c = o.ctl[sel], f = fxOf(th, sel, c.fx), lay = ui.layout, lk = LAYKEYS[lay], uses = ' ' + f.uses + ' ', fam = sel === 'seek' ? 'seek' : sel === 'volS' ? 'volS' : 'btn';
    var R = []; R.push(this.item('gh', 'Timing', '', '', (f.win*c.dur).toFixed(2) + ' s')); if (this.dialsShown(th, sel, f).indexOf('dur') >= 0) R.push(this.row('c:dur')); R.push(this.row('c:delay'));
    if (fam === 'btn') { R.push(this.row('c:echo')); var eg = this.row('c:gap'); if (c.echo < .5) eg.cls += ' off'; R.push(eg); }
    R.push(this.item('lbl', 'Motion curve')); R.push.apply(R, this.segs(CURVES, c.curve, 'cset', 'curve'));
        /* dials that cannot show on a small flush cell or ring (the 8 px margin caps them) are offered only on plates */
    var DV = this.dialsShown(th, sel, f), has = (n) => DV.indexOf(n) >= 0;
    R.push(this.item('gh', 'Look')); R.push(this.row('c:str')); if (has('glow')) R.push(this.row('c:glow')); if (has('reach')) R.push(this.row('c:reach'));
    if (has('sparks')) R.push(this.row('c:sparks')); if (has('smoke')) R.push(this.row('c:smoke'));
    if (uses.indexOf(' mirror ') >= 0) R.push(this.item('tg' + (c.mirror ? ' on' : ''), 'Mirror direction', 'cset', 'mirror:t'));
    var spv2 = f.sp.map((x, j) => j).filter((j) => has(j));
    if (spv2.length) { R.push(this.item('gh', f.name, '', '', 'this effect only')); spv2.forEach((j) => R.push(this.row('s:' + j))); }
    if (sel === 'play' && IM) { R.push(this.item('gh', 'Arc reactor', '', '', 'every effect')); var rsI = this.row('c:rspin'); rsI.name = 'Spin-up'; if (has('rspin')) R.push(rsI); var rhI = this.row('c:rheat'); rhI.name = 'Core output'; if (has('rheat')) R.push(rhI);
      R.push(this.item('note', 'Spin-up sets how hard the coils chase round when you press. Core output sets how bright the reactor burns; it powers down to a low hum on pause.')); }
    else if (sel === 'play') { R.push(this.item('gh', 'Play button', '', '', 'every effect')); if (has('rspin')) R.push(this.row('c:rspin')); var rh = this.row('c:rheat'); rh.name = G ? 'Rotor heat' : 'Rune ring glow'; if (has('rheat')) R.push(rh);
      var nt = [], hn = G ? 'rotor heat' : 'rune ring glow'; if (has('rspin')) nt.push('Rotor spin sets how far the ' + (G ? 'disc' : 'rune ring') + ' turns when pressed.'); if (has('rheat')) nt.push(G ? 'Rotor heat sets how hot its rim glows while you hover and press.' : 'Rune ring glow sets how bright its glyphs light.');
      var miss = [has('rspin') ? '' : 'rotor spin', has('rheat') ? '' : hn].filter((x) => x); if (miss.length) nt.push(miss.join(' and ').replace(/^./, (m) => m.toUpperCase()) + (miss.length > 1 ? ' are' : ' is') + ' not offered with this effect: it would not show.'); R.push(this.item('note', nt.join(' '))); }
    R.push(this.item('gh', 'At rest')); R.push(this.item('tg' + (c.idle ? ' on' : ''), sel === 'seek' ? 'Idle fire on the bar' : sel === 'volS' ? 'Idle glow' : (G ? 'Idle embers and smoke' : IM ? 'Idle seam glow' : 'Idle smoke and motes'), 'cset', 'idle:t')); var il = this.row('c:idleL'); if (!c.idle) il.cls += ' off'; R.push(il);
    if (!o.idle) R.push(this.item('note', 'Ambient effects are switched off for the whole theme (Look card), so idle settings have no effect.'));
    var A = []; if (IM) { A.push(this.item('gh', 'Reactor and light')); GSL.im.forEach((g, i) => { if (i === 4) A.push(this.item('gh', 'Armour')); var rw = this.row('g:' + g[0]); if (!o.idle && ['amb','glint'].indexOf(g[0]) >= 0) rw.cls += ' off'; A.push(rw); }); }
    else { A.push(this.item('gh', G ? 'Fire' : 'Smoke')); GSL[th].forEach((g, i) => { if (i === (G ? 5 : 5)) A.push(this.item('gh', G ? 'Embers, smoke and air' : 'Motes and runes')); var rw = this.row('g:' + g[0]); if (!o.idle && ['idleI','amount','embers','motes','wisps','black','plume'].indexOf(g[0]) >= 0) rw.cls += ' off'; A.push(rw); }); }
    var B = [];
    if (G) { B.push(this.item('lbl', 'Flame style')); B.push.apply(B, ['Hellfire','Smoulder','Embers'].map((n, i, L) => { var val = [0, 1, 3][i]; return this.item('so' + (i === 0 ? ' f' : '') + (i === L.length - 1 ? ' l' : '') + (og(o.style) === val ? ' on' : ''), n, 'opt', 'style:' + val); }));
      B.push(this.item('lbl', 'Bar burns')); B.push.apply(B, this.segs(['Played part', 'Behind wheel'], o.region ? 1 : 0, 'opt', 'region'));
      B.push(this.item('lbl', 'Timeline knob')); B.push.apply(B, ['Wheel', 'Ember'].map((n, i) => this.item('so' + (i === 0 ? ' f' : ' l') + ((o.knob ? 1 : 0) === i ? ' on' : ''), n, 'opt', 'knob:' + i)));
      B.push(this.item('tg w' + (o.idle ? ' on' : ''), 'Ambient fire and smoke at rest', 'opt', 'idle:t')); }
    else if (IM) { B.push(this.item('lbl', 'Timeline knob')); B.push.apply(B, this.segs(['Repulsor', 'Reactor'], o.knob ? 1 : 0, 'opt', 'knob'));
      B.push(this.item('lbl', 'Bar charge')); B.push.apply(B, this.segs(['Played part', 'Behind knob'], o.region ? 1 : 0, 'opt', 'region'));
      B.push(this.item('tg w' + (o.idle ? ' on' : ''), 'Breathing seams and glints at rest', 'opt', 'idle:t')); }
    else { B.push(this.item('lbl', 'Smoke colour')); B.push.apply(B, this.segs(['Green', 'Green + black', 'Black core'], o.mix, 'opt', 'mix'));
      B.push(this.item('tg w' + (o.surge ? ' on' : ''), 'Smoke surges when a control is pressed', 'opt', 'surge:t')); B.push(this.item('tg w' + (o.idle ? ' on' : ''), 'Ambient smoke at rest', 'opt', 'idle:t')); }
    function og(v){ return v === 2 ? 0 : v; }
    var lt = {pill:'m-pill', info:'m-info', panel:'m-panel', capsules:'m-caps'}, order = ['play','seek','volS'].concat(lk.filter((k) => ['play','seek','volS'].indexOf(k) < 0));
    var pi = ui.preset[th], swn = o.cust ? 'Custom ' + o.cc : (SWATCH[th][o.sw] || SWATCH[th][0])[0], hp = this.ptr && this.hov;
    var foc = '', wst = '', fg = this.geo(sel); if (ui.focus && fg) { var xs = Object.keys(this.rects).filter((kk) => kk !== 'seek').map((kk) => this.rects[kk]), x0 = Math.min.apply(null, xs.map((q) => q.x)), x1 = Math.max.apply(null, xs.map((q) => q.x + q.w)), W = this.W || 1360, H = this.H || 600, s = Math.max(1, Math.min(1.9, (W - 48)/Math.max(1, x1 - x0)));
      var tx = W/2 - fg.cx*s; tx = Math.min(24 - x0*s, Math.max(W - 24 - x1*s, tx)); if (x1*s - x0*s <= W - 48) tx = W/2 - (x0 + x1)/2*s; var ty = Math.max(H - (fg.cy + 70)*s, Math.min(H*.6 - fg.cy*s, 0));
      foc = 'transform:translate(' + tx.toFixed(1) + 'px,' + ty.toFixed(1) + 'px) scale(' + s.toFixed(3) + ');transform-origin:0 0'; wst = '-webkit-mask-image:linear-gradient(90deg,transparent 0,#000 64px,#000 calc(100% - 64px),transparent 100%);mask-image:linear-gradient(90deg,transparent 0,#000 64px,#000 calc(100% - 64px),transparent 100%)'; }
    return {
      rootClass: 't-' + th + (IM && (function(c){ return .3*c[0] + .55*c[1] + .15*c[2]; })(hex2rgb(o.lac)) > .75 ? ' im-lt' : ''), stageRef: this.stageRef, stageClass: 'stage ' + (this.state.playing ? 'st-playing' : 'st-paused') + (this.gl === null && this.glc ? ' fallback' : ''), stageStyle: foc, wrapStyle: wst, ioText: this.ioText || '', studioStyle: '',
      themes: LOOKS.map((l) => ({cls:'sgo' + (l.id === th ? ' on' : ''), v:l.id, dot:l.dot, name:l.name})),
      layTabs: LAYOUTS.map((l) => ({cls:'sgo' + (l.id === lay ? ' on' : ''), v:l.id, name:l.name})), seqLabel: this.seqOn ? 'Stop sequence' : 'Play sequence',
      layPill: lay === 'pill' ? '' : 'display:none', layInfo: lay === 'info' ? '' : 'display:none', layPanel: lay === 'panel' ? '' : 'display:none', layCaps: lay === 'capsules' ? '' : 'display:none',
      now: this.fmt(this.t), left: '-' + this.fmt(DUR - this.t), seekPct: String(Math.round(this.t/DUR*100)), volPct: String(Math.round(this.vol*100)), fillPressed: this.state.fillOn ? 'true' : 'false',
      hint: 'Click any control on the bar to fire its effect. Drag the timeline and the volume.',
      backdrops: BACKDROPS.map((b) => ({cls:'sgo' + (b[0] === ui.backdrop ? ' on' : ''), v:b[0], name:b[1]})), rmCls: 'mini' + (ui.reduce ? ' on' : ''), focusCls: 'mini' + (ui.focus ? ' on' : ''),
      lookSub: G ? 'Hellfire, chains and ash' : IM ? 'Candy lacquer, gold and arc light' : 'Green sorcery and Latverian iron',
      finStyle: IM ? '' : 'display:none', finName: IM ? ((LAC.find((x) => x[1] === o.lac) || ['Custom ' + o.lac])[0] + ' · ' + (TRIM.find((x) => x[1] === o.trim) || ['custom trim'])[0].toLowerCase()) : '',
      lacSw: IM ? LAC.map((x, i) => ({cls:'sw2' + (o.lac === x[1] ? ' on' : ''), style:'background:radial-gradient(circle at 35% 28%,#fff 0,' + x[1] + ' 40%,#000 135%)', v:String(i), name:x[0]})) : [],
      trimSw: IM ? TRIM.map((x, i) => ({cls:'sw2' + (o.trim === x[1] ? ' on' : ''), style:'background:linear-gradient(135deg,#fff 0,' + x[1] + ' 35%,#000 140%)', v:String(i), name:x[0]})) : [],
      lacCls: 'cin' + (IM && !LAC.some((x) => x[1] === o.lac) ? ' on' : ''), lacHex: IM ? o.lac : '#8e1418', trimCls: 'cin' + (IM && !TRIM.some((x) => x[1] === o.trim) ? ' on' : ''), trimHex: IM ? o.trim : '#c9a14a', layName: LAYOUTS.find((l) => l.id === lay).name,
      layTiles: LAYOUTS.map((l) => ({cls:'lt ' + lt[l.id] + (l.id === lay ? ' on' : ''), v:l.id, name:l.name})),
      presets: PRESETS[th].map((p, i) => ({cls:'pt' + (i === pi ? ' on' : ''), v:String(i), thumb:'background:' + p.thumb, name:p.name, sub:p.sub})), presetName: pi >= 0 && PRESETS[th][pi] ? PRESETS[th][pi].name : 'Custom',
      colTitle: G ? 'Fire colour' : 'Energy colour', colName: swn,
      swatches: SWATCH[th].map((s, i) => ({cls:'sw2' + (!o.cust && o.sw === i ? ' on' : ''), style:'background:radial-gradient(circle at 35% 30%,#fff 0,' + s[1] + ' 45%,#000 130%)', v:String(i), name:s[0]})),
      custCls: 'cin' + (o.cust ? ' on' : ''), custHex: o.cc, barTitle: G ? 'Timeline fire' : IM ? 'Reactor and timeline' : 'Smoke and surge', barRows: B,
      ambSub: 'Theme-wide, always on', ambRows: A,
      assign: order.map((k) => { var af = fxOf(th, k, o.ctl[k].fx), im = THUMBS[th + ':' + (k === 'seek' || k === 'volS' ? k : 'isa') + ':' + af.id]; return {cls:'ar' + (k === sel ? ' on' : ''), v:k, name:NAMES[k], fx:af.name, chip:'chp ' + (im ? 'img' : af.chip), bg: im ? 'background-image:url(' + im + ')' : ''}; }),
      favCount: ui.favs.length ? ui.favs.length + ' saved' : 'none yet', favs: ui.favs.map((fv, i) => ({v:String(i), name:fv.name, sub: fv.th === 'gr' ? 'Ghost Rider' : fv.th === 'im' ? 'Iron Man' : 'Doom'})), toast: this.toast,
      ctlSub: LAYOUTS.find((l) => l.id === lay).name + ' \u00b7 ' + order.length + ' controls', chips: order.map((k) => ({cls:'cp' + (k === sel ? ' on' : ''), v:k, name:NAMES[k]})),
      selName: NAMES[sel], selFx: f.name, autoCls: 'hbtn' + (ui.auto ? ' on' : ''), pasteCls: 'mini' + (this.clip ? '' : ' off'),
      gallery: fxList(th, sel).map((x) => { var tk = th + ':' + (sel === 'seek' || sel === 'volS' ? sel : 'isa') + ':' + x.id, im = THUMBS[tk]; return {cls:'fx' + (x.id === c.fx ? ' on' : ''), v:String(x.id), chip:'chp ' + (im ? 'img' : x.chip), bg: im ? 'background-image:url(' + im + ')' : '', name:x.name, desc:x.desc}; }), fxDesc: f.desc,
      dials: R.filter(Boolean), ctlThemeCls: 'mini' + (c.colOn ? '' : ' on'), ctlOwnCls: 'mini' + (c.colOn ? ' on' : ''), ctlHex: c.col };
  }
}
