/* ---------- Iron Man (im): the press particles, the drawn HUD effects and the shader uniforms. The armour itself is in im.glsl. ---------- */
Object.assign(Component.prototype, {
  /* particles for a press. Times are effect time (scaled by Duration through o.ts). */
  imFire(k, s, g, c, f, p, r, P){ var act = f.id, cx = g.cx, cy = g.cy, circ = g.circ, sp = c.sparks*Math.min(1.6, c.str), sm = c.smoke*Math.min(1.6, c.str), rc = c.reach, N = (n) => Math.round(n*sp), M = (n) => Math.round(n*sm);
    var ix = circ ? cx : r.x + s.ix, iy = circ ? cy : cy, mg = g.kind === 0 && !g.flush ? 12 : 8;
    if (k === 'play') this.imSurge = this.state.playing ? Math.min(1.6, c.str) : 0;
    var spark = (x, y, vx, vy, del, life) => P({g:9, x:x, y:y, vx:vx, vy:vy, T:rnd(.8, 1), age:-del, life:life || rnd(.12, .24), s:.5 + Math.pow(Math.random(), 2)*.6, l:rnd(.02, .035)});
    if (act === 57) { var n = Math.round(this.spv(k, 0)), cvv = this.spv(k, 1), side = s.side || 1;
      for (var i = 0; i < n; i++) { var u = n > 1 ? i/(n - 1) : .5, up = i % 2 ? -1 : 1, sx, sy, a, v, life;
        if (circ) { var R0 = g.R*.86, a0 = -Math.PI/2 + i*2*Math.PI/Math.max(n, 1); sx = cx + Math.cos(a0)*R0; sy = cy + Math.sin(a0)*R0; a = a0 + side*Math.PI/2; v = R0*(4.2 + 2*rc); life = .4; }
        else { var bh = g.kind === 0 && !g.flush ? Math.max(5, r.h/2 - 13.2) : Math.max(3.6, Math.min(6, r.h/2 - 1.7 - (r.w > 50 ? 15.5 : 10))), yb = r.h/2 - (g.kind === 0 && !g.flush ? 2.2 : .9) - bh*.5; sx = side > 0 ? r.x + 5 : r.x + r.w - 5; sy = cy + up*yb; a = side > 0 ? 0 : Math.PI; v = (r.w - 16)/(.4*.84)*(.6 + .4*rc)*rnd(.95, 1.0)*(g.flush ? .8 : 1); life = .4; }
        P({g:8, x:sx, y:sy, vx:Math.cos(a)*v, vy:Math.sin(a)*v, cv:circ ? side*v/(g.R*.86) : side*up*(g.flush ? .06 : .25)*cvv, fl:g.flush ? 1 : 0, T:1, age:-(i*.055 + rnd(0, .02)), life:life, s:1, tr:[], n:N(8), big:circ || g.flush ? .75 : 1}); } }
  },
  imSpawn(dt){},
  /* missiles, energy sparks and vapour */
  imPart(c, o, ddt, u){ var col = this.pcol(o, true, .55), hi = this.pcol(o, true, 1.2), rgba = (q, a) => 'rgba(' + q.join(',') + ',' + Math.max(0, Math.min(1, a)) + ')';
    if (o.g === 8) { var pop = .84; if (u < pop) { var a = Math.atan2(o.vy, o.vx) + o.cv*ddt, v = Math.hypot(o.vx, o.vy); o.vx = Math.cos(a)*v; o.vy = Math.sin(a)*v; o.x += o.vx*ddt; o.y += o.vy*ddt; o.tr.push([o.x, o.y]); if (o.tr.length > 16) o.tr.shift(); }
      else if (!o.popped) { o.popped = 1; for (var i = 0; i < o.n; i++) { var aa = rnd(0, 6.3), vv = rnd(25, 60)*(o.fl ? .35 : 1); this.parts.push({g:9, x:o.x, y:o.y, vx:Math.cos(aa)*vv, vy:Math.sin(aa)*vv, T:1, age:0, life:rnd(.12, .26), s:.7, l:.02, ts:o.ts, k:o.k, pal:o.pal}); } }
      c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; var fade = u < pop ? 1 : 1 - (u - pop)/(1 - pop), L = o.tr.length;
      for (var i = 1; i < L; i++) { var w = i/L; c.strokeStyle = rgba(col, .8*w*w*fade); c.lineWidth = 3.4*o.big*w; c.beginPath(); c.moveTo(o.tr[i - 1][0], o.tr[i - 1][1]); c.lineTo(o.tr[i][0], o.tr[i][1]); c.stroke();
        c.strokeStyle = rgba(hi, w*w*fade); c.lineWidth = 1.1*o.big; c.stroke(); }
      if (u < pop) { var gq = c.createRadialGradient(o.x, o.y, 0, o.x, o.y, 4.6*o.big); gq.addColorStop(0, rgba(hi, 1)); gq.addColorStop(.3, rgba(hi, .8)); gq.addColorStop(.55, rgba(col, .55)); gq.addColorStop(1, rgba(col, 0)); c.fillStyle = gq; c.beginPath(); c.arc(o.x, o.y, 4.6*o.big, 0, 6.3); c.fill(); c.fillStyle = 'rgba(255,255,255,.95)'; c.beginPath(); c.arc(o.x, o.y, 1.25*o.big, 0, 6.3); c.fill(); }
      else { var fu = (u - pop)/(1 - pop), R = (1.5 + 3.2*Math.sqrt(fu))*o.big; c.strokeStyle = rgba(hi, .95*(1 - fu)); c.lineWidth = 1.2*o.big; c.beginPath(); c.arc(o.x, o.y, R, 0, 6.3); c.stroke(); R = R*1.15, gp = c.createRadialGradient(o.x, o.y, 0, o.x, o.y, R); gp.addColorStop(0, rgba(hi, (1 - fu))); gp.addColorStop(.4, rgba(col, .5*(1 - fu))); gp.addColorStop(1, rgba(col, 0)); c.fillStyle = gp; c.beginPath(); c.arc(o.x, o.y, R, 0, 6.3); c.fill(); }
      return; }
    if (o.g === 9) { o.vx *= Math.exp(-5*ddt); o.vy = o.vy*Math.exp(-5*ddt) + 60*ddt; o.x += o.vx*ddt; o.y += o.vy*ddt; o.T *= Math.exp(-ddt/.25); var al = Math.min(1, o.T*1.4)*Math.min(1, (1 - u)*3), l = o.l || .02, sc = this.pcol(o, true, o.T*1.1);
      c.globalCompositeOperation = 'lighter'; c.lineCap = 'round'; c.strokeStyle = rgba(sc, al*.25); c.lineWidth = o.s*2.6; c.beginPath(); c.moveTo(o.x, o.y); c.lineTo(o.x - o.vx*l, o.y - o.vy*l); c.stroke();
      c.strokeStyle = rgba(sc, al); c.lineWidth = o.s; c.stroke(); return; }
    if (o.g === 10) { o.vx += Math.sin(o.age*3 + o.ph)*8*ddt; o.vy *= Math.exp(-.8*ddt); o.x += o.vx*ddt; o.y += o.vy*ddt; o.s += 6*ddt; var a2 = Math.min(1, o.age/.2)*Math.pow(1 - u, 1.5)*.26;
      c.globalCompositeOperation = 'source-over'; var gv = c.createRadialGradient(o.x, o.y, 0, o.x, o.y, o.s); gv.addColorStop(0, 'rgba(206,214,224,' + a2 + ')'); gv.addColorStop(1, 'rgba(190,200,212,0)'); c.fillStyle = gv; c.beginPath(); c.arc(o.x, o.y, o.s, 0, 6.3); c.fill(); return; } },
  /* four corner brackets round a box or a circle, d px outside it, arm length L */
  imBrackets(c, x, y, w, h, circ, d, L, rot){ c.beginPath();
    if (circ) { var R = w/2 + d, cx = x + w/2, cy = y + h/2, sw = Math.min(.7, L/R); for (var i = 0; i < 4; i++) { var a = rot + Math.PI/4 + i*Math.PI/2; c.moveTo(cx + Math.cos(a - sw/2)*R, cy + Math.sin(a - sw/2)*R); c.arc(cx, cy, R, a - sw/2, a + sw/2); } return; }
    var x0 = x - d, y0 = y - d, x1 = x + w + d, y1 = y + h + d, lx = Math.min(L, (x1 - x0)*.3), ly = Math.min(L*.8, (y1 - y0)*.42);
    c.moveTo(x0, y0 + ly); c.lineTo(x0, y0); c.lineTo(x0 + lx, y0); c.moveTo(x1 - lx, y0); c.lineTo(x1, y0); c.lineTo(x1, y0 + ly);
    c.moveTo(x1, y1 - ly); c.lineTo(x1, y1); c.lineTo(x1 - lx, y1); c.moveTo(x0 + lx, y1); c.lineTo(x0, y1); c.lineTo(x0, y1 - ly); },
  imStroke(c, e, glow, pal){ var ac = pal ? (a) => 'rgba(' + bbP(.5, pal).join(',') + ',' + a + ')' : this.ac, hi = pal ? (a) => 'rgba(' + bbP(1.1, pal).join(',') + ',' + a + ')' : this.hiC;
    c.strokeStyle = ac(Math.min(1, .22*e*glow)); c.lineWidth = 3.2; c.stroke(); c.strokeStyle = hi(Math.min(1, .95*e)); c.lineWidth = 1; c.stroke(); },
  /* target lock brackets are drawn in the armour shader (raised clamps); nothing on the front canvas */
  imFront(c, red, T){},
  imStep(dt, red){ var o = this.opts.im, ps = this.btn.play; this.imPow = red ? (this.state.playing ? 1 : 0) : approach(this.imPow, this.state.playing ? 1 : 0, Math.max(dt, 1e-4), .45, .16);
    this.imChase += dt*(.6 + 1.6*this.imPow)*o.pulse + dt*(ps ? ps.spinV : 0)*.5; this.imSurge *= Math.exp(-dt/.45); },
  /* uniforms for the armour shader (gm = 2) */
  renderIM(T){ var o = this.opts.im, pal = this.themePal('im'); this.palG = pal; this.palP = pal;
    var gl = this.gl; if (!gl) { if (this.vctx && this.filmC) { this.vctx.setTransform(1,0,0,1,0,0); this.vctx.drawImage(this.filmC, 0, 0, this.vis.width, this.vis.height); } return; }
    var U = this.ua, r = this.rects, red = this.reduced(), dt = this.imLastT == null ? 0 : Math.max(0, Math.min(.05, T - this.imLastT)); this.imLastT = T;
        ['bR','bA','bB','bC','bD','bE','bF','bG','bH','bI'].forEach((n) => U[n].fill(0));
    KEYS.forEach((k, i) => { var q = r[k], s = this.btn[k], c = this.ctl(k); if (!q) return; var kind = this.kinds[k] || 0, ix = i*4, lev = o.idle && c.idle ? c.idleL*o.amb : 0;
      U.bR.set([q.x, q.y, q.w, q.h], ix); U.bA.set([kind === 2 || kind === 1 ? q.w/2 : (q.rad || 11), s.h, kind === 2 ? Math.min(3, s.spinV/11) : 0, lev], ix); U.bB.set([s.ix, s.iy, 0, kind], ix);
      U.bC.set([s.press, this.imChase, k === 'play' ? c.rheat : 1, s.on], ix); if (q.lb) U.bF.set(q.lb, ix);
      if (k === 'volS') U.bD.set([this.muted ? 0 : this.vol, 0, this.volDrag, 0], ix);
      U.bE.set([s.aT >= 0 ? s.act : (k === 'volS' ? c.fx : 0), s.aT >= 0 ? s.aT : -1, s.side, s.lit], ix);
      var f = fxOf('im', k, c.fx), sp = [0, 1, 2].map((j) => f.sp[j] ? this.spv(k, j) : 1);
      U.bG.set([c.str, c.reach, c.glow, c.smoke], ix); U.bH.set([sp[0], sp[1], sp[2], lev], ix);
      if (c.colOn) { var pc = palOf(c.col); U.bI.set([pc.e[0], pc.e[1], pc.e[2], 1], ix); } });
    U.cR.fill(0); U.cP.fill(0);
    this.conts.forEach((ct, j) => { var lit = 0; KEYS.forEach((k) => { var q = r[k], s = this.btn[k]; if (!q || q.x < ct.x - 2 || q.x + q.w > ct.x + ct.w + 2 || q.y < ct.y - 2 || q.y + q.h > ct.y + ct.h + 2) return; lit = Math.max(lit, s.h*.3, s.lit*.6); });
      U.cR.set([ct.x, ct.y, ct.w, ct.h], j*4); U.cP.set([ct.rad, 0, lit, o.idle ? o.amb : 0], j*4); });
    var sr = r.seek || {x:0, y:0, w:0, h:0}, sy = sr.y + sr.h/2, kx = this.kx == null ? sr.x : this.kx, tr = this.trail, cs = this.ctl('seek'), sb = this.btn.seek, u = this.u;
    gl.viewport(0, 0, this.glc.width, this.glc.height);
    gl.uniform2f(u.res, this.W, this.H); gl.uniform1f(u.k, this.glc.width/this.W); gl.uniform1f(u.tm, T % 600); gl.uniform1f(u.gm, 2); gl.uniform1f(u.rm, red ? 1 : 0);
    ['bR','bA','bB','bC','bD','bE','bF','bG','bH','bI','cR','cP'].forEach((n) => gl.uniform4fv(u[n], U[n]));
    gl.uniform4f(u.sk, sr.x, sy, sr.w, kx); gl.uniform4f(u.kn, kx, this.vel, this.seekH, this.rot);
    gl.uniform4f(u.tr, tr ? tr.vx0 : 0, tr ? tr.x1 : 0, tr ? (red ? tr.t + .5 : tr.t) : 0, tr ? 1 : 0);
    var p = this.ptr; gl.uniform4f(u.ptr, p ? p.x : -999, p ? p.y : -999, red ? 0 : (this.dgI || 0)*(this.dgDir || 1), p ? 1 : 0);
    var L = hex2rgb(o.lac), Tm = hex2rgb(o.trim);
    gl.uniform4f(u.o1, L[0], L[1], L[2], o.gloss); gl.uniform4f(u.o2, Tm[0], Tm[1], Tm[2], o.wear);
    gl.uniform4f(u.o3, o.out, o.seam, o.pulse, o.move); gl.uniform4f(u.o4, o.detail, o.idle ? o.amb : 0, o.flake, o.idle ? o.glint : 0);
    gl.uniform4f(u.o5, o.knob ? 1 : 0, o.region ? 1 : 0, this.imPow, this.state.playing ? 1 : 0); gl.uniform4f(u.o6, this.imSurge*(red ? 0 : 1), 0, 0, cs.fx);
    gl.uniform4f(u.pe, pal.e[0], pal.e[1], pal.e[2], pal.s); gl.uniform4f(u.pw, pal.w[0], pal.w[1], pal.w[2], 0); gl.uniform4f(u.LC, pal.c[0], pal.c[1], pal.c[2], 1);
    gl.uniformMatrix3fv(u.GM, false, [1,0,0, 0,1,0, 0,0,1]);
    gl.uniform4f(u.sq, sb.aT >= 0 ? cs.fx : -1, sb.aT >= 0 ? sb.aT : -1, cs.str, .5*this.spv('seek', 0)*cs.reach); gl.uniform4f(u.sq2, cs.glow, cs.smoke, cs.idle && o.idle ? cs.idleL : (cs.idle ? .35 : 0), this.spv('seek', 0));
    gl.uniform4f(u.vq, 0, 0, 0, 0); gl.uniform4f(u.vq2, 0, 0, 0, 0);
    gl.drawArrays(gl.TRIANGLE_STRIP, 0, 4); var v = this.vctx; v.setTransform(1,0,0,1,0,0); v.drawImage(this.glc, 0, 0); }
});
