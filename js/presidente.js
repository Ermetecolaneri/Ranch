/* IL PRESIDENTE – scenetta da cinegiornale anni '50 in bianco e nero:
   folla che marcia verso lo spettatore e acclama il Presidente, fumetti, pellicola rovinata,
   marcetta da banda di paese sintetizzata (originale). Presidente.gioca(contenitore, opzioni) → Promise */
(function () {
  'use strict';

  var FRASI = ['VIVA IL PRESIDENTE!', 'LUNGA VITA AL PRESIDENTE!', 'PRESIDENTE SEI MIO PADRE!', 'PRESIDENTE FANNE UNA!',
    'PRESIDENTE GOAT!', 'PRE-SI-DEN-TE! PRE-SI-DEN-TE!', 'TUTTI CON IL PRESIDENTE!', 'PRESIDENTE, UN AUTOGRAFO!',
    'GRAZIE PRESIDENTE!', 'IL PRESIDENTE NON SBAGLIA MAI!', 'PRESIDENTE, FACCI SOGNARE!', 'W IL PRESIDENTE!'];
  var STRISCIONI = ['W IL PRESIDENTE', 'PRESIDENTE GOAT', 'LU RANCH AMA IL PRESIDENTE', 'PRESIDENTE FANNE UNA', 'SEMPRE CON TE'];

  function rnd(a, b) { return a + Math.random() * (b - a); }
  function scegli(arr) { return arr[Math.floor(Math.random() * arr.length)]; }

  // ---------------- musica: marcetta originale in 2/4 ----------------
  var N = { C3: 130.81, D3: 146.83, E3: 164.81, F3: 174.61, G3: 196.0, A3: 220.0, B3: 246.94,
            C4: 261.63, D4: 293.66, E4: 329.63, F4: 349.23, G4: 392.0, A4: 440.0, B4: 493.88,
            C5: 523.25, D5: 587.33, E5: 659.25, F5: 698.46, G5: 783.99, A5: 880.0, B5: 987.77, C6: 1046.5, D6: 1174.66 };
  var MELODIA = [ // [nota, ottavi]
    ['G4', 1], ['C5', 1],
    ['E5', 2], ['G5', 1], ['G5', 1], ['G5', 2], ['E5', 1], ['C5', 1], ['D5', 1], ['E5', 1], ['F5', 1], ['D5', 1], ['E5', 2], ['C5', 1], ['C5', 1],
    ['E5', 2], ['G5', 1], ['G5', 1], ['A5', 2], ['G5', 1], ['F5', 1], ['E5', 1], ['D5', 1], ['C5', 1], ['D5', 1], ['C5', 3], ['G4', 1],
    ['F5', 2], ['A5', 1], ['F5', 1], ['E5', 2], ['G5', 1], ['E5', 1], ['D5', 1], ['E5', 1], ['F5', 1], ['G5', 1], ['A5', 2], ['G5', 2],
    ['F5', 2], ['A5', 1], ['C6', 1], ['B5', 2], ['G5', 2], ['A5', 1], ['B5', 1], ['C6', 1], ['D6', 1], ['C6', 4]];
  var ACCORDI = ['C', 'C', 'G', 'C', 'C', 'F', 'G', 'C', 'F', 'C', 'G', 'G', 'F', 'G', 'G', 'C'];
  var BASSI = { C: ['C3', 'G3'], F: ['F3', 'C3'], G: ['G3', 'D3'] };

  function silenzio() { // WAV di mezzo secondo di silenzio, come data URI
    var n = 4000, buf = new ArrayBuffer(44 + n), v = new DataView(buf);
    function str(o, t) { for (var i = 0; i < t.length; i++) v.setUint8(o + i, t.charCodeAt(i)); }
    str(0, 'RIFF'); v.setUint32(4, 36 + n, true); str(8, 'WAVE'); str(12, 'fmt '); v.setUint32(16, 16, true);
    v.setUint16(20, 1, true); v.setUint16(22, 1, true); v.setUint32(24, 8000, true); v.setUint32(28, 8000, true);
    v.setUint16(32, 1, true); v.setUint16(34, 8, true); str(36, 'data'); v.setUint32(40, n, true);
    for (var i = 0; i < n; i++) v.setUint8(44 + i, 128);
    var b = '', u = new Uint8Array(buf); for (var j = 0; j < u.length; j++) b += String.fromCharCode(u[j]);
    return 'data:audio/wav;base64,' + btoa(b);
  }

  function musica() {
    var AC = window.AudioContext || window.webkitAudioContext;
    if (!AC) return { ferma: function () {} };
    // iPhone: con l'interruttore silenzioso attivo Web Audio resta muto; si passa alla sessione "playback"
    try { if (navigator.audioSession) navigator.audioSession.type = 'playback'; } catch (e) {}
    var muto = null;
    try { muto = new Audio(silenzio()); muto.loop = true; muto.setAttribute('playsinline', ''); var pp = muto.play(); if (pp && pp.catch) pp.catch(function () {}); } catch (e) {}
    var ac = new AC(); if (ac.state === 'suspended') ac.resume();
    try { var sb = ac.createBufferSource(); sb.buffer = ac.createBuffer(1, 1, 22050); sb.connect(ac.destination); sb.start(0); } catch (e) {}
    var master = ac.createGain(); master.gain.value = 0.0001; master.connect(ac.destination);
    master.gain.exponentialRampToValueAtTime(0.55, ac.currentTime + 0.25);
    var ott = 60 / 118 / 2, t0 = ac.currentTime + 0.12;

    // rumore riusabile
    var buf = ac.createBuffer(1, ac.sampleRate, ac.sampleRate), d = buf.getChannelData(0);
    for (var i = 0; i < d.length; i++) d[i] = Math.random() * 2 - 1;

    function ottone(f, t, dur, vol) {
      [1, 1.004].forEach(function (det, k) {
        var o = ac.createOscillator(), g = ac.createGain(), lp = ac.createBiquadFilter();
        o.type = 'sawtooth'; o.frequency.value = f * det;
        lp.type = 'lowpass'; lp.frequency.setValueAtTime(900, t); lp.frequency.linearRampToValueAtTime(2600, t + 0.05); lp.frequency.linearRampToValueAtTime(1500, t + dur);
        g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(vol * (k ? 0.6 : 1), t + 0.03);
        g.gain.setValueAtTime(vol * (k ? 0.6 : 1) * 0.8, t + dur * 0.7); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
        o.connect(lp); lp.connect(g); g.connect(master); o.start(t); o.stop(t + dur + 0.05);
      });
    }
    function tuba(f, t, dur) {
      var o = ac.createOscillator(), g = ac.createGain();
      o.type = 'triangle'; o.frequency.value = f / 2;
      g.gain.setValueAtTime(0.0001, t); g.gain.exponentialRampToValueAtTime(0.55, t + 0.02); g.gain.exponentialRampToValueAtTime(0.0001, t + dur);
      o.connect(g); g.connect(master); o.start(t); o.stop(t + dur + 0.05);
    }
    function rullante(t, vol) {
      var s = ac.createBufferSource(), g = ac.createGain(), hp = ac.createBiquadFilter();
      s.buffer = buf; hp.type = 'highpass'; hp.frequency.value = 1800;
      g.gain.setValueAtTime(vol, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.12);
      s.connect(hp); hp.connect(g); g.connect(master); s.start(t, Math.random() * 0.5, 0.15);
    }
    function grancassa(t) {
      var o = ac.createOscillator(), g = ac.createGain();
      o.frequency.setValueAtTime(110, t); o.frequency.exponentialRampToValueAtTime(45, t + 0.15);
      g.gain.setValueAtTime(0.9, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 0.25);
      o.connect(g); g.connect(master); o.start(t); o.stop(t + 0.3);
    }
    function piatti(t) {
      var s = ac.createBufferSource(), g = ac.createGain(), hp = ac.createBiquadFilter();
      s.buffer = buf; hp.type = 'highpass'; hp.frequency.value = 5000;
      g.gain.setValueAtTime(0.35, t); g.gain.exponentialRampToValueAtTime(0.0001, t + 1.2);
      s.connect(hp); hp.connect(g); g.connect(master); s.start(t); s.stop(t + 1.3);
    }
    // folla: rumore filtrato che sale e scende
    var folla = ac.createBufferSource(), fg = ac.createGain(), bp = ac.createBiquadFilter();
    folla.buffer = buf; folla.loop = true; bp.type = 'bandpass'; bp.frequency.value = 700; bp.Q.value = 0.7;
    fg.gain.value = 0.06; folla.connect(bp); bp.connect(fg); fg.connect(master); folla.start(t0);
    var lfo = ac.createOscillator(), lg = ac.createGain(); lfo.frequency.value = 0.7; lg.gain.value = 0.03;
    lfo.connect(lg); lg.connect(fg.gain); lfo.start(t0);

    // melodia (dopo la levare)
    var t = t0, k = 0;
    MELODIA.forEach(function (n) { ottone(N[n[0]], t, n[1] * ott * 0.92, 0.11); t += n[1] * ott; });
    // basso e percussioni: la levare dura 2 ottavi, poi 16 battute da 4 ottavi
    var inizio = t0 + 2 * ott;
    piatti(inizio);
    for (var b = 0; b < 16; b++) {
      var tb = inizio + b * 4 * ott, ac2 = BASSI[ACCORDI[b]];
      tuba(N[ac2[0]], tb, ott * 0.9); tuba(N[ac2[1]], tb + 2 * ott, ott * 0.9);
      grancassa(tb);
      for (k = 0; k < 4; k++) rullante(tb + k * ott, k === 0 ? 0.35 : k === 2 ? 0.25 : 0.12);
      if (b === 15) { rullante(tb + 3.5 * ott, 0.2); piatti(tb + 4 * ott); grancassa(tb + 4 * ott); }
    }
    var fine = inizio + 16 * 4 * ott + 1.4;
    return {
      durata: fine - ac.currentTime,
      ferma: function () {
        try {
          master.gain.cancelScheduledValues(ac.currentTime);
          master.gain.setValueAtTime(master.gain.value, ac.currentTime);
          master.gain.exponentialRampToValueAtTime(0.0001, ac.currentTime + 0.6);
          setTimeout(function () { ac.close(); if (muto) { muto.pause(); muto.src = ''; } }, 800);
        } catch (e) {}
      }
    };
  }

  // ---------------- scena ----------------
  function gioca(box, opz) {
    opz = opz || {};
    var durata = opz.durata || 10500;
    return new Promise(function (fatto) {
      var dpr = Math.min(window.devicePixelRatio || 1, 2);
      var wrap = document.createElement('div');
      wrap.className = 'presidente';
      wrap.style.cssText = 'position:fixed;inset:0;z-index:60;background:#000;overflow:hidden;touch-action:none';
      var cv = document.createElement('canvas'); cv.style.cssText = 'width:100%;height:100%;display:block';
      wrap.appendChild(cv); (box || document.body).appendChild(wrap);
      var W = wrap.clientWidth, H = wrap.clientHeight;
      cv.width = W * dpr; cv.height = H * dpr;
      var x = cv.getContext('2d'); x.scale(dpr, dpr);

      var hz = H * 0.36, K = (H - hz) * 2 / 1.6;
      function px(X, z) { return W / 2 + X * K / z; }
      function py(Y, z) { return hz + (1.6 - Y) * K / z; }

      // pellicola: grana pre-generata
      var grane = [];
      for (var gi = 0; gi < 4; gi++) {
        var g = document.createElement('canvas'); g.width = g.height = 160;
        var gx = g.getContext('2d'), id = gx.createImageData(160, 160);
        for (var p = 0; p < id.data.length; p += 4) { var v = Math.random() * 255; id.data[p] = id.data[p + 1] = id.data[p + 2] = v; id.data[p + 3] = 255; }
        gx.putImageData(id, 0, 0); grane.push(g);
      }
      var vign = x.createRadialGradient(W / 2, H / 2, Math.min(W, H) * 0.25, W / 2, H / 2, Math.max(W, H) * 0.75);
      vign.addColorStop(0, 'rgba(0,0,0,0)'); vign.addColorStop(1, 'rgba(0,0,0,.85)');

      // folla
      var gente = [];
      function nuovo(z) {
        var tipo = Math.random();
        return { X: rnd(-2.7, 2.7), z: z, fase: rnd(0, 6.28), passo: rnd(5.5, 7), alt: rnd(1.6, 1.85),
          cappello: tipo < 0.55 ? 'fedora' : tipo < 0.7 ? 'coppola' : tipo < 0.85 ? 'donna' : 'nudo',
          tono: rnd(40, 95), braccio: Math.random() < 0.55, bandiera: Math.random() < 0.06 ? scegli(STRISCIONI) : null };
      }
      for (var i = 0; i < 200; i++) gente.push(nuovo(rnd(1.4, 16)));
      var massa = []; // folla lontana fitta, verso il municipio
      for (var mi = 0; mi < 260; mi++) massa.push({ X: rnd(-3.6, 3.6), z: rnd(16, 31), f: rnd(0, 6.28), c: rnd(70, 150) });
      var fumetti = [], prossimo = 900, t0 = performance.now(), ultimo = t0, finito = false;

      function persona(o, t) {
        var s = K / o.z / 1.75, bx = px(o.X, o.z), by = py(0, o.z);
        if (by < hz - 2 || s < 0.6) return;
        var haze = Math.min(1, (o.z - 1.4) / 15), c = Math.round(o.tono + haze * 110);
        var scuro = 'rgb(' + c + ',' + c + ',' + c + ')', pelle = 'rgb(' + (c + 70) + ',' + (c + 70) + ',' + (c + 70) + ')';
        var h = o.alt * s, sw = Math.sin(t / 1000 * o.passo + o.fase), bob = Math.abs(sw) * h * 0.02;
        x.save(); x.translate(bx, by - bob);
        // gambe
        x.strokeStyle = scuro; x.lineCap = 'round'; x.lineWidth = Math.max(1, h * 0.07);
        x.beginPath(); x.moveTo(-h * 0.05, -h * 0.47); x.lineTo(-h * 0.05 + sw * h * 0.1, 0);
        x.moveTo(h * 0.05, -h * 0.47); x.lineTo(h * 0.05 - sw * h * 0.1, 0); x.stroke();
        // cappotto
        x.fillStyle = scuro;
        x.beginPath(); x.moveTo(-h * 0.13, -h * 0.82); x.lineTo(h * 0.13, -h * 0.82); x.lineTo(h * 0.16, -h * 0.4); x.lineTo(-h * 0.16, -h * 0.4); x.closePath(); x.fill();
        // braccia: uno alzato che saluta, l'altro lungo il fianco o col bastone
        x.lineWidth = Math.max(1, h * 0.055);
        x.beginPath(); x.moveTo(-h * 0.12, -h * 0.78); x.lineTo(-h * 0.17 - sw * h * 0.04, -h * 0.5); x.stroke();
        if (o.bandiera) {
          x.beginPath(); x.moveTo(h * 0.12, -h * 0.78); x.lineTo(h * 0.2, -h * 0.95); x.stroke();
          x.strokeStyle = 'rgb(' + (c + 20) + ',' + (c + 20) + ',' + (c + 20) + ')'; x.lineWidth = Math.max(1, h * 0.025);
          x.beginPath(); x.moveTo(h * 0.2, -h * 0.6); x.lineTo(h * 0.2, -h * 1.5); x.stroke();
          var bw = Math.min(h * 1.5, W * 0.42), bh = bw * 0.19, wave = Math.sin(t / 300 + o.fase) * bh * 0.08;
          x.save(); x.globalAlpha = Math.max(0, Math.min(1, (o.z - 2.6) / 1.2));
          x.fillStyle = 'rgb(' + Math.min(235, c + 120) + ',' + Math.min(235, c + 120) + ',' + Math.min(230, c + 115) + ')';
          x.beginPath(); x.moveTo(h * 0.2, -h * 1.5); x.quadraticCurveTo(h * 0.2 + bw / 2, -h * 1.5 + wave, h * 0.2 + bw, -h * 1.5);
          x.lineTo(h * 0.2 + bw, -h * 1.5 + bh); x.quadraticCurveTo(h * 0.2 + bw / 2, -h * 1.5 + bh + wave, h * 0.2, -h * 1.5 + bh); x.fill();
          if (bh > 9) {
            x.fillStyle = '#111'; x.font = '900 ' + Math.round(bh * 0.55) + 'px Georgia, serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
            x.fillText(o.bandiera, h * 0.2 + bw / 2, -h * 1.5 + bh / 2 + wave / 2, bw * 0.92);
          }
          x.restore();
        } else if (o.braccio) {
          var su = Math.sin(t / 260 + o.fase) * h * 0.05;
          x.beginPath(); x.moveTo(h * 0.12, -h * 0.78); x.lineTo(h * 0.22, -h * 1.05 + su); x.stroke();
          if (o.cappello === 'fedora' && Math.sin(o.fase * 3) > 0.3) { // agita il cappello
            x.fillStyle = scuro; x.beginPath(); x.ellipse(h * 0.23, -h * 1.1 + su, h * 0.09, h * 0.03, 0, 0, 6.28); x.fill();
          } else { x.fillStyle = pelle; x.beginPath(); x.arc(h * 0.22, -h * 1.06 + su, h * 0.03, 0, 6.28); x.fill(); }
        } else { x.beginPath(); x.moveTo(h * 0.12, -h * 0.78); x.lineTo(h * 0.17 + sw * h * 0.04, -h * 0.5); x.stroke(); }
        // testa
        x.fillStyle = pelle; x.beginPath(); x.arc(0, -h * 0.9, h * 0.075, 0, 6.28); x.fill();
        if (h > 34) { // occhi e bocca spalancata che urla
          x.fillStyle = scuro;
          x.beginPath(); x.arc(-h * 0.027, -h * 0.91, h * 0.009, 0, 6.28); x.arc(h * 0.027, -h * 0.91, h * 0.009, 0, 6.28); x.fill();
          var ap = 0.6 + 0.4 * Math.abs(Math.sin(t / 180 + o.fase));
          x.beginPath(); x.ellipse(0, -h * 0.865, h * 0.022, h * 0.02 * ap, 0, 0, 6.28); x.fill();
        }
        x.fillStyle = scuro;
        if (o.cappello === 'fedora') {
          x.beginPath(); x.ellipse(0, -h * 0.955, h * 0.12, h * 0.025, 0, 0, 6.28); x.fill();
          x.fillRect(-h * 0.07, -h * 1.03, h * 0.14, h * 0.075);
        } else if (o.cappello === 'coppola') {
          x.beginPath(); x.ellipse(h * 0.02, -h * 0.96, h * 0.1, h * 0.04, -0.1, 3.14, 6.28); x.fill();
        } else if (o.cappello === 'donna') {
          x.beginPath(); x.arc(0, -h * 0.93, h * 0.085, 3.14, 6.28); x.fill();
          x.beginPath(); x.arc(0, -h * 1.0, h * 0.04, 0, 6.28); x.fill();
          x.beginPath(); x.moveTo(-h * 0.16, -h * 0.4); x.lineTo(h * 0.16, -h * 0.4); x.lineTo(h * 0.2, -h * 0.25); x.lineTo(-h * 0.2, -h * 0.25); x.fill();
        } else { x.beginPath(); x.arc(0, -h * 0.93, h * 0.078, 3.3, 6.1); x.fill(); }
        x.restore();
        o.sx = bx; o.sy = by - h * 1.05; o.h = h;
      }

      function sfondo(t) {
        // cielo
        var cg = x.createLinearGradient(0, 0, 0, hz); cg.addColorStop(0, '#5a5a5a'); cg.addColorStop(1, '#bdbdbd');
        x.fillStyle = cg; x.fillRect(0, 0, W, hz + 2);
        // strada
        var sg = x.createLinearGradient(0, hz, 0, H); sg.addColorStop(0, '#9a9a9a'); sg.addColorStop(1, '#3c3c3c');
        x.fillStyle = sg; x.fillRect(0, hz, W, H - hz);
        // pavé: linee in prospettiva
        x.strokeStyle = 'rgba(30,30,30,.35)'; x.lineWidth = 1;
        for (var X = -4; X <= 4; X += 0.8) { x.beginPath(); x.moveTo(px(X, 40), py(0, 40)); x.lineTo(px(X, 1.2), py(0, 1.2)); x.stroke(); }
        var sc = (t / 1000 * 1.3) % 1;
        for (var z = 1.2; z < 30; z *= 1.18) { var zz = z * (1 + sc * 0.18); x.beginPath(); x.moveTo(0, py(0, zz)); x.lineTo(W, py(0, zz)); x.stroke(); }
        // palazzi ai lati
        [-1, 1].forEach(function (lato) {
          for (var z = 30; z > 1.5; z -= 2.6) {
            var z2 = z - 2.4, X = lato * 4.2, alt = 5 + ((z * 7) % 3);
            var c = Math.round(70 + Math.min(1, z / 30) * 110);
            x.fillStyle = 'rgb(' + c + ',' + c + ',' + c + ')';
            x.beginPath(); x.moveTo(px(X, z), py(0, z)); x.lineTo(px(X, z2), py(0, z2)); x.lineTo(px(X, z2), py(alt, z2)); x.lineTo(px(X, z), py(alt, z)); x.closePath(); x.fill();
            x.fillStyle = 'rgba(20,20,20,.55)';
            for (var piano = 1; piano < alt - 0.5; piano += 1.4) for (var f = 0.4; f < 2.2; f += 0.9) {
              var za = z - f, zb = z - f - 0.45;
              x.beginPath(); x.moveTo(px(X, za), py(piano, za)); x.lineTo(px(X, zb), py(piano, zb)); x.lineTo(px(X, zb), py(piano + 0.8, zb)); x.lineTo(px(X, za), py(piano + 0.8, za)); x.fill();
            }
            if (z < 12 && ((z * 13) | 0) % 2) { // striscione tra le finestre
              var zs = z - 1.2;
              x.fillStyle = '#e6e6e6'; x.beginPath();
              x.moveTo(px(X, zs + 0.9), py(3.6, zs + 0.9)); x.lineTo(px(X, zs - 0.9), py(3.6, zs - 0.9)); x.lineTo(px(X, zs - 0.9), py(3.0, zs - 0.9)); x.lineTo(px(X, zs + 0.9), py(3.0, zs + 0.9)); x.fill();
            }
          }
        });
        // in fondo: il municipio col balcone e il Presidente che saluta
        var mz = 32, mx = px(-3, mz), mw = px(3, mz) - mx, mtop = py(9, mz), mbot = py(0, mz);
        x.fillStyle = '#8a8a8a'; x.fillRect(mx, mtop, mw, mbot - mtop);
        x.fillStyle = '#6e6e6e'; x.beginPath(); x.moveTo(mx - 3, mtop); x.lineTo(mx + mw / 2, mtop - mw * 0.18); x.lineTo(mx + mw + 3, mtop); x.fill();
        x.fillStyle = '#ddd'; x.beginPath(); x.arc(mx + mw / 2, mtop - mw * 0.07, mw * 0.06, 0, 6.28); x.fill();
        x.strokeStyle = '#222'; x.lineWidth = 1; x.beginPath(); x.moveTo(mx + mw / 2, mtop - mw * 0.07); x.lineTo(mx + mw / 2, mtop - mw * 0.11);
        x.moveTo(mx + mw / 2, mtop - mw * 0.07); x.lineTo(mx + mw / 2 + mw * 0.03, mtop - mw * 0.06); x.stroke();
        var bal = py(4.2, mz);
        x.fillStyle = '#555'; x.fillRect(mx + mw * 0.3, bal, mw * 0.4, (mbot - mtop) * 0.06);
        x.fillStyle = '#e8e8e8'; x.fillRect(mx + mw * 0.15, py(6.6, mz), mw * 0.7, (mbot - mtop) * 0.12);
        x.fillStyle = '#111'; x.font = '900 ' + Math.max(7, (mbot - mtop) * 0.085) + 'px Georgia, serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
        x.fillText('W IL PRESIDENTE', mx + mw / 2, py(6.6, mz) + (mbot - mtop) * 0.06, mw * 0.66);
        var ph = (mbot - mtop) * 0.2, pxx = mx + mw / 2, pyy = bal;
        x.fillStyle = '#1a1a1a';
        x.fillRect(pxx - ph * 0.12, pyy - ph * 0.75, ph * 0.24, ph * 0.5);
        x.beginPath(); x.arc(pxx, pyy - ph * 0.85, ph * 0.1, 0, 6.28); x.fill();
        var sal = Math.sin(t / 220) * 0.5;
        x.strokeStyle = '#1a1a1a'; x.lineWidth = Math.max(1.2, ph * 0.07);
        x.beginPath(); x.moveTo(pxx + ph * 0.1, pyy - ph * 0.7); x.lineTo(pxx + ph * (0.25 + sal * 0.1), pyy - ph * 1.05); x.stroke();
        x.fillStyle = 'rgba(255,255,255,.25)'; x.beginPath(); x.arc(pxx, pyy - ph * 0.5, ph * 1.4, 0, 6.28); x.fill();
      }

      function massaLontana(t) {
        massa.forEach(function (m) {
          var s = K / m.z / 1.75, h = 1.7 * s, bx = px(m.X, m.z), by = py(0, m.z) - Math.abs(Math.sin(t / 160 + m.f)) * h * 0.04;
          var c = Math.round(m.c + 60); x.fillStyle = 'rgb(' + c + ',' + c + ',' + c + ')';
          x.fillRect(bx - h * 0.14, by - h * 0.8, h * 0.28, h * 0.8);
          x.beginPath(); x.arc(bx, by - h * 0.9, h * 0.09, 0, 6.28); x.fill();
          if (Math.sin(m.f * 5) > 0.4) { x.fillRect(bx + h * 0.12, by - h * 1.15 + Math.sin(t / 250 + m.f) * h * 0.05, h * 0.06, h * 0.35); }
        });
      }

      function fumetto(f, t) {
        var a = Math.min(1, (t - f.da) / 160), fuori = t > f.a - 200 ? Math.max(0, (f.a - t) / 200) : 1;
        var sc = (0.6 + 0.4 * a) * fuori, solo = t < -1e8;
        var o = f.chi, fs = Math.max(13, Math.min(22, o.h * 0.16));
        x.save(); x.font = '900 ' + fs + 'px "Arial Black", Impact, sans-serif';
        var w = Math.min(W * 0.7, x.measureText(f.testo).width * 1.2 + fs * 1.8), righe = [], parole = f.testo.split(' '), r = '';
        parole.forEach(function (p) { var prova = r ? r + ' ' + p : p; if (x.measureText(prova).width > w * 0.78 - fs * 0.6 && r) { righe.push(r); r = p; } else r = prova; });
        righe.push(r);
        var hb = righe.length * fs * 1.15 + fs * 1.5;
        var cx = f.cx, cy = f.cy;
        if (cx == null) {
          cx = Math.max(w / 2 + 6, Math.min(W - w / 2 - 6, o.sx + (o.sx < W / 2 ? w * 0.25 : -w * 0.25)));
          cy = Math.max(hb / 2 + 8, o.sy - hb / 2 - fs * 1.4);
          f.cx = cx; f.cy = cy; f.w = w; f.hb = hb;
        }
        if (solo || sc <= 0) { x.restore(); return; }
        x.translate(cx, cy); x.scale(sc, sc); x.rotate(f.rot);
        x.fillStyle = '#fff'; x.strokeStyle = '#000'; x.lineWidth = 3;
        x.beginPath(); x.ellipse(0, 0, w / 2, hb / 2, 0, 0, 6.28); x.fill(); x.stroke();
        x.beginPath(); var qx = Math.max(-fs * 1.6, Math.min(fs * 1.6, (o.sx - cx) * 0.5)), qy = hb / 2 + fs * 1.1;
        x.moveTo(-fs * 0.4, hb / 2 - 3); x.lineTo(qx, qy); x.lineTo(fs * 0.4, hb / 2 - 3); x.fill(); x.stroke();
        x.fillStyle = '#fff'; x.fillRect(-fs * 0.38, hb / 2 - 5, fs * 0.76, 5);
        x.fillStyle = '#000'; x.textAlign = 'center'; x.textBaseline = 'middle';
        righe.forEach(function (rr, k) { x.fillText(rr, 0, (k - (righe.length - 1) / 2) * fs * 1.15); });
        x.restore();
      }

      function cartello(t, titolo, sotto, a) {
        x.fillStyle = 'rgba(0,0,0,' + a + ')'; x.fillRect(0, 0, W, H);
        x.save(); x.globalAlpha = a;
        var bw = Math.min(W * 0.86, 420), bh = bw * 0.62, bx = (W - bw) / 2, by = (H - bh) / 2;
        x.strokeStyle = '#ddd'; x.lineWidth = 3; x.strokeRect(bx, by, bw, bh);
        x.lineWidth = 1; x.strokeRect(bx + 8, by + 8, bw - 16, bh - 16);
        [[bx, by], [bx + bw, by], [bx, by + bh], [bx + bw, by + bh]].forEach(function (q) { x.fillStyle = '#ddd'; x.beginPath(); x.arc(q[0], q[1], 6, 0, 6.28); x.fill(); });
        x.fillStyle = '#eee'; x.textAlign = 'center'; x.textBaseline = 'middle';
        x.font = 'italic 600 ' + Math.round(bw * 0.055) + 'px Georgia, serif'; x.fillText(sotto[0], W / 2, by + bh * 0.22);
        x.font = '900 ' + Math.round(bw * 0.12) + 'px Georgia, serif'; x.fillText(titolo, W / 2, by + bh * 0.5, bw * 0.9);
        x.font = 'italic 600 ' + Math.round(bw * 0.05) + 'px Georgia, serif'; x.fillText(sotto[1], W / 2, by + bh * 0.78);
        x.restore();
      }

      function pellicola(t) {
        var g = grane[(t / 40 | 0) % 4];
        x.save(); x.globalAlpha = 0.13; x.globalCompositeOperation = 'overlay';
        var ox = -Math.random() * 160, oy = -Math.random() * 160;
        for (var a = ox; a < W; a += 160) for (var b = oy; b < H; b += 160) x.drawImage(g, a, b);
        x.restore();
        if (Math.random() < 0.5) { x.strokeStyle = 'rgba(230,230,230,' + rnd(0.15, 0.45) + ')'; x.lineWidth = rnd(0.5, 1.5); var sxx = rnd(0, W); x.beginPath(); x.moveTo(sxx, 0); x.lineTo(sxx + rnd(-6, 6), H); x.stroke(); }
        if (Math.random() < 0.25) { x.fillStyle = 'rgba(0,0,0,.6)'; x.beginPath(); x.arc(rnd(0, W), rnd(0, H), rnd(1, 4), 0, 6.28); x.fill(); }
        if (Math.random() < 0.15) { x.fillStyle = 'rgba(255,255,255,.5)'; x.beginPath(); x.arc(rnd(0, W), rnd(0, H), rnd(1, 2.5), 0, 6.28); x.fill(); }
        x.fillStyle = 'rgba(0,0,0,' + rnd(0.02, 0.14) + ')'; x.fillRect(0, 0, W, H);
        x.fillStyle = vign; x.fillRect(0, 0, W, H);
      }

      var m = opz.muto ? { ferma: function () {} } : musica();

      function frame(ora) {
        if (finito) return;
        var t = ora - t0, dt = Math.min(50, ora - ultimo); ultimo = ora;
        x.save(); x.translate(rnd(-1.2, 1.2), rnd(-1.2, 1.2));
        sfondo(t);
        // la folla avanza
        gente.forEach(function (o) { o.z -= dt / 1000 * 1.25; if (o.z < 1.35) { var n = nuovo(rnd(15, 17)); for (var k in n) o[k] = n[k]; } });
        massaLontana(t);
        gente.sort(function (a, b) { return b.z - a.z; });
        gente.forEach(function (o) { persona(o, t); });
        // fumetti
        if (t > prossimo && t < durata - 1600) {
          var vicini = gente.filter(function (o) { return o.z < 6 && o.z > 1.8 && !o.bandiera; });
          if (vicini.length && fumetti.length < 3) {
            var nf = { chi: scegli(vicini), testo: scegli(FRASI.filter(function (q) { return !fumetti.some(function (f) { return f.testo === q; }); })), da: t, a: t + 1700, rot: rnd(-0.06, 0.06) };
            fumetto(nf, -1e9); // calcola posizione senza disegnare
            var urta = fumetti.some(function (f) { return f.cx != null && Math.abs(f.cx - nf.cx) < (f.w + nf.w) / 2 && Math.abs(f.cy - nf.cy) < (f.hb + nf.hb) / 2 + 10; });
            if (!urta) fumetti.push(nf);
          }
          prossimo = t + rnd(450, 800);
        }
        fumetti = fumetti.filter(function (f) { return t < f.a; });
        fumetti.forEach(function (f) { fumetto(f, t); });
        // titolo in sovrimpressione
        if (t > 1800 && t < durata - 1500) {
          var ta = Math.min(1, (t - 1800) / 400);
          x.save(); x.globalAlpha = ta; x.fillStyle = 'rgba(0,0,0,.55)'; x.fillRect(0, H - 74, W, 50);
          x.fillStyle = '#f2f2f2'; x.font = '900 26px Georgia, serif'; x.textAlign = 'center'; x.textBaseline = 'middle';
          x.fillText('★ IL PRESIDENTE ★', W / 2, H - 49); x.restore();
        }
        x.restore();
        // cartelli di apertura e chiusura
        if (t < 1700) cartello(t, 'LU RANCH', ['Il Cinegiornale del', 'presenta'], t < 1300 ? 1 : 1 - (t - 1300) / 400);
        if (t > durata - 1500) cartello(t, 'IL PRESIDENTE', ['Bonus', opz.sottotitolo || 'il popolo ha parlato'], Math.min(1, (t - (durata - 1500)) / 300));
        pellicola(t);
        if (t >= durata) return chiudi();
        requestAnimationFrame(frame);
      }
      function chiudi() {
        if (finito) return; finito = true; m.ferma();
        wrap.style.transition = 'opacity .35s'; wrap.style.opacity = '0';
        setTimeout(function () { wrap.remove(); fatto(); }, 380);
      }
      wrap.addEventListener('click', function () { if (performance.now() - t0 > 1200) chiudi(); });
      requestAnimationFrame(frame);
    });
  }

  window.Presidente = { gioca: gioca, musica: musica };
})();
