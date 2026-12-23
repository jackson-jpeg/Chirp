// The wire: hold the yellow bird, talk, let go, and watch the voice go from
// phone to phone to Priya. Honest to the 2.0 build: a voice passes through at
// most one friend's phone (ChirpCore gives audio one relay), so the scene has
// two routes, each through one friend. Take both friends away and Priya is
// out of reach.
//
// Privacy: the microphone is asked for only on the first press. The recording
// lives in this page's memory as a blob URL, the microphone is stopped the
// moment you let go, and the URL is revoked when the page is left.
(function () {
  var root = document.getElementById('wire');
  if (!root) return;
  var svg = root.querySelector('svg');
  var status = root.querySelector('.wire-status');
  var sampleBtn = root.querySelector('.wire-sample');
  var you = svg.querySelector('[data-bird="you"]');
  var pulse = svg.querySelector('.wire-pulse');
  var meter = svg.querySelector('.wire-meter');
  var bubble = svg.querySelector('.wire-bubble');
  var reduce = matchMedia('(prefers-reduced-motion: reduce)').matches;

  var friends = {
    jon: { el: svg.querySelector('[data-bird="jon"]'), here: true, name: 'Jon', pitch: 3200,
           a: svg.querySelector('#w-you-jon'), b: svg.querySelector('#w-jon-priya') },
    maya: { el: svg.querySelector('[data-bird="maya"]'), here: true, name: 'Maya', pitch: 2600,
            a: svg.querySelector('#w-you-maya'), b: svg.querySelector('#w-maya-priya') }
  };
  var priya = svg.querySelector('[data-bird="priya"]');
  var reach = svg.querySelector('#w-you-reach');

  var ctx = null, stream = null, rec = null, chunks = [], clip = null, analyser = null, levelBuf = null;
  var holding = false, busy = false, holdStart = 0, maxHold = 6000;

  function say(t) { status.textContent = t; }

  function audio() {
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return null;
    if (!ctx) ctx = new AC();
    if (ctx.state === 'suspended') ctx.resume();
    return ctx;
  }

  // A short two-note chirp, one pitch per bird.
  function chirp(pitch) {
    var c = audio(); if (!c) return;
    var t = c.currentTime;
    [0, 0.11].forEach(function (d, i) {
      var o = c.createOscillator(), g = c.createGain();
      o.type = 'sine';
      o.frequency.setValueAtTime(pitch * (i ? 1.12 : 1), t + d);
      o.frequency.exponentialRampToValueAtTime(pitch * (i ? 1.5 : 1.35), t + d + 0.07);
      g.gain.setValueAtTime(0.0001, t + d);
      g.gain.exponentialRampToValueAtTime(0.18, t + d + 0.012);
      g.gain.exponentialRampToValueAtTime(0.0001, t + d + 0.08);
      o.connect(g).connect(c.destination);
      o.start(t + d); o.stop(t + d + 0.09);
    });
  }

  function beak(el, open) { el.classList.toggle('open', open); }

  // ---- Holding the yellow bird ----

  function down(e) {
    e.preventDefault();
    if (busy || holding) return;
    holding = true; holdStart = performance.now();
    you.classList.add('held');
    audio();
    if (!navigator.mediaDevices || !window.MediaRecorder) { say('This browser cannot record here. Here is a sample instead.'); return; }
    say('Listening. Say something, then let go.');
    var started = performance.now();
    navigator.mediaDevices.getUserMedia({ audio: true }).then(function (s) {
      if (!holding) { s.getTracks().forEach(function (t) { t.stop(); }); say('Hold the bird a little longer while you talk.'); return; }
      stream = s; chunks = [];
      rec = new MediaRecorder(s);
      rec.ondataavailable = function (ev) { if (ev.data.size) chunks.push(ev.data); };
      rec.start();
      var c = audio();
      if (c) {
        var src = c.createMediaStreamSource(s);
        analyser = c.createAnalyser(); analyser.fftSize = 512;
        levelBuf = new Uint8Array(analyser.fftSize);
        src.connect(analyser);
      }
      // The permission prompt ate the hold: give them the full time from now.
      holdStart += performance.now() - started;
    }, function () {
      holding = false; you.classList.remove('held');
      say('No microphone, no problem. Here is a sample.');
      send(null);
    });
  }

  function up() {
    if (!holding) return;
    holding = false;
    you.classList.remove('held');
    meter.style.transform = 'scale(0)';
    if (!rec) { if (!stream) send(null); return; }
    var r = rec; rec = null;
    r.onstop = function () {
      if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
      stream = null; analyser = null;
      var blob = new Blob(chunks, { type: r.mimeType || 'audio/mp4' });
      if (clip) URL.revokeObjectURL(clip);
      clip = blob.size > 2000 ? URL.createObjectURL(blob) : null;
      if (!clip) { say('That was very quiet. Here is a sample instead.'); }
      send(clip);
    };
    r.stop();
  }

  // ---- The voice on the wire ----

  function route() {
    if (friends.jon.here) return friends.jon;
    if (friends.maya.here) return friends.maya;
    return null;
  }

  function travel(path, ms, done) {
    var len = path.getTotalLength(), t0 = performance.now();
    pulse.style.opacity = 1;
    if (reduce) { var p = path.getPointAtLength(len); pulse.setAttribute('transform', 'translate(' + p.x + ' ' + p.y + ')'); done(); return; }
    function step(now) {
      var k = Math.min(1, (now - t0) / ms);
      var e = k < 0.5 ? 2 * k * k : 1 - Math.pow(-2 * k + 2, 2) / 2;
      var p = path.getPointAtLength(e * len);
      pulse.setAttribute('transform', 'translate(' + p.x.toFixed(1) + ' ' + p.y.toFixed(1) + ')');
      if (k < 1) requestAnimationFrame(step); else done();
    }
    requestAnimationFrame(step);
  }

  function send(url) {
    busy = true;
    root.classList.add('sending');
    var via = route();
    chirp(4200); beak(you, true); setTimeout(function () { beak(you, false); }, 260);
    if (!via) {
      say('Nobody in between. Priya is too far away to hear you until a friend is back on the wire.');
      travel(reach, 1100, function () {
        pulse.style.opacity = 0;
        svg.querySelector('.wire-gap').classList.add('show');
        setTimeout(function () { svg.querySelector('.wire-gap').classList.remove('show'); finish(); }, 1600);
      });
      return;
    }
    say('Your voice goes to ' + via.name + "'s phone.");
    travel(via.a, 1200, function () {
      chirp(via.pitch); beak(via.el, true); via.el.classList.add('pass');
      say(via.name + "'s phone passes it on.");
      setTimeout(function () {
        beak(via.el, false); via.el.classList.remove('pass');
        travel(via.b, 1200, function () { pulse.style.opacity = 0; arrive(url); });
      }, 380);
    });
  }

  function arrive(url) {
    chirp(2200); beak(priya, true);
    bubble.classList.add('show');
    say('Priya hears you on the far side of the mountain.');
    var end = function () { beak(priya, false); bubble.classList.remove('show'); finish(); };
    if (url) {
      var a = new Audio(url);
      a.onended = end; a.onerror = end;
      a.play().catch(end);
    } else if ('speechSynthesis' in window) {
      var u = new SpeechSynthesisUtterance('hey, where are you guys?');
      u.rate = 1.05; u.pitch = 1.2;
      u.onend = end; u.onerror = end;
      speechSynthesis.cancel(); speechSynthesis.speak(u);
      setTimeout(function () { if (busy) end(); }, 4000);
    } else {
      setTimeout(end, 2200);
    }
    bubble.querySelector('text').textContent = url ? 'Priya hears you' : '\u201Chey, where are you guys?\u201D';
  }

  function finish() {
    busy = false;
    root.classList.remove('sending');
    setTimeout(function () { if (!busy && !holding) say(hint()); }, 1400);
  }

  function hint() {
    if (friends.jon.here && friends.maya.here) return 'Tap Jon to send him home, then talk again.';
    if (!friends.jon.here && friends.maya.here) return 'Now take Maya away too. Tap a post to bring a friend back.';
    if (!friends.jon.here && !friends.maya.here) return 'Tap a post to bring a friend back.';
    return 'Tap Jon\u2019s post to bring him back.';
  }

  // ---- Taking friends away ----

  Object.keys(friends).forEach(function (k) {
    var f = friends[k];
    var post = svg.querySelector('[data-post="' + k + '"]');
    function toggle(e) {
      e.preventDefault();
      if (busy) return;
      f.here = !f.here;
      f.el.classList.toggle('gone', !f.here);
      svg.querySelectorAll('[data-wire="' + k + '"]').forEach(function (w) { w.classList.toggle('slack', !f.here); });
      chirp(f.pitch);
      say(f.here ? f.name + ' is back on the wire.' : f.name + ' went home. Hold the yellow bird and talk.');
    }
    f.el.addEventListener('click', toggle);
    post.addEventListener('click', toggle);
    [f.el, post].forEach(function (n) {
      n.addEventListener('keydown', function (e) { if (e.key === 'Enter' || e.key === ' ') toggle(e); });
    });
  });

  // ---- Wiring up ----

  you.addEventListener('pointerdown', down);
  window.addEventListener('pointerup', up);
  window.addEventListener('pointercancel', up);
  you.addEventListener('contextmenu', function (e) { e.preventDefault(); });
  you.addEventListener('keydown', function (e) { if ((e.key === ' ' || e.key === 'Enter') && !e.repeat) down(e); });
  you.addEventListener('keyup', function (e) { if (e.key === ' ' || e.key === 'Enter') up(); });
  sampleBtn.addEventListener('click', function () { if (!busy && !holding) { audio(); say('Playing the sample.'); send(null); } });

  // The microphone meter and the hold limit, one frame at a time.
  (function frame() {
    if (holding) {
      if (analyser) {
        analyser.getByteTimeDomainData(levelBuf);
        var sum = 0;
        for (var i = 0; i < levelBuf.length; i++) { var x = (levelBuf[i] - 128) / 128; sum += x * x; }
        var lvl = Math.min(1, Math.sqrt(sum / levelBuf.length) * 6);
        meter.style.transform = 'scale(' + (0.6 + lvl * 0.9).toFixed(3) + ')';
      }
      if (performance.now() - holdStart > maxHold) up();
    }
    requestAnimationFrame(frame);
  })();

  window.addEventListener('pagehide', function () {
    if (stream) stream.getTracks().forEach(function (t) { t.stop(); });
    if (clip) URL.revokeObjectURL(clip);
    clip = null;
  });

  say('Hold the yellow bird and say something.');
})();
