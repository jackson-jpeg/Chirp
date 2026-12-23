// The wire. The first screen is a stormy mountain. A friend calls from the far
// side; hold your bird, answer out loud, let go. Your voice runs the wire as
// ribbons of light shaped like what you said, and each friend's bird puffs up
// and SINGS it: your own rhythm and pitch turned into birdsong. Then the storm
// takes Jon, Maya waves from the lake, and the second try goes round. The far
// bird sends it back to you in bird. The ending is a card and a link: the link
// carries only the rhythm and pitch (a few dozen bytes), never the recording,
// and the friend who opens it hears the birdsong and has to guess what you said.
//
// Honest to the 2.0 build: a voice passes through at most one friend's phone
// (ChirpCore gives audio one relay), so every route has exactly one friend in it.
// Privacy: the microphone runs only while you hold your bird. The recording
// stays in this page's memory and is dropped when you leave. Nothing is uploaded.
(function () {
  'use strict';
  var root = document.getElementById('wire');
  if (!root) return;
  var $ = function (s) { return root.querySelector(s); };
  var svg = $('svg');
  var statusEl = $('.wire-status');
  var you = svg.querySelector('[data-bird="you"]');
  var far = svg.querySelector('[data-bird="priya"]');
  var youColors = svg.querySelector('.w-you-colors'), farColors = svg.querySelector('.w-far-colors');
  var youName = svg.querySelector('.w-you-name'), farNameEl = svg.querySelector('.w-far-name');
  var pulse = svg.querySelector('.wire-pulse');
  var ribbon = svg.querySelector('.w-ribbon'), ribbonWide = svg.querySelector('.w-ribbon-wide');
  var ribbons = svg.querySelector('.w-ribbons');
  var revealPath = svg.querySelector('.w-reveal-path');
  var meter = svg.querySelector('.wire-meter');
  var bubbles = { far: svg.querySelector('[data-at="priya"]'), you: svg.querySelector('[data-at="you"]'), maya: svg.querySelector('[data-at="maya"]') };
  var reach = svg.querySelector('#w-you-reach');
  var end = $('.wire-end'), card = $('.wire-card'), endNote = $('.wire-end-note'), saidIn = $('#wire-said-in');
  var listen = $('.wire-listen'), guess = $('.wire-guess');
  var nameInput = $('.wire-name input');
  var pageFlash = document.querySelector('.w-pageflash');
  var reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  var friends = {
    jon: { el: svg.querySelector('[data-bird="jon"]'), here: true, name: 'Jon', shift: 1.12, chirp: 3300,
           a: svg.querySelector('#w-you-jon'), b: svg.querySelector('#w-jon-priya'), where: 'over the peak' },
    maya: { el: svg.querySelector('[data-bird="maya"]'), here: true, name: 'Maya', shift: 0.9, chirp: 2700,
            a: svg.querySelector('#w-you-maya'), b: svg.querySelector('#w-maya-priya'), where: 'round the lake' }
  };
  var PALETTES = {
    sun:   ['#FFC531', '#FFE596', '#FFB81C', '#F2A100', '#F2A100', '#D98A00'],
    sky:   ['#5BB8F0', '#CDEBFB', '#3E9BD6', '#2F80B8', '#3E9BD6', '#2F80B8'],
    berry: ['#FF8FC0', '#FFD9EA', '#F06AA6', '#D4528C', '#F06AA6', '#D4528C'],
    ember: ['#FFA94D', '#FFE0BD', '#F28B24', '#D9731A', '#F28B24', '#D9731A'],
    lilac: ['#B79CF0', '#E9DFFF', '#9B7BE3', '#7E5FC9', '#9B7BE3', '#7E5FC9']
  };
  var JON = ['#5BC48A', '#D4F2DF', '#3FA56C', null, '#3FA56C', '#2E8A57'];
  var MAYA = ['#FF8C69', '#FFD6C4', '#E2603F', null, '#E86A4A', '#C9533A'];
  var me = { name: '', palette: 'sun' };
  var other = { name: 'Priya', palette: 'lilac', song: null, said: '' };
  var clean = function (t, n) { return (t || '').replace(/[^\p{L}\p{N} '\-?!.,]/gu, '').replace(/\s+/g, ' ').trim().slice(0, n); };

  // ---- Sound, all made in the page ----

  var ctx = null;
  function audio() {
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    if (!ctx) ctx = new AC();
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }
  function chirp(pitch, gain) {
    var c = ctx; if (!c) return;
    var t = c.currentTime;
    [0, 0.1].forEach(function (d, i) {
      var o = c.createOscillator(), g = c.createGain();
      o.frequency.setValueAtTime(pitch * (i ? 1.12 : 1), t + d);
      o.frequency.exponentialRampToValueAtTime(pitch * (i ? 1.55 : 1.35), t + d + 0.07);
      g.gain.setValueAtTime(0.0001, t + d);
      g.gain.exponentialRampToValueAtTime(gain || 0.15, t + d + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, t + d + 0.085);
      o.connect(g); g.connect(c.destination); o.start(t + d); o.stop(t + d + 0.1);
    });
  }
  function noiseSrc(c, seconds) {
    var n = Math.floor(c.sampleRate * seconds), b = c.createBuffer(1, n, c.sampleRate), d = b.getChannelData(0);
    for (var i = 0; i < n; i++) d[i] = Math.random() * 2 - 1;
    var s = c.createBufferSource(); s.buffer = b; return s;
  }
  function thunder() {
    var c = ctx; if (!c) return;
    var t = c.currentTime, s = noiseSrc(c, 2.6), f = c.createBiquadFilter(), g = c.createGain();
    f.type = 'lowpass'; f.frequency.setValueAtTime(1400, t); f.frequency.exponentialRampToValueAtTime(90, t + 2);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.7, t + 0.02);
    g.gain.exponentialRampToValueAtTime(0.18, t + 0.45); g.gain.exponentialRampToValueAtTime(0.3, t + 0.7); g.gain.exponentialRampToValueAtTime(0.0001, t + 2.5);
    s.connect(f); f.connect(g); g.connect(c.destination); s.start(t); s.stop(t + 2.6);
  }
  function whoosh(ms) {
    var c = ctx; if (!c) return;
    var t = c.currentTime, s = noiseSrc(c, ms / 1000), f = c.createBiquadFilter(), g = c.createGain();
    f.type = 'bandpass'; f.Q.value = 5; f.frequency.setValueAtTime(600, t); f.frequency.exponentialRampToValueAtTime(2600, t + ms / 1000);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.045, t + 0.2); g.gain.exponentialRampToValueAtTime(0.0001, t + ms / 1000);
    s.connect(f); f.connect(g); g.connect(c.destination); s.start(t); s.stop(t + ms / 1000);
  }

  // ---- Your voice as a song: rhythm and pitch, 20 steps a second ----

  var STEP = 0.05, MAXSTEPS = 80;
  function birdFreq(f, shift) {
    if (!f) return 3500 * shift;
    var n = Math.max(0, Math.min(1, Math.log(f / 75) / Math.log(520 / 75)));
    return (1700 + n * 2900) * shift;
  }
  // Schedules the song on any audio context (live, or offline for the shared sound).
  function scheduleSong(c, dest, song, shift, t0) {
    var o = c.createOscillator(), o2 = c.createOscillator(), g = c.createGain(), g2 = c.createGain(), lfo = c.createOscillator(), lg = c.createGain();
    o.type = 'sine'; o2.type = 'triangle';
    lfo.frequency.value = 27; lg.gain.value = 90;
    lfo.connect(lg); lg.connect(o.frequency); lg.connect(o2.frequency);
    g2.gain.value = 0.18;
    o.connect(g); o2.connect(g2); g2.connect(g); g.connect(dest);
    g.gain.setValueAtTime(0.0001, t0);
    song.forEach(function (s, i) {
      var t = t0 + i * STEP, f = birdFreq(s.f, shift);
      if (s.l > 0.07) {
        o.frequency.setValueAtTime(f * 0.86, t); o.frequency.exponentialRampToValueAtTime(f * 1.1, t + STEP * 0.8);
        o2.frequency.setValueAtTime(f * 0.43, t); o2.frequency.exponentialRampToValueAtTime(f * 0.55, t + STEP * 0.8);
        g.gain.setTargetAtTime(Math.min(0.32, 0.06 + s.l * 0.28), t, 0.006);
        var next = song[i + 1];
        if (!next || next.l <= 0.07 || i % 3 === 2) g.gain.setTargetAtTime(0.0001, t + STEP * 0.78, 0.008);
      } else {
        g.gain.setTargetAtTime(0.0001, t, 0.01);
      }
    });
    var stop = t0 + song.length * STEP + 0.15;
    [o, o2, lfo].forEach(function (n) { n.start(t0); n.stop(stop); });
  }
  // A bird sings: the song plays, the bird puffs up and tips its head back, beak on the beats.
  function sing(bird, song, shift) {
    return new Promise(function (done) {
      if (!song || !song.length) { done(); return; }
      var c = audio();
      if (c) scheduleSong(c, c.destination, song, shift, c.currentTime + 0.03);
      bird.classList.add('sing');
      var t0 = performance.now();
      (function beat() {
        var i = Math.floor((performance.now() - t0) / 1000 / STEP);
        if (i >= song.length) { bird.classList.remove('sing'); beak(bird, false); done(); return; }
        beak(bird, song[i].l > 0.07 && (i % 3 !== 2));
        requestAnimationFrame(beat);
      })();
    });
  }
  function encodeSong(song) {
    var bytes = song.slice(0, MAXSTEPS).map(function (s) {
      var l = Math.max(0, Math.min(7, Math.round(s.l * 7)));
      var p = s.f ? Math.max(1, Math.min(31, Math.round(Math.log(s.f / 70) / Math.log(600 / 70) * 30) + 1)) : 0;
      return (l << 5) | p;
    });
    return btoa(String.fromCharCode.apply(null, bytes)).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, '');
  }
  function decodeSong(code) {
    try {
      var bin = atob(code.replace(/-/g, '+').replace(/_/g, '/')), out = [];
      for (var i = 0; i < bin.length && i < MAXSTEPS; i++) {
        var b = bin.charCodeAt(i), p = b & 31;
        out.push({ l: (b >> 5) / 7, f: p ? 70 * Math.pow(600 / 70, (p - 1) / 30) : 0 });
      }
      return out.length >= 4 ? out : null;
    } catch (_) { return null; }
  }
  function sampleSong() {
    // "hey, where are you guys?": hey (high), where, are, you (dip), guys (rising).
    var syl = [[1, 5, .8, 260], [7, 11, .65, 220], [12, 14, .5, 200], [16, 20, .6, 180], [22, 30, .9, 240]], out = [];
    for (var i = 0; i < 32; i++) {
      var v = { l: 0, f: 0 };
      syl.forEach(function (s, j) { if (i >= s[0] && i <= s[1]) { var k = (i - s[0]) / (s[1] - s[0]); v = { l: s[2] * Math.sin(Math.PI * (0.15 + 0.7 * k)), f: s[3] * (j === 4 ? 1 + k * 0.5 : 1 - k * 0.1) }; } });
      out.push(v);
    }
    return out;
  }
  function score(song) {
    if (!song) return 0;
    var ls = song.map(function (s) { return s.l; }).sort(function (a, b) { return b - a; });
    var top = ls.slice(0, Math.max(1, Math.floor(ls.length / 4)));
    var loud = top.reduce(function (a, b) { return a + b; }, 0) / top.length;
    var voiced = song.filter(function (s) { return s.l > 0.12; }).length / song.length;
    var fs = song.filter(function (s) { return s.f; }).map(function (s) { return Math.log(s.f); });
    var range = fs.length > 2 ? Math.min(1, (Math.max.apply(null, fs) - Math.min.apply(null, fs)) / Math.log(2.2)) : 0;
    return Math.max(1, Math.min(99, Math.round(loud * 55 + voiced * 25 + range * 22)));
  }

  // ---- Pitch while you hold: autocorrelation on the microphone ----

  var analyser = null, fbuf = null, frames = [];
  function detect() {
    analyser.getFloatTimeDomainData(fbuf);
    var n = fbuf.length, sum = 0, i;
    for (i = 0; i < n; i++) sum += fbuf[i] * fbuf[i];
    var rms = Math.sqrt(sum / n), l = Math.min(1, rms * 7);
    if (rms < 0.012) return { l: l, f: 0 };
    var sr = ctx.sampleRate / 2, half = n >> 1, d = new Float32Array(half);
    for (i = 0; i < half; i++) d[i] = fbuf[i * 2];
    var minLag = Math.floor(sr / 520), maxLag = Math.min(half - 1, Math.ceil(sr / 75)), best = 0, bestLag = 0;
    for (var lag = minLag; lag <= maxLag; lag++) {
      var c = 0, e1 = 0, e2 = 0;
      for (i = 0; i + lag < half; i++) { c += d[i] * d[i + lag]; e1 += d[i] * d[i]; e2 += d[i + lag] * d[i + lag]; }
      var r = c / Math.sqrt(e1 * e2 || 1);
      if (r > best) { best = r; bestLag = lag; }
    }
    return { l: l, f: best > 0.55 ? sr / bestLag : 0 };
  }
  function framesToSong(fr) {
    if (!fr.length) return null;
    var t0 = fr[0].t, tn = fr[fr.length - 1].t, steps = Math.min(MAXSTEPS, Math.max(4, Math.ceil((tn - t0) / 1000 / STEP))), out = [];
    for (var i = 0; i < steps; i++) {
      var a = t0 + i * STEP * 1000, b = a + STEP * 1000, l = 0, fs = [];
      for (var k = 0; k < fr.length; k++) if (fr[k].t >= a && fr[k].t < b) { l = Math.max(l, fr[k].l); if (fr[k].f) fs.push(fr[k].f); }
      fs.sort(function (x, y) { return x - y; });
      out.push({ l: l, f: fs.length ? fs[fs.length >> 1] : 0 });
    }
    return out;
  }

  // ---- Small helpers ----

  function say(t) { statusEl.textContent = t; }
  function beak(el, open) { el.classList.toggle('open', open); }
  function hop(el) { el.classList.remove('pass'); void el.getBoundingClientRect(); el.classList.add('pass'); }
  function bubble(at, text, ms) {
    var b = bubbles[at], r = b.querySelector('rect'), tx = b.querySelector('text');
    tx.textContent = text;
    var w = Math.min(230, Math.max(110, text.length * 7.6 + 34)), cx = at === 'far' ? 284 : at === 'maya' ? 195 : 115;
    var x = Math.max(6, Math.min(384 - w, cx - w / 2));
    r.setAttribute('width', w); r.setAttribute('x', x); tx.setAttribute('x', x + w / 2);
    b.classList.add('show');
    if (ms) setTimeout(function () { b.classList.remove('show'); }, ms);
  }
  function unbubble(at) { bubbles[at].classList.remove('show'); }
  function wait(ms) { return new Promise(function (r) { setTimeout(r, reduce ? Math.min(ms, 250) : ms); }); }
  function ease(k) { return k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2; }
  function lock(on) { document.documentElement.classList.toggle('w-lock', on); }
  function paintBird(el, pal) {
    var p = PALETTES[pal];
    el.setAttribute('style', '--body:' + p[0] + ';--belly:' + p[1] + ';--cap:' + p[2] + ';--tuft:' + p[3] + ';--wing:' + p[4] + ';--tail:' + p[5]);
  }
  function paint() {
    paintBird(youColors, me.palette);
    youName.textContent = me.name || 'You';
    paintBird(farColors, other.palette);
    farNameEl.textContent = other.name;
    far.setAttribute('aria-label', other.name + ', on the far side');
  }
  nameInput.addEventListener('input', function () { me.name = clean(nameInput.value, 14).replace(/[?!.,]/g, ''); paint(); });
  nameInput.addEventListener('keydown', function (e) { if (e.key === 'Enter') nameInput.blur(); });
  root.querySelectorAll('.wire-colors button').forEach(function (b) {
    b.addEventListener('click', function () {
      root.querySelectorAll('.wire-colors button').forEach(function (o) { o.setAttribute('aria-checked', o === b ? 'true' : 'false'); });
      me.palette = b.dataset.c; paint(); audio(); chirp(4200, 0.11); hop(you);
    });
  });

  // ---- Weather: rain in front, wind in the wires ----

  (function rain() {
    var g = svg.querySelector('.w-front-rain'), d = '';
    for (var i = 0; i < 64; i++) {
      var x = -40 + Math.random() * 480, y = -150 + Math.random() * 860, len = 10 + Math.random() * 12;
      var tail = 'l-' + (len * 0.28).toFixed(1) + ' ' + len.toFixed(1);
      d += 'M' + x.toFixed(0) + ' ' + y.toFixed(0) + tail + 'M' + x.toFixed(0) + ' ' + (y + 860).toFixed(0) + tail;
    }
    var p = document.createElementNS('http://www.w3.org/2000/svg', 'path'); p.setAttribute('d', d); g.appendChild(p);
  })();
  var wires = [].slice.call(svg.querySelectorAll('.w-wires path')).map(function (p) {
    return { el: p, n: p.getAttribute('d').match(/-?\d+(\.\d+)?/g).map(Number), phase: Math.random() * 6 };
  });
  var busy = false;
  function wireD(n, k) { return 'M' + n[0] + ' ' + n[1] + ' Q' + (n[2] + k).toFixed(1) + ' ' + (n[3] + k * 0.6).toFixed(1) + ' ' + n[4] + ' ' + n[5]; }
  if (!reduce) (function sway(now) {
    if (!busy) wires.forEach(function (w) { var t = now / 1000; w.el.setAttribute('d', wireD(w.n, Math.sin(t * 1.3 + w.phase) * 7 + Math.sin(t * 3.1 + w.phase) * 2)); });
    requestAnimationFrame(sway);
  })(0);
  function settleWires() { wires.forEach(function (w) { w.el.setAttribute('d', wireD(w.n, 0)); }); }

  // ---- The voice on the wire: ribbons shaped like your song ----

  var N = 160;
  function routeOf(paths) {
    var lens = paths.map(function (p) { return p.getTotalLength(); }), total = lens[0] + lens[1], pts = [];
    for (var i = 0; i <= N; i++) {
      var dd = i / N * total, p = dd <= lens[0] ? paths[0] : paths[1], at = dd <= lens[0] ? dd : dd - lens[0];
      pts.push(p.getPointAtLength(Math.min(at, p.getTotalLength())));
    }
    return { pts: pts, split: lens[0] / total, d: paths[0].getAttribute('d') + ' ' + paths[1].getAttribute('d').replace(/^M/, 'L'), len: total };
  }
  function ribbonPath(pts, song, extra) {
    var L = [], R = [];
    for (var i = 0; i < pts.length; i++) {
      var a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      var dx = b.x - a.x, dy = b.y - a.y, l = Math.hypot(dx, dy) || 1, nx = -dy / l, ny = dx / l;
      var v = song ? song[Math.min(song.length - 1, Math.floor(i / pts.length * song.length))].l : 0;
      var w = (2 + v * 24 + extra) / 2;
      L.push((pts[i].x + nx * w).toFixed(1) + ' ' + (pts[i].y + ny * w).toFixed(1));
      R.unshift((pts[i].x - nx * w).toFixed(1) + ' ' + (pts[i].y - ny * w).toFixed(1));
    }
    return 'M' + L.join('L') + 'L' + R.join('L') + 'Z';
  }
  // The ribbon is revealed by a mask stroke along the route; `back` reveals from the far end.
  var revealBack = false, revealLen = 0;
  function layRibbon(route, song, back) {
    ribbon.setAttribute('d', ribbonPath(route.pts, song, 0));
    ribbonWide.setAttribute('d', ribbonPath(route.pts, song, 14));
    revealPath.setAttribute('d', route.d);
    revealLen = route.len + 2; revealBack = !!back;
    revealPath.style.strokeDasharray = revealLen + ' ' + revealLen;
    revealPath.style.strokeDashoffset = back ? -revealLen : revealLen;
    ribbons.style.opacity = 1;
  }
  function revealTo(f) {
    // forward: shown from 0 to f. back: shown from f to 1.
    revealPath.style.strokeDashoffset = revealBack ? -(revealLen * f) : revealLen * (1 - f);
  }
  function travel(route, from, to, ms) {
    return new Promise(function (done) {
      var t0 = performance.now();
      pulse.style.opacity = 1;
      function at(k) {
        var f = from + (to - from) * k, i = Math.min(N, Math.max(0, Math.round(f * N))), p = route.pts[i];
        pulse.setAttribute('transform', 'translate(' + p.x.toFixed(1) + ' ' + p.y.toFixed(1) + ')');
        revealTo(f);
      }
      if (reduce) { at(1); done(); return; }
      (function step(now) {
        var k = Math.min(1, (now - t0) / ms);
        at(ease(k));
        if (k < 1) requestAnimationFrame(step); else done();
      })(t0);
    });
  }
  function playClip(url) {
    return new Promise(function (done) {
      var fin = false, ok = function () { if (!fin) { fin = true; done(); } };
      if (!url) { ok(); return; }
      var a = new Audio(url); a.onended = ok; a.onerror = ok; a.play().catch(ok); setTimeout(ok, 7000);
    });
  }
  function speak(text, pitch, rate) {
    return new Promise(function (done) {
      var fin = false, ok = function () { if (!fin) { fin = true; done(); } };
      if (!('speechSynthesis' in window)) { setTimeout(ok, 1600); return; }
      var u = new SpeechSynthesisUtterance(text); u.pitch = pitch; u.rate = rate; u.onend = ok; u.onerror = ok;
      speechSynthesis.cancel(); speechSynthesis.speak(u); setTimeout(ok, 4500);
    });
  }

  // ---- The story ----

  var run = 0, best = 0, lastRoute = null, lastSong = null, usedSample = false, replying = false;
  function via() { return friends.jon.here ? friends.jon : friends.maya.here ? friends.maya : null; }

  async function send(url, song) {
    busy = true; lock(true); settleWires();
    root.classList.remove('ask', 'maya-ask'); unbubble('you'); unbubble('maya');
    var v = via();
    lastSong = song; usedSample = !url;
    if (url) best = Math.max(best, score(song));
    chirp(4200); beak(you, true); setTimeout(function () { beak(you, false); }, 240);
    if (!v) {
      say('Nobody in between, so ' + other.name + ' is out of reach. Friends\u2019 phones are the signal.');
      await travel(routeOf([reach, reach]), 0, 1, 900); pulse.style.opacity = 0;
      busy = false; lock(false); return;
    }
    var route = routeOf([v.a, v.b]); lastRoute = { via: v, route: route };
    layRibbon(route, song, false);
    say((me.name ? me.name + ', your' : 'Your') + ' voice heads ' + v.where + ' to ' + v.name + '.');
    whoosh(1200);
    await travel(route, 0, route.split, 1200);
    pulse.style.opacity = 0;
    say(v.name + '\u2019s phone passes it on, in bird.');
    await sing(v.el, song, v.shift);
    whoosh(1100);
    await travel(route, route.split, 1, 1100);
    pulse.style.opacity = 0;
    beak(far, true); hop(far);
    say(other.name + ' hears ' + (me.name || 'you') + ' on the far side.');
    if (url) { bubble('far', other.name + ' hears ' + (me.name || 'you'), 0); await playClip(url); }
    else { bubble('far', '\u201Chey, where are you guys?\u201D', 0); await speak('hey, where are you guys?', 1.1, 1.05); }
    beak(far, false); unbubble('far');
    run++;
    if (run === 1) await storm();
    else { await singBack(route, song); await showEnd(); }
    busy = false; lock(false);
  }

  async function storm() {
    await wait(400);
    say('The storm is right on top of Jon.');
    await wait(900);
    root.classList.add('strike'); pageFlash.classList.remove('on'); void pageFlash.offsetWidth; pageFlash.classList.add('on'); thunder();
    friends.jon.here = false; friends.jon.el.classList.add('gone');
    svg.querySelectorAll('[data-wire="jon"]').forEach(function (w) { w.classList.add('slack'); });
    ribbons.style.opacity = 0;
    svg.querySelector('.w-jon-name').style.opacity = 0;
    await wait(900);
    root.classList.remove('strike');
    root.classList.add('maya-ask');
    beak(friends.maya.el, true); chirp(2700); setTimeout(function () { beak(friends.maya.el, false); }, 300);
    bubble('maya', 'Over here! Try me', 0);
    say('Jon fled the storm. Maya is waving from the lake. Hold your bird and try again.');
  }

  async function singBack(route, song) {
    await wait(300);
    say(other.name + ' sends it back to you, in bird.');
    layRibbon(route, song, true);
    var sung = sing(far, song, 1.3);
    await travel(route, 1, 0, Math.max(1400, song.length * STEP * 1000));
    pulse.style.opacity = 0;
    await sung;
    hop(you); beak(you, true); bubble('you', 'That\u2019s you, in bird', 1600);
    await wait(500); beak(you, false);
  }

  // ---- Holding your bird ----

  var stream = null, rec = null, chunks = [], clip = null;
  var holding = false, holdStart = 0, maxHold = 4000;
  function overlayOpen() { return !end.hidden || !listen.hidden || !guess.hidden; }

  function down(e) {
    if (e) e.preventDefault();
    if (busy || holding || overlayOpen()) return;
    holding = true; holdStart = performance.now(); frames = [];
    you.classList.add('held'); root.classList.remove('ask'); unbubble('you');
    audio(); chirp(4200, 0.09);
    if (!navigator.mediaDevices || !window.MediaRecorder || !ctx) { holding = false; you.classList.remove('held'); say('This browser can\u2019t record here, so here is a sample.'); send(null, sampleSong()); return; }
    say('Listening. Talk to ' + other.name + ', then let go.');
    var asked = performance.now();
    navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }).then(function (s) {
      if (!holding) { s.getTracks().forEach(function (t) { t.stop(); }); say('Now hold your bird while you talk.'); root.classList.add('ask'); return; }
      stream = s; chunks = [];
      rec = new MediaRecorder(s);
      rec.ondataavailable = function (ev) { if (ev.data && ev.data.size) chunks.push(ev.data); };
      rec.start();
      var src = ctx.createMediaStreamSource(s);
      analyser = ctx.createAnalyser(); analyser.fftSize = 2048; fbuf = new Float32Array(analyser.fftSize);
      src.connect(analyser);
      holdStart += performance.now() - asked;
    }, function () {
      holding = false; you.classList.remove('held');
      say('No microphone, no problem. Here is a sample.');
      send(null, sampleSong());
    });
  }
  function up() {
    if (!holding) return;
    holding = false; you.classList.remove('held'); beak(you, false);
    meter.style.transform = 'scale(0)';
    if (!rec) return;
    var r = rec; rec = null;
    r.onstop = function () {
      if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
      stream = null; analyser = null;
      var song = framesToSong(frames);
      var loud = song && song.some(function (s) { return s.l > 0.12; });
      if (clip) URL.revokeObjectURL(clip);
      clip = loud ? URL.createObjectURL(new Blob(chunks, { type: r.mimeType || 'audio/mp4' })) : null;
      if (!loud) { say(other.name + ' didn\u2019t catch that. Hold your bird and say it louder.'); root.classList.add('ask'); return; }
      send(clip, song);
    };
    r.stop();
  }
  (function frame() {
    if (holding && analyser) {
      var s = detect(); s.t = performance.now(); frames.push(s);
      meter.style.transform = 'scale(' + (0.55 + s.l * 0.95).toFixed(3) + ')';
      beak(you, s.l > 0.12);
      if (performance.now() - holdStart > maxHold) up();
    }
    requestAnimationFrame(frame);
  })();

  you.addEventListener('pointerdown', down);
  window.addEventListener('pointerup', up);
  window.addEventListener('pointercancel', up);
  you.addEventListener('contextmenu', function (e) { e.preventDefault(); });
  you.addEventListener('keydown', function (e) { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) down(e); });
  you.addEventListener('keyup', function (e) { if (e.key === ' ' || e.key === 'Enter') up(); });
  $('.wire-sample').addEventListener('click', function () { if (!busy && !holding && !overlayOpen()) { audio(); say('Sending the sample.'); send(null, sampleSong()); } });
  ['jon', 'maya'].forEach(function (k) {
    var f = friends[k];
    f.el.addEventListener('click', function () { if (!f.here || busy) return; audio(); chirp(f.chirp); beak(f.el, true); hop(f.el); setTimeout(function () { beak(f.el, false); }, 220); });
  });
  far.addEventListener('click', function () { if (busy) return; audio(); chirp(2300); beak(far, true); hop(far); setTimeout(function () { beak(far, false); }, 220); });

  // ---- Opening: a friend calls before you read a word ----

  async function intro() {
    await wait(300);
    beak(far, true); hop(far); setTimeout(function () { beak(far, false); }, 380);
    bubble('far', 'Hello? Anyone out there?', 2300);
    say(other.name + ' is calling from the far side of the mountain.');
    var r = routeOf([friends.jon.a, friends.jon.b]);
    await wait(450);
    await travel(r, 1, r.split, 1000);
    hop(friends.jon.el); beak(friends.jon.el, true); setTimeout(function () { beak(friends.jon.el, false); }, 260);
    await wait(200);
    await travel(r, r.split, 0, 900);
    pulse.style.opacity = 0;
    hop(you); root.classList.add('ask');
    bubble('you', 'Hold me to answer', 0);
    say('Hold your bird, answer ' + other.name + ', let go.');
  }

  // A friend's link: ?b=<song>&n=<name>&c=<color>&t=<what they said>
  var q = new URLSearchParams(location.search);
  var DECOYS = ['where are you guys?', 'I found snacks', 'meet at the tent', 'I see a bear', 'the lift is closed', 'who has the charger?', 'come look at this view', 'I fell in the snow', 'I am so lost', 'race you down'];
  (function () {
    var song = q.get('b') && decodeSong(q.get('b'));
    if (!song) return;
    other.song = song;
    other.name = clean(q.get('n'), 14).replace(/[?!.,]/g, '') || 'A friend';
    other.palette = PALETTES[q.get('c')] ? q.get('c') : 'lilac';
    other.said = clean(q.get('t'), 40);
    replying = true;
  })();

  function listenIntro() {
    listen.querySelector('.wire-listen-who').textContent = other.name + ' sent you something from over the mountain, in bird.';
    listen.hidden = false;
    say('');
    listen.querySelector('.wire-hear').onclick = async function () {
      audio(); listen.hidden = true; busy = true; lock(true); settleWires();
      say(other.name + '\u2019s bird is singing it to you.');
      var r = routeOf([friends.jon.a, friends.jon.b]);
      layRibbon(r, other.song, true);
      var s1 = sing(far, other.song, 1.25);
      await travel(r, 1, r.split, Math.max(1100, other.song.length * STEP * 600));
      await s1; pulse.style.opacity = 0;
      await sing(friends.jon.el, other.song, friends.jon.shift);
      await travel(r, r.split, 0, 900);
      pulse.style.opacity = 0;
      busy = false; lock(false);
      askGuess();
    };
  }
  function askGuess() {
    var said = other.said;
    if (!said) { say('Hold your bird and answer ' + other.name + '.'); root.classList.add('ask'); bubble('you', 'Hold me to answer', 0); return; }
    var pool = DECOYS.filter(function (d) { return d.toLowerCase() !== said.toLowerCase(); });
    var opts = [said, pool.splice(Math.floor(Math.random() * pool.length), 1)[0], pool[Math.floor(Math.random() * pool.length)]];
    opts.sort(function () { return Math.random() - 0.5; });
    guess.querySelector('.wire-guess-q').textContent = 'What did ' + other.name + ' say?';
    var box = guess.querySelector('.wire-guess-opts'), res = guess.querySelector('.wire-guess-r');
    box.textContent = ''; res.textContent = '';
    opts.forEach(function (o) {
      var b = document.createElement('button'); b.type = 'button'; b.textContent = '\u201C' + o + '\u201D'; b.dataset.o = o;
      b.onclick = function () {
        var right = o === said;
        box.querySelectorAll('button').forEach(function (x) { x.disabled = true; if (x.dataset.o === said) x.classList.add('right'); });
        if (!right) b.classList.add('wrong');
        res.textContent = right ? 'You speak bird.' : 'Not quite. ' + other.name + ' said \u201C' + said + '\u201D.';
        chirp(right ? 4400 : 1800); if (right) setTimeout(function () { chirp(5200); }, 120);
        setTimeout(function () {
          guess.hidden = true;
          root.classList.add('ask'); bubble('you', 'Hold me to answer', 0);
          say('Now answer ' + other.name + ': hold your bird and say something back.');
        }, 1900);
      };
      box.appendChild(b);
    });
    guess.hidden = false;
  }

  // ---- The ending: a card, a sound and a link ----

  var BIRD = {
    tail: 'M-92 18 C-120 30 -150 52 -172 78 C-160 84 -140 82 -122 72 C-110 64 -96 48 -84 36 Z',
    body: 'M-100 22 C-102 -24 -62 -56 -12 -60 C2 -96 36 -112 66 -106 C100 -100 120 -72 116 -42 C112 -14 96 6 92 24 C88 70 46 100 -6 100 C-58 100 -98 70 -100 22 Z',
    tuft: 'M40 -98 C30 -120 38 -140 50 -138 C54 -124 54 -110 52 -98 Z M56 -102 C54 -126 66 -142 78 -136 C76 -122 70 -110 64 -100 Z',
    belly: 'M-40 52 C-30 18 20 0 70 6 C86 8 92 24 88 40 C80 76 44 96 -2 96 C-26 96 -44 80 -40 52 Z',
    cap: 'M8 -84 C26 -108 72 -112 98 -90 C108 -82 114 -70 116 -58 C96 -70 60 -76 30 -70 C20 -72 12 -76 8 -84 Z',
    wing: 'M-84 6 C-64 -30 -6 -40 34 -14 C46 -6 50 8 44 20 C30 44 -10 56 -48 50 C-70 46 -88 30 -84 6 Z',
    lines: 'M-62 34 C-40 40 -10 38 18 28 M-70 18 C-44 24 -12 22 22 10 M-70 2 C-48 6 -20 4 6 -6',
    legs: 'M-8 96 L-12 124 M22 94 L24 124', feet: 'M-26 126 C-18 118 -6 118 2 126 M10 126 C18 118 30 118 38 126',
    beak: 'M0 4 C16 6 34 12 44 20 C34 26 16 30 0 30 Z',
    beakTop: 'M0 2 C16 0 34 -6 46 -12 C38 0 18 12 0 16 Z', beakLow: 'M0 20 C14 24 30 32 42 40 C30 38 12 34 0 32 Z'
  };
  function drawBird(g, x, y, s, p, flip, open) {
    if (typeof p === 'string') p = PALETTES[p];
    g.save(); g.translate(x, y); g.scale(flip ? -s : s, s);
    var f = function (d, c) { g.fillStyle = c; g.fill(new Path2D(d)); };
    f(BIRD.tail, p[5]); f(BIRD.body, p[0]); if (p[3]) f(BIRD.tuft, p[3]); f(BIRD.belly, p[1]); f(BIRD.cap, p[2]); f(BIRD.wing, p[4]);
    g.strokeStyle = 'rgba(20,35,63,.28)'; g.lineWidth = 3.5; g.lineCap = 'round'; g.stroke(new Path2D(BIRD.lines));
    g.fillStyle = 'rgba(255,138,122,.55)'; g.beginPath(); g.ellipse(76, -26, 14, 10, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#14233F'; g.beginPath(); g.arc(74, -56, 12, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#FFFFFF'; g.beginPath(); g.arc(78, -60, 4.2, 0, Math.PI * 2); g.fill();
    g.strokeStyle = '#E07A2E'; g.lineWidth = 7; g.stroke(new Path2D(BIRD.legs)); g.lineWidth = 6; g.stroke(new Path2D(BIRD.feet));
    g.save(); g.translate(112, -52);
    if (open) { g.fillStyle = '#FF7A45'; g.fill(new Path2D(BIRD.beakTop)); g.fillStyle = '#E9632F'; g.fill(new Path2D(BIRD.beakLow)); }
    else { g.fillStyle = '#FF7A45'; g.fill(new Path2D(BIRD.beak)); }
    g.restore(); g.restore();
  }
  function wrap(g, text, x, y, max, lh) {
    var words = text.split(' '), line = '', lines = [];
    words.forEach(function (w) { var t = line ? line + ' ' + w : w; if (g.measureText(t).width > max && line) { lines.push(line); line = w; } else line = t; });
    lines.push(line);
    lines.forEach(function (l, i) { g.fillText(l, x, y + i * lh); });
    return y + lines.length * lh;
  }
  function roundRect(g, x, y, w, h, r) { g.beginPath(); if (g.roundRect) g.roundRect(x, y, w, h, r); else g.rect(x, y, w, h); }
  async function drawCard() {
    try { await Promise.all([document.fonts.load('900 64px Nunito'), document.fonts.load('800 30px Nunito')]); } catch (_) {}
    var W = 1080, H = 1350, c = document.createElement('canvas'); c.width = W; c.height = H;
    var g = c.getContext('2d'), font = '"Nunito", ui-rounded, system-ui, sans-serif';
    var sky = g.createLinearGradient(0, 0, 0, H); sky.addColorStop(0, '#060D1C'); sky.addColorStop(.55, '#13223B'); sky.addColorStop(1, '#1C2D47');
    g.fillStyle = sky; g.fillRect(0, 0, W, H);
    var k = 1.6, ox = (W - 390 * k) / 2, oy = 392;
    g.strokeStyle = 'rgba(140,170,210,.35)'; g.lineWidth = 3; g.lineCap = 'round';
    for (var ri = 0; ri < 90; ri++) { var rx = (ri * 137) % W, ry = (ri * 293) % H; g.beginPath(); g.moveTo(rx, ry); g.lineTo(rx - 8, ry + 28); g.stroke(); }
    g.save(); g.translate(ox, oy); g.scale(k, k);
    g.fillStyle = '#4A5A75'; [[150, 82, 26], [182, 70, 32], [218, 80, 26], [245, 90, 18]].forEach(function (a) { g.beginPath(); g.arc(a[0], a[1], a[2], 0, Math.PI * 2); g.fill(); }); g.fillRect(128, 84, 130, 24);
    if (!friends.jon.here) { g.strokeStyle = '#FFD43B'; g.lineWidth = 5; g.lineJoin = 'round'; g.lineCap = 'round'; g.stroke(new Path2D('M206 104 L190 132 L202 132 L186 162')); }
    g.fillStyle = '#1F2E47'; g.fill(new Path2D('M-900 525 L-300 420 L-200 380 L-120 360 L-60 410 L10 300 L70 380 L120 330 L195 300 L270 330 L320 290 L380 370 L440 310 L520 400 L600 380 L700 430 L1290 525 Z'));
    g.fillStyle = 'rgba(244,250,255,.8)'; g.fill(new Path2D('M10 300 L-2 322 L10 316 L22 324 Z M320 290 L308 312 L320 306 L333 314 Z M440 310 L430 328 L441 323 L452 330 Z'));
    g.fillStyle = '#3A4E6B'; g.fill(new Path2D('M58 525 L104 392 L122 402 L170 205 Q195 160 220 205 L258 318 L274 310 L332 525 Z'));
    g.fillStyle = '#2C3D57'; g.fill(new Path2D('M197 170 Q210 182 220 205 L258 318 L274 310 L332 525 L214 525 L236 420 L206 300 Z'));
    g.fillStyle = '#F4FAFF'; g.fill(new Path2D('M170 205 Q195 160 220 205 L213 225 L201 213 L190 231 L180 217 L172 228 Z'));
    g.strokeStyle = 'rgba(244,250,255,.75)'; g.lineWidth = 3; g.lineCap = 'round'; g.stroke(new Path2D('M182 236 l-10 30 M205 232 l9 28 M195 244 l-2 22 M118 404 l-6 16 M264 322 l6 16'));
    g.fillStyle = '#2D4A3A'; g.fill(new Path2D('M-900 516 Q-300 498 20 506 Q100 512 120 518 Q200 532 270 518 Q340 504 600 512 Q900 520 1290 506 V710 H-900 Z'));
    g.fillStyle = '#24557A'; g.beginPath(); g.ellipse(195, 537, 130, 24, 0, 0, Math.PI * 2); g.fill();
    var tg = g.createRadialGradient(108, 486, 0, 108, 486, 50); tg.addColorStop(0, 'rgba(255,179,71,.85)'); tg.addColorStop(1, 'rgba(255,179,71,0)'); g.fillStyle = tg; g.beginPath(); g.arc(108, 486, 50, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#F2A100'; g.fill(new Path2D('M76 502 L108 454 L140 502 Z')); g.fillStyle = '#8A5A00'; g.fill(new Path2D('M108 466 L99 502 L117 502 Z'));
    g.fillStyle = '#FF7A45'; g.fill(new Path2D('M150 502 q8 -18 2 -30 q12 10 10 22 q6 -6 4 -14 q10 12 2 22 Z'));
    var v = lastRoute ? lastRoute.via : friends.maya;
    ['M60 404 Q132 330 195 142', 'M195 142 Q258 330 330 404', 'M60 404 Q120 500 195 488', 'M195 488 Q270 500 330 404'].forEach(function (d, i) {
      g.strokeStyle = 'rgba(199,213,230,' + ((v === friends.jon) === (i < 2) ? '.9' : '.2') + ')'; g.lineWidth = 3.2; g.stroke(new Path2D(d));
    });
    if (lastRoute) {
      g.fillStyle = 'rgba(255,197,49,.4)'; g.fill(new Path2D(ribbonPath(lastRoute.route.pts, lastSong, 14)));
      g.shadowColor = 'rgba(255,212,59,.95)'; g.shadowBlur = 14; g.fillStyle = '#FFD43B'; g.fill(new Path2D(ribbonPath(lastRoute.route.pts, lastSong, 0))); g.shadowBlur = 0;
    }
    g.strokeStyle = '#7A5A3A'; g.lineWidth = 5; g.lineCap = 'round'; g.stroke(new Path2D('M60 404 V500 M330 404 V500 M195 142 V196 M195 488 V528'));
    drawBird(g, 60, 383, 0.2, me.palette, false, true);
    if (friends.jon.here) drawBird(g, 195, 124, 0.15, JON, false);
    drawBird(g, 195, 470, 0.15, MAYA, false, v === friends.maya);
    drawBird(g, 330, 386, 0.18, other.palette, true, true);
    g.font = '900 15px ' + font; g.textAlign = 'center'; g.lineWidth = 4; g.strokeStyle = '#13223B'; g.fillStyle = '#F2F8FC';
    [[me.name || 'Me', 60, 520], ['Maya', 250, 470], [other.name, 330, 520]].concat(friends.jon.here ? [['Jon', 236, 172]] : []).forEach(function (t) { g.strokeText(t[0], t[1], t[2]); g.fillText(t[0], t[1], t[2]); });
    g.restore();
    g.textAlign = 'left'; g.fillStyle = '#FFC531'; g.font = '900 30px ' + font; g.fillText('CHIRPCHIRPS', 64, 92);
    g.fillStyle = '#F2F8FC';
    g.font = '900 74px ' + font;
    var who = me.name || 'I';
    var head = replying ? who + ' answered ' + other.name + ' in bird.' : (usedSample ? who + ' sent a bird over the storm.' : who + ' said it in bird, over a mountain.');
    var y = wrap(g, head, 64, 178, best ? 700 : 950, 80);
    g.fillStyle = '#C7D5E6'; g.font = '800 32px ' + font;
    wrap(g, v.where.charAt(0).toUpperCase() + v.where.slice(1) + ' through ' + v.name + '\u2019s phone. No signal.', 64, y + 12, best ? 700 : 950, 42);
    if (best) {
      g.fillStyle = '#FFC531'; g.beginPath(); g.arc(940, 190, 100, 0, Math.PI * 2); g.fill(); g.strokeStyle = '#F2A100'; g.lineWidth = 8; g.stroke();
      g.fillStyle = '#14233F'; g.textAlign = 'center'; g.font = '900 92px ' + font; g.fillText(String(best), 940, 218);
      g.font = '900 24px ' + font; g.fillText('BIRD CALL', 940, 258);
    }
    g.textAlign = 'center'; g.fillStyle = '#FFC531'; roundRect(g, 150, 1236, 780, 76, 38); g.fill();
    g.fillStyle = '#14233F'; g.font = '900 38px ' + font; g.fillText('Guess what I said: chirpchirps.com', W / 2, 1287);
    return new Promise(function (r) { c.toBlob(r, 'image/png'); });
  }
  async function songWav(song) {
    var OAC = window.OfflineAudioContext || window.webkitOfflineAudioContext;
    if (!OAC || !song) return null;
    var sr = 44100, c = new OAC(1, Math.ceil(sr * (song.length * STEP + 0.4)), sr);
    scheduleSong(c, c.destination, song, 1, 0.1);
    var buf = await c.startRendering(), d = buf.getChannelData(0), n = d.length;
    var ab = new ArrayBuffer(44 + n * 2), v = new DataView(ab), w = function (o, s) { for (var i = 0; i < s.length; i++) v.setUint8(o + i, s.charCodeAt(i)); };
    w(0, 'RIFF'); v.setUint32(4, 36 + n * 2, true); w(8, 'WAVE'); w(12, 'fmt '); v.setUint32(16, 16, true); v.setUint16(20, 1, true); v.setUint16(22, 1, true);
    v.setUint32(24, sr, true); v.setUint32(28, sr * 2, true); v.setUint16(32, 2, true); v.setUint16(34, 16, true); w(36, 'data'); v.setUint32(40, n * 2, true);
    for (var i = 0; i < n; i++) v.setInt16(44 + i * 2, Math.max(-1, Math.min(1, d[i])) * 32767, true);
    return new Blob([ab], { type: 'audio/wav' });
  }

  var cardBlob = null, cardUrl = null;
  async function showEnd() {
    await wait(250);
    cardBlob = await drawCard();
    if (cardUrl) URL.revokeObjectURL(cardUrl);
    cardUrl = URL.createObjectURL(cardBlob);
    card.src = cardUrl;
    card.alt = (me.name || 'Your') + ' bird over the mountain. chirpchirps.com';
    saidIn.value = usedSample ? 'hey, where are you guys?' : '';
    endNote.textContent = '';
    end.hidden = false;
    say(best ? 'Bird call: ' + best + '. Now send it to a friend, in bird.' : 'Send it to a friend, in bird.');
    chirp(3600); setTimeout(function () { chirp(4400); }, 140);
  }
  function link() {
    var u = new URL('https://chirpchirps.com/');
    if (lastSong) u.searchParams.set('b', encodeSong(lastSong));
    if (me.name) u.searchParams.set('n', me.name);
    u.searchParams.set('c', me.palette);
    var t = clean(saidIn.value, 40);
    if (t) u.searchParams.set('t', t);
    u.hash = 'wire';
    return u.toString();
  }
  async function share() {
    var url = link(), text = (me.name ? me.name + ' sent' : 'I sent') + ' you something in bird. Can you guess what?';
    try {
      var files = [new File([cardBlob], 'chirpchirps.png', { type: 'image/png' })];
      var wav = await songWav(lastSong);
      if (wav) files.push(new File([wav], 'in-bird.wav', { type: 'audio/wav' }));
      if (navigator.canShare && navigator.canShare({ files: files })) { await navigator.share({ files: files, text: text + ' ' + url }); return; }
      if (navigator.canShare && navigator.canShare({ files: files.slice(0, 1) })) { await navigator.share({ files: files.slice(0, 1), text: text + ' ' + url }); return; }
      if (navigator.share) { await navigator.share({ text: text, url: url }); return; }
      await navigator.clipboard.writeText(text + ' ' + url);
      endNote.textContent = 'Link copied. Press and hold the card to save it.';
    } catch (err) {
      if (err && err.name === 'AbortError') return;
      endNote.textContent = 'Press and hold the card to save it, then send this link: ' + url;
    }
  }
  $('.wire-share').addEventListener('click', share);
  $('.wire-said').addEventListener('submit', function (e) { e.preventDefault(); share(); });
  $('.wire-again').addEventListener('click', function () {
    end.hidden = true; run = 0;
    ribbons.style.opacity = 0;
    friends.jon.here = true; friends.jon.el.classList.remove('gone'); svg.querySelector('.w-jon-name').style.opacity = 1;
    svg.querySelectorAll('[data-wire="jon"]').forEach(function (w) { w.classList.remove('slack'); });
    root.classList.add('ask'); bubble('you', 'Hold me to answer', 0);
    say('Again. Sing it this time: pitch and rhythm both score.');
  });
  window.addEventListener('pagehide', function () {
    if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
    if (clip) URL.revokeObjectURL(clip);
    if (cardUrl) URL.revokeObjectURL(cardUrl);
    clip = cardUrl = null;
  });

  // Test hook for the walk script only (no effect for visitors).
  window.__wire = { encodeSong: encodeSong, decodeSong: decodeSong, sampleSong: sampleSong };

  // Phones: the mountain fills the screen. Wide windows: the whole scene, the sky and ground run to the edges.
  function fit() { svg.setAttribute('preserveAspectRatio', innerWidth / innerHeight > 0.72 ? 'xMidYMid meet' : 'xMidYMid slice'); }
  fit(); addEventListener('resize', fit);

  paint();
  if (replying) listenIntro();
  else if ('IntersectionObserver' in window) {
    var io = new IntersectionObserver(function (es) { if (es[0].isIntersecting) { io.disconnect(); intro(); } }, { threshold: 0.4 });
    io.observe(svg);
  } else intro();
})();
