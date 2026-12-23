// The wire. Priya calls from the far side of a stormy mountain; hold your bird,
// answer her, let go, and your own voice runs the wire to her through a
// friend's phone. Then lightning sends Jon down the mountain, and the second
// try goes round the lake through Maya, and Priya sends it back bird style.
// The ending is a card drawn here on the phone, with a dare link for a friend.
//
// Honest to the 2.0 build: a voice passes through at most one friend's phone
// (ChirpCore gives audio one relay), so every route has one friend in it.
//
// Privacy: the microphone is asked for only on the first hold. The recording
// lives in this page's memory as a blob URL, the microphone stops the moment
// you let go, and everything is dropped when you leave. Nothing is uploaded:
// the card is drawn in a canvas here and shared only if you press Dare.
(function () {
  'use strict';
  var root = document.getElementById('wire');
  if (!root) return;
  var $ = function (s) { return root.querySelector(s); };
  var svg = $('svg');
  var statusEl = $('.wire-status');
  var you = svg.querySelector('[data-bird="you"]');
  var youColors = svg.querySelector('.w-you-colors');
  var youName = svg.querySelector('.w-you-name');
  var pulse = svg.querySelector('.wire-pulse');
  var trail = svg.querySelector('.wire-trail');
  var meter = svg.querySelector('.wire-meter');
  var bubbles = { priya: svg.querySelector('[data-at="priya"]'), you: svg.querySelector('[data-at="you"]') };
  var priya = svg.querySelector('[data-bird="priya"]');
  var reach = svg.querySelector('#w-you-reach');
  var end = $('.wire-end'), card = $('.wire-card'), endNote = $('.wire-end-note');
  var nameInput = $('.wire-name input');
  var reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  var friends = {
    jon: { el: svg.querySelector('[data-bird="jon"]'), here: true, name: 'Jon', pitch: 3300,
           a: svg.querySelector('#w-you-jon'), b: svg.querySelector('#w-jon-priya'), where: 'over the peak' },
    maya: { el: svg.querySelector('[data-bird="maya"]'), here: true, name: 'Maya', pitch: 2700,
            a: svg.querySelector('#w-you-maya'), b: svg.querySelector('#w-maya-priya'), where: 'round the lake' }
  };

  var PALETTES = {
    sun:   ['#FFC531', '#FFE596', '#FFB81C', '#F2A100', '#F2A100', '#D98A00'],
    sky:   ['#5BB8F0', '#CDEBFB', '#3E9BD6', '#2F80B8', '#3E9BD6', '#2F80B8'],
    berry: ['#FF8FC0', '#FFD9EA', '#F06AA6', '#D4528C', '#F06AA6', '#D4528C'],
    ember: ['#FFA94D', '#FFE0BD', '#F28B24', '#D9731A', '#F28B24', '#D9731A']
  };
  var me = { name: '', palette: 'sun' };

  // A dare from a friend: ?from=Sam&s=87 (their bird call score).
  var q = new URLSearchParams(location.search);
  var dare = null;
  (function () {
    var from = (q.get('from') || '').replace(/[^\p{L}\p{N} '\-]/gu, '').trim().slice(0, 14);
    var s = parseInt(q.get('s'), 10);
    if (from && s >= 1 && s <= 99) {
      dare = { from: from, score: s };
      var el = $('.wire-dare');
      el.textContent = from + '\u2019s bird call scored ' + s + ' over the mountain. Hold your bird and beat it.';
      el.hidden = false;
    }
  })();

  // ---- Sound: every sound here is made in the page ----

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
      o.type = 'sine';
      o.frequency.setValueAtTime(pitch * (i ? 1.12 : 1), t + d);
      o.frequency.exponentialRampToValueAtTime(pitch * (i ? 1.55 : 1.35), t + d + 0.07);
      g.gain.setValueAtTime(0.0001, t + d);
      g.gain.exponentialRampToValueAtTime(gain || 0.16, t + d + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, t + d + 0.085);
      o.connect(g); g.connect(c.destination);
      o.start(t + d); o.stop(t + d + 0.1);
    });
  }
  function noise(seconds) {
    var c = ctx, n = Math.floor(c.sampleRate * seconds), b = c.createBuffer(1, n, c.sampleRate), d = b.getChannelData(0);
    for (var i = 0; i < n; i++) d[i] = Math.random() * 2 - 1;
    var s = c.createBufferSource(); s.buffer = b; return s;
  }
  function thunder() {
    var c = ctx; if (!c) return;
    var t = c.currentTime, s = noise(2.2), f = c.createBiquadFilter(), g = c.createGain();
    f.type = 'lowpass'; f.frequency.setValueAtTime(900, t); f.frequency.exponentialRampToValueAtTime(120, t + 1.6);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.55, t + 0.03);
    g.gain.exponentialRampToValueAtTime(0.12, t + 0.5); g.gain.exponentialRampToValueAtTime(0.0001, t + 2.1);
    s.connect(f); f.connect(g); g.connect(c.destination); s.start(t); s.stop(t + 2.2);
  }
  function whoosh(ms) {
    var c = ctx; if (!c) return;
    var t = c.currentTime, s = noise(ms / 1000), f = c.createBiquadFilter(), g = c.createGain();
    f.type = 'bandpass'; f.Q.value = 6; f.frequency.setValueAtTime(700, t); f.frequency.exponentialRampToValueAtTime(2400, t + ms / 1000);
    g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.05, t + 0.15); g.gain.exponentialRampToValueAtTime(0.0001, t + ms / 1000);
    s.connect(f); f.connect(g); g.connect(c.destination); s.start(t); s.stop(t + ms / 1000);
  }

  // ---- Small helpers ----

  function say(t) { statusEl.textContent = t; }
  function displayName() { return me.name || 'You'; }
  function beak(el, open) { el.classList.toggle('open', open); }
  function hop(el) { el.classList.remove('pass'); void el.getBoundingClientRect(); el.classList.add('pass'); }
  function bubble(at, text, ms) {
    var b = bubbles[at];
    b.querySelector('text').textContent = text;
    var r = b.querySelector('rect'), w = Math.min(214, Math.max(120, text.length * 7.6 + 34));
    var cx = at === 'priya' ? 284 : 115;
    r.setAttribute('width', w); r.setAttribute('x', Math.max(6, Math.min(384 - w, cx - w / 2)));
    b.querySelector('text').setAttribute('x', Math.max(6, Math.min(384 - w, cx - w / 2)) + w / 2);
    b.classList.add('show');
    if (ms) setTimeout(function () { b.classList.remove('show'); }, ms);
  }
  function unbubble(at) { bubbles[at].classList.remove('show'); }
  function wait(ms) { return new Promise(function (r) { setTimeout(r, reduce ? Math.min(ms, 300) : ms); }); }
  function ease(k) { return k < 0.5 ? 4 * k * k * k : 1 - Math.pow(-2 * k + 2, 3) / 2; }

  // ---- Your bird: name and colors ----

  function paint() {
    var p = PALETTES[me.palette];
    youColors.setAttribute('style', '--body:' + p[0] + ';--belly:' + p[1] + ';--cap:' + p[2] + ';--tuft:' + p[3] + ';--wing:' + p[4] + ';--tail:' + p[5]);
    youName.textContent = displayName();
    you.setAttribute('aria-label', (me.name ? me.name + ', your bird' : 'Your bird') + '. Press and hold to talk, let go to send.');
  }
  nameInput.addEventListener('input', function () {
    me.name = nameInput.value.replace(/[^\p{L}\p{N} '\-]/gu, '').slice(0, 14).trim();
    paint();
  });
  nameInput.addEventListener('keydown', function (e) { if (e.key === 'Enter') nameInput.blur(); });
  root.querySelectorAll('.wire-colors button').forEach(function (b) {
    b.addEventListener('click', function () {
      root.querySelectorAll('.wire-colors button').forEach(function (o) { o.setAttribute('aria-checked', o === b ? 'true' : 'false'); });
      me.palette = b.dataset.c; paint();
      audio(); chirp(4200, 0.12); hop(you);
    });
  });

  // ---- The voice on the wire ----

  var env = [];          // the shape of your voice, one level per frame while you hold
  var lastEnv = null;    // resampled to the wire
  var N = 140;

  function resample(a) {
    if (!a.length) return null;
    var out = new Array(N);
    for (var i = 0; i < N; i++) {
      var lo = Math.floor(i * a.length / N), hi = Math.max(lo + 1, Math.floor((i + 1) * a.length / N)), m = 0;
      for (var j = lo; j < hi && j < a.length; j++) m = Math.max(m, a[j]);
      out[i] = m;
    }
    return out;
  }
  function sampleEnv() {
    // "hey, where are you guys?": six words, drawn by hand from a recording's shape.
    var words = [[0.02, 0.12, 0.8], [0.18, 0.33, 0.65], [0.37, 0.46, 0.5], [0.5, 0.6, 0.7], [0.64, 0.8, 0.95], [0.82, 0.97, 0.6]];
    var out = [];
    for (var i = 0; i < N; i++) {
      var x = i / N, v = 0.03;
      words.forEach(function (w) { if (x >= w[0] && x <= w[1]) v = Math.max(v, w[2] * Math.sin(Math.PI * (x - w[0]) / (w[1] - w[0]))); });
      out.push(v);
    }
    return out;
  }
  function score(e) {
    if (!e) return 0;
    var s = e.slice().sort(function (a, b) { return b - a; }), top = s.slice(0, Math.max(1, Math.floor(s.length / 4)));
    var mean = top.reduce(function (a, b) { return a + b; }, 0) / top.length;
    var voiced = e.filter(function (v) { return v > 0.12; }).length / e.length;
    return Math.max(1, Math.min(99, Math.round(mean * 82 + voiced * 30)));
  }

  // The trail: your voice's shape drawn along the route, revealed as it travels.
  function routePoints(paths) {
    var lens = paths.map(function (p) { return p.getTotalLength(); }), total = lens[0] + lens[1], pts = [];
    for (var i = 0; i <= N; i++) {
      var d = i / N * total, p = d <= lens[0] ? paths[0] : paths[1], at = d <= lens[0] ? d : d - lens[0];
      pts.push(p.getPointAtLength(Math.min(at, p.getTotalLength())));
    }
    return { pts: pts, total: total, split: lens[0] / total };
  }
  function trailPath(pts, e) {
    var d = '';
    for (var i = 0; i < pts.length; i++) {
      var a = pts[Math.max(0, i - 1)], b = pts[Math.min(pts.length - 1, i + 1)];
      var dx = b.x - a.x, dy = b.y - a.y, l = Math.hypot(dx, dy) || 1, nx = -dy / l, ny = dx / l;
      var v = e ? e[Math.min(e.length - 1, i)] : 0, o = v * 13 * (i % 2 ? 1 : -1);
      d += (i ? 'L' : 'M') + (pts[i].x + nx * o).toFixed(1) + ' ' + (pts[i].y + ny * o).toFixed(1);
    }
    return d;
  }

  function travel(route, from, to, ms, onFrame) {
    return new Promise(function (done) {
      var t0 = performance.now();
      pulse.style.opacity = 1;
      function at(k) {
        var f = from + (to - from) * k, i = Math.min(N, Math.max(0, Math.round(f * N))), p = route.pts[i];
        pulse.setAttribute('transform', 'translate(' + p.x.toFixed(1) + ' ' + p.y.toFixed(1) + ')');
        if (onFrame) onFrame(f);
      }
      if (reduce) { at(1); done(); return; }
      function step(now) {
        var k = Math.min(1, (now - t0) / ms);
        at(ease(k));
        if (k < 1) requestAnimationFrame(step); else done();
      }
      requestAnimationFrame(step);
    });
  }

  function reveal(len) {
    return function (f) { trail.style.strokeDashoffset = (len * (1 - f)).toFixed(1); };
  }

  function playClip(url, rate) {
    return new Promise(function (done) {
      if (!url) { done(); return; }
      var a = new Audio(url);
      a.preservesPitch = false; a.mozPreservesPitch = false; a.webkitPreservesPitch = false;
      a.playbackRate = rate || 1;
      a.onended = done; a.onerror = done;
      a.play().catch(done);
      setTimeout(done, 9000);
    });
  }
  function speak(text, pitch, rate) {
    return new Promise(function (done) {
      if (!('speechSynthesis' in window)) { setTimeout(done, 1800); return; }
      var u = new SpeechSynthesisUtterance(text);
      u.pitch = pitch; u.rate = rate; u.onend = done; u.onerror = done;
      speechSynthesis.cancel(); speechSynthesis.speak(u);
      setTimeout(done, 4500);
    });
  }

  // ---- The story ----

  var run = 0, busy = false, best = 0, lastRoute = null, usedSample = false;

  function routeNow() { return friends.jon.here ? friends.jon : friends.maya.here ? friends.maya : null; }

  async function send(url, e) {
    busy = true; root.classList.remove('ask'); unbubble('you');
    var via = routeNow();
    lastEnv = e; usedSample = !url;
    best = Math.max(best, url ? score(e) : 0);
    chirp(4200); beak(you, true); setTimeout(function () { beak(you, false); }, 240);
    if (!via) {
      say('Nobody in between, so Priya is out of reach. Friends\u2019 phones are the signal.');
      var r0 = routePoints([reach, reach]);
      await travel(r0, 0, 1, 900);
      pulse.style.opacity = 0;
      await wait(900);
      busy = false; return;
    }
    var route = routePoints([via.a, via.b]); lastRoute = { via: via, route: route };
    trail.setAttribute('d', trailPath(route.pts, e));
    var len = trail.getTotalLength();
    trail.style.strokeDasharray = len; trail.style.strokeDashoffset = len; trail.style.opacity = 0.95;
    say((me.name ? me.name + ', your' : 'Your') + ' voice heads ' + via.where + ' to ' + via.name + '\u2019s phone.');
    whoosh(1300);
    await travel(route, 0, route.split, 1300, reveal(len));
    chirp(via.pitch); beak(via.el, true); hop(via.el);
    say(via.name + '\u2019s phone passes it on. No signal needed.');
    await wait(420);
    beak(via.el, false); whoosh(1200);
    await travel(route, route.split, 1, 1200, reveal(len));
    pulse.style.opacity = 0;
    chirp(2300); beak(priya, true); hop(priya);
    say('Priya hears ' + (me.name || 'you') + ' on the far side of the mountain.');
    if (url) { bubble('priya', 'Priya hears ' + (me.name || 'you'), 0); await playClip(url, 1); }
    else { bubble('priya', '\u201Chey, where are you guys?\u201D', 0); await speak('hey, where are you guys?', 1.1, 1.05); }
    beak(priya, false); unbubble('priya');
    run++;
    if (run === 1) { await storm(); }
    else { await sendBack(url, route, via, len); await showEnd(); }
    busy = false;
  }

  async function storm() {
    await wait(500);
    say('Uh oh. The storm is getting closer to Jon.');
    await wait(900);
    root.classList.add('strike'); thunder();
    friends.jon.here = false;
    friends.jon.el.classList.add('gone');
    svg.querySelectorAll('[data-wire="jon"]').forEach(function (w) { w.classList.add('slack'); });
    trail.style.opacity = 0;
    await wait(700);
    root.classList.remove('strike');
    say('Jon headed down the mountain. Try again: is there another way round?');
    root.classList.add('ask');
  }

  async function sendBack(url, route, via, len) {
    await wait(350);
    say('Priya sends it back, bird style.');
    chirp(2600); beak(priya, true); setTimeout(function () { beak(priya, false); }, 260);
    whoosh(1600);
    await travel(route, 1, 0, 1700, function (f) { trail.style.strokeDashoffset = (len * (1 - f)).toFixed(1); });
    pulse.style.opacity = 0;
    beak(you, true); hop(you);
    bubble('you', url ? 'Priya, in bird' : '\u201Con my way!\u201D', 0);
    if (url) await playClip(url, 1.7); else await speak('on my way!', 2, 1.3);
    beak(you, false); unbubble('you');
  }

  // ---- Holding your bird ----

  var stream = null, rec = null, chunks = [], clip = null, analyser = null, buf = null;
  var holding = false, holdStart = 0, maxHold = 5000;

  function down(e) {
    if (e) e.preventDefault();
    if (busy || holding || !end.hidden) return;
    if (e && e.target && e.target.setPointerCapture && e.pointerId != null) { try { e.target.setPointerCapture(e.pointerId); } catch (_) {} }
    holding = true; holdStart = performance.now(); env = [];
    you.classList.add('held'); root.classList.remove('ask'); unbubble('you');
    audio(); chirp(4200, 0.1);
    if (!navigator.mediaDevices || !window.MediaRecorder) { holding = false; you.classList.remove('held'); say('This browser can\u2019t record here, so here is a sample.'); send(null, sampleEnv()); return; }
    say('Listening. Answer Priya, then let go.');
    var asked = performance.now();
    navigator.mediaDevices.getUserMedia({ audio: { echoCancellation: true, noiseSuppression: true } }).then(function (s) {
      if (!holding) { s.getTracks().forEach(function (t) { t.stop(); }); say('Now hold your bird while you talk.'); root.classList.add('ask'); return; }
      stream = s; chunks = [];
      rec = new MediaRecorder(s);
      rec.ondataavailable = function (ev) { if (ev.data && ev.data.size) chunks.push(ev.data); };
      rec.start();
      if (ctx) {
        var src = ctx.createMediaStreamSource(s);
        analyser = ctx.createAnalyser(); analyser.fftSize = 512; buf = new Uint8Array(analyser.fftSize);
        src.connect(analyser);
      }
      holdStart += performance.now() - asked;   // the permission prompt ate part of the hold
    }, function () {
      holding = false; you.classList.remove('held');
      say('No microphone, no problem. Here is a sample.');
      send(null, sampleEnv());
    });
  }

  function up() {
    if (!holding) return;
    holding = false;
    you.classList.remove('held');
    meter.style.transform = 'scale(0)';
    if (!rec) return;
    var r = rec; rec = null;
    r.onstop = function () {
      if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
      stream = null; analyser = null;
      var blob = new Blob(chunks, { type: r.mimeType || 'audio/mp4' });
      var e = resample(env);
      var quiet = !e || Math.max.apply(null, e) < 0.08 || performance.now() - holdStart < 350;
      if (clip) URL.revokeObjectURL(clip);
      clip = quiet ? null : URL.createObjectURL(blob);
      if (quiet) { say('Priya didn\u2019t catch that. Hold your bird and say it louder.'); root.classList.add('ask'); return; }
      send(clip, e);
    };
    r.stop();
  }

  (function frame() {
    if (holding && analyser) {
      analyser.getByteTimeDomainData(buf);
      var sum = 0;
      for (var i = 0; i < buf.length; i++) { var x = (buf[i] - 128) / 128; sum += x * x; }
      var lvl = Math.min(1, Math.sqrt(sum / buf.length) * 6);
      env.push(lvl);
      meter.style.transform = 'scale(' + (0.55 + lvl * 0.95).toFixed(3) + ')';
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
  $('.wire-sample').addEventListener('click', function () { if (!busy && !holding && end.hidden) { audio(); say('Sending the sample.'); send(null, sampleEnv()); } });

  // Friends chirp when tapped.
  ['jon', 'maya'].forEach(function (k) {
    var f = friends[k];
    f.el.addEventListener('click', function () { if (!f.here) return; audio(); chirp(f.pitch); beak(f.el, true); hop(f.el); setTimeout(function () { beak(f.el, false); }, 220); });
  });
  priya.addEventListener('click', function () { audio(); chirp(2300); beak(priya, true); hop(priya); setTimeout(function () { beak(priya, false); }, 220); });

  // ---- The first three seconds: Priya calls before you read a word ----

  var introDone = false;
  async function intro() {
    if (introDone) return; introDone = true;
    await wait(350);
    beak(priya, true); hop(priya);
    bubble('priya', 'Hello? Anyone out there?', 2400);
    say('Priya is calling from the far side of the mountain.');
    // Priya to you over the peak: the route run backwards.
    var back = routePoints([friends.jon.a, friends.jon.b]);
    setTimeout(function () { beak(priya, false); }, 400);
    await wait(500);
    await travel(back, 1, back.split, 1100);
    hop(friends.jon.el); beak(friends.jon.el, true); setTimeout(function () { beak(friends.jon.el, false); }, 260);
    await wait(260);
    await travel(back, back.split, 0, 1000);
    pulse.style.opacity = 0;
    hop(you);
    root.classList.add('ask');
    bubble('you', 'Hold me to answer', 0);
    say((dare ? 'Beat ' + dare.from + '\u2019s ' + dare.score + '. ' : '') + 'Hold your bird, answer Priya, let go.');
  }
  if ('IntersectionObserver' in window) {
    var io = new IntersectionObserver(function (es) { if (es[0].isIntersecting) { io.disconnect(); intro(); } }, { threshold: 0.45 });
    io.observe(svg);
  } else { intro(); }
  if (dare) setTimeout(function () { root.scrollIntoView({ block: 'start', behavior: reduce ? 'auto' : 'smooth' }); }, 60);

  // ---- The ending: a card worth sending ----

  var BIRD = {
    tail: 'M-92 18 C-120 30 -150 52 -172 78 C-160 84 -140 82 -122 72 C-110 64 -96 48 -84 36 Z',
    body: 'M-100 22 C-102 -24 -62 -56 -12 -60 C2 -96 36 -112 66 -106 C100 -100 120 -72 116 -42 C112 -14 96 6 92 24 C88 70 46 100 -6 100 C-58 100 -98 70 -100 22 Z',
    tuft: 'M40 -98 C30 -120 38 -140 50 -138 C54 -124 54 -110 52 -98 Z M56 -102 C54 -126 66 -142 78 -136 C76 -122 70 -110 64 -100 Z',
    belly: 'M-40 52 C-30 18 20 0 70 6 C86 8 92 24 88 40 C80 76 44 96 -2 96 C-26 96 -44 80 -40 52 Z',
    cap: 'M8 -84 C26 -108 72 -112 98 -90 C108 -82 114 -70 116 -58 C96 -70 60 -76 30 -70 C20 -72 12 -76 8 -84 Z',
    wing: 'M-84 6 C-64 -30 -6 -40 34 -14 C46 -6 50 8 44 20 C30 44 -10 56 -48 50 C-70 46 -88 30 -84 6 Z',
    lines: 'M-62 34 C-40 40 -10 38 18 28 M-70 18 C-44 24 -12 22 22 10 M-70 2 C-48 6 -20 4 6 -6',
    legs: 'M-8 96 L-12 124 M22 94 L24 124',
    feet: 'M-26 126 C-18 118 -6 118 2 126 M10 126 C18 118 30 118 38 126',
    beak: 'M0 4 C16 6 34 12 44 20 C34 26 16 30 0 30 Z'
  };
  function drawBird(g, x, y, s, p, flip) {
    g.save(); g.translate(x, y); g.scale(flip ? -s : s, s);
    var f = function (d, c) { g.fillStyle = c; g.fill(new Path2D(d)); };
    f(BIRD.tail, p[5]); f(BIRD.body, p[0]); if (p[6]) f(BIRD.tuft, p[6]); f(BIRD.belly, p[1]); f(BIRD.cap, p[2]); f(BIRD.wing, p[4]);
    g.strokeStyle = 'rgba(20,35,63,.28)'; g.lineWidth = 3.5; g.lineCap = 'round'; g.stroke(new Path2D(BIRD.lines));
    g.fillStyle = 'rgba(255,138,122,.55)'; g.beginPath(); g.ellipse(76, -26, 14, 10, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#14233F'; g.beginPath(); g.arc(74, -56, 12, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#FFFFFF'; g.beginPath(); g.arc(78, -60, 4.2, 0, Math.PI * 2); g.fill();
    g.strokeStyle = '#E07A2E'; g.lineWidth = 7; g.stroke(new Path2D(BIRD.legs)); g.lineWidth = 6; g.stroke(new Path2D(BIRD.feet));
    g.save(); g.translate(112, -52); g.fillStyle = '#FF7A45'; g.fill(new Path2D(BIRD.beak)); g.restore();
    g.restore();
  }
  function wrap(g, text, x, y, max, lh) {
    var words = text.split(' '), line = '', lines = [];
    words.forEach(function (w) { var t = line ? line + ' ' + w : w; if (g.measureText(t).width > max && line) { lines.push(line); line = w; } else line = t; });
    lines.push(line);
    lines.forEach(function (l, i) { g.fillText(l, x, y + i * lh); });
    return y + lines.length * lh;
  }

  async function drawCard() {
    try { await Promise.all([document.fonts.load('900 64px Nunito'), document.fonts.load('800 30px Nunito')]); } catch (_) {}
    var W = 1080, H = 1350, c = document.createElement('canvas'); c.width = W; c.height = H;
    var g = c.getContext('2d');
    var sky = g.createLinearGradient(0, 0, 0, H); sky.addColorStop(0, '#BFE3F7'); sky.addColorStop(1, '#F4FAFE');
    g.fillStyle = sky; g.fillRect(0, 0, W, H);
    var font = '"Nunito", ui-rounded, system-ui, sans-serif';
    var sc = best, name = me.name;
    // Headline
    g.fillStyle = '#6A4BD6'; g.font = '900 30px ' + font; g.fillText('CHIRPCHIRPS', 72, 104);
    g.fillStyle = '#14233F'; g.font = '900 72px ' + font;
    var head = usedSample ? (name ? name + '\u2019s bird beat the storm.' : 'My bird beat the storm.') : (name ? name + '\u2019s voice beat the storm.' : 'My voice beat the storm.');
    var y = wrap(g, head, 72, 186, sc ? 700 : 936, 80);
    g.fillStyle = '#2B3D5C'; g.font = '800 32px ' + font;
    var via = lastRoute ? lastRoute.via : friends.maya;
    y = wrap(g, 'Over a mountain, ' + via.where + ' through ' + via.name + '\u2019s phone. No signal.', 72, y + 14, sc ? 700 : 936, 42);
    if (dare && sc) {
      g.fillStyle = '#14233F'; g.font = '900 34px ' + font;
      y = wrap(g, (name || 'Me') + ' ' + sc + ' \u00B7 ' + dare.from + ' ' + dare.score + (sc > dare.score ? '. Beat you.' : sc === dare.score ? '. A tie.' : '. You win this one.'), 72, y + 18, 936, 44);
    }
    // Score badge
    if (sc) {
      g.fillStyle = '#FFC531'; g.beginPath(); g.arc(912, 210, 112, 0, Math.PI * 2); g.fill();
      g.strokeStyle = '#F2A100'; g.lineWidth = 8; g.stroke();
      g.fillStyle = '#14233F'; g.textAlign = 'center'; g.font = '900 104px ' + font; g.fillText(String(sc), 912, 240);
      g.font = '900 26px ' + font; g.fillText('BIRD CALL', 912, 284); g.textAlign = 'left';
    }
    // The scene, redrawn
    var k = 1.46, ox = (W - 390 * k) / 2, oy = 380;
    g.save(); g.translate(ox, oy); g.scale(k, k);
    g.save(); g.beginPath(); g.roundRect ? g.roundRect(0, 0, 390, 560, 26) : g.rect(0, 0, 390, 560); g.clip();
    var s2 = g.createLinearGradient(0, 0, 0, 560); s2.addColorStop(0, '#9FD3F1'); s2.addColorStop(1, '#E3F3FB'); g.fillStyle = s2; g.fillRect(0, 0, 390, 560);
    g.fillStyle = '#8C9BB3'; [[150, 82, 26], [182, 70, 32], [218, 80, 26], [245, 90, 18]].forEach(function (a) { g.beginPath(); g.arc(a[0], a[1], a[2], 0, Math.PI * 2); g.fill(); });
    g.fillRect(128, 84, 130, 24);
    g.strokeStyle = '#FFD43B'; g.lineWidth = 5; g.lineJoin = 'round'; g.lineCap = 'round'; g.stroke(new Path2D('M206 104 L190 132 L202 132 L186 162'));
    g.fillStyle = '#6E87A6'; g.fill(new Path2D('M58 525 L170 205 Q195 160 220 205 L332 525 Z'));
    g.fillStyle = '#F4FAFF'; g.fill(new Path2D('M170 205 Q195 160 220 205 L210 222 L198 210 L186 226 L177 214 Z'));
    g.fillStyle = '#8FCBEA'; g.beginPath(); g.ellipse(195, 535, 130, 22, 0, 0, Math.PI * 2); g.fill();
    g.fillStyle = '#F2A100'; g.fill(new Path2D('M76 502 L108 454 L140 502 Z')); g.fillStyle = '#8A5A00'; g.fill(new Path2D('M108 466 L99 502 L117 502 Z'));
    g.fillStyle = '#FF7A45'; g.fill(new Path2D('M150 502 q8 -18 2 -30 q12 10 10 22 q6 -6 4 -14 q10 12 2 22 Z'));
    ['M60 404 Q132 330 195 142', 'M195 142 Q258 330 330 404', 'M60 404 Q120 500 195 488', 'M195 488 Q270 500 330 404'].forEach(function (d, i) {
      g.strokeStyle = 'rgba(20,35,63,' + ((via === friends.jon) === (i < 2) ? '.9' : '.22') + ')'; g.lineWidth = 3.2; g.stroke(new Path2D(d));
    });
    if (lastRoute) {
      g.strokeStyle = '#F2A100'; g.lineWidth = 3; g.lineJoin = 'round'; g.stroke(new Path2D(trailPath(lastRoute.route.pts, lastEnv)));
      g.shadowColor = 'rgba(255,197,49,.9)'; g.shadowBlur = 10; g.stroke(new Path2D(trailPath(lastRoute.route.pts, lastEnv))); g.shadowBlur = 0;
    }
    g.strokeStyle = '#7A5A3A'; g.lineWidth = 5; g.stroke(new Path2D('M60 404 V500 M330 404 V500 M195 142 V196 M195 488 V528'));
    var P = PALETTES[me.palette];
    drawBird(g, 60, 383, 0.19, [P[0], P[1], P[2], 0, P[4], P[5], P[3]], false);
    if (friends.jon.here) drawBird(g, 195, 124, 0.15, ['#5BC48A', '#D4F2DF', '#3FA56C', 0, '#3FA56C', '#2E8A57'], false);
    drawBird(g, 195, 470, 0.15, ['#FF8C69', '#FFD6C4', '#E2603F', 0, '#E86A4A', '#C9533A'], false);
    drawBird(g, 330, 386, 0.17, ['#B79CF0', '#E9DFFF', '#9B7BE3', 0, '#9B7BE3', '#7E5FC9'], true);
    g.font = '900 15px ' + font; g.textAlign = 'center'; g.lineWidth = 4; g.strokeStyle = '#E3F3FB'; g.fillStyle = '#14233F';
    [[displayName(), 60, 518], ['Maya', 250, 470], ['Priya', 330, 518]].concat(friends.jon.here ? [['Jon', 236, 172]] : []).forEach(function (t) { g.strokeText(t[0], t[1], t[2]); g.fillText(t[0], t[1], t[2]); });
    g.restore(); g.restore();
    // Footer: the site and the dare
    g.textAlign = 'center'; g.fillStyle = '#14233F'; g.font = '900 44px ' + font;
    g.fillText(sc ? 'Beat my ' + sc + ' at chirpchirps.com' : 'Try yours at chirpchirps.com', W / 2, 1296);
    return new Promise(function (r) { c.toBlob(r, 'image/png'); });
  }

  var cardBlob = null, cardUrl = null;
  async function showEnd() {
    await wait(300);
    cardBlob = await drawCard();
    if (cardUrl) URL.revokeObjectURL(cardUrl);
    cardUrl = URL.createObjectURL(cardBlob);
    card.src = cardUrl;
    card.alt = (me.name || 'Your') + ' voice crossed the mountain' + (best ? ', bird call ' + best : '') + '. chirpchirps.com';
    endNote.textContent = '';
    end.hidden = false;
    say(best ? 'Your bird call scored ' + best + '. Dare a friend to beat it.' : 'Now try it with your own voice, or dare a friend.');
    chirp(3600); setTimeout(function () { chirp(4400); }, 140);
  }

  function dareLink() {
    var u = new URL('https://chirpchirps.com/');
    if (best) { u.searchParams.set('from', me.name || 'A friend'); u.searchParams.set('s', String(best)); }
    u.hash = 'wire';
    return u.toString();
  }

  $('.wire-share').addEventListener('click', async function () {
    var link = dareLink();
    var text = best ? 'My bird call scored ' + best + ' over a mountain with no signal. Beat it:' : 'Get your voice over the mountain with no signal:';
    try {
      var file = cardBlob && new File([cardBlob], 'chirpchirps-bird-call.png', { type: 'image/png' });
      if (file && navigator.canShare && navigator.canShare({ files: [file] })) { await navigator.share({ files: [file], text: text + ' ' + link }); return; }
      if (navigator.share) { await navigator.share({ text: text, url: link }); return; }
      await navigator.clipboard.writeText(text + ' ' + link);
      endNote.textContent = 'Link copied. Press and hold the card to save it.';
    } catch (err) {
      if (err && err.name === 'AbortError') return;
      endNote.textContent = 'Press and hold the card to save it, and send ' + link;
    }
  });

  $('.wire-again').addEventListener('click', function () {
    end.hidden = true; run = 0; trail.style.opacity = 0;
    friends.jon.here = true; friends.jon.el.classList.remove('gone');
    svg.querySelectorAll('[data-wire="jon"]').forEach(function (w) { w.classList.remove('slack'); });
    root.classList.add('ask');
    bubble('you', 'Hold me to answer', 0);
    say('Again: hold your bird and answer Priya. Louder scores higher.');
  });

  window.addEventListener('pagehide', function () {
    if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
    if (clip) URL.revokeObjectURL(clip);
    if (cardUrl) URL.revokeObjectURL(cardUrl);
    clip = cardUrl = null;
  });

  paint();
  say('Priya is out there somewhere.');
})();
