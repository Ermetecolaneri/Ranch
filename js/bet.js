// Ranch Bet: questionario iniziale, griglia dei piloti con rating e quote, gestione admin.
window.Bet = (function () {
  var esc = UI.esc;

  // Domande dirette: risposta 0..4 (la 6 ammette "preferisco non dirlo" = null)
  var DOMANDE = [
    { t: 'Da quanti anni guidi moto da cross o enduro?', r: ['Mai', 'Meno di 1 anno', '1–3 anni', '3–10 anni', 'Più di 10 anni'] },
    { t: 'Quante uscite in moto hai fatto negli ultimi 12 mesi?', r: ['Nessuna', '1–5', '6–15', '16–40', 'Più di 40'] },
    { t: 'Quanta esperienza hai su sterrato e salti?', r: ['Nessuna', 'Qualche giro', 'Me la cavo', 'Buona', 'Ci vivo sopra'] },
    { t: 'Quante gare, track day o corsi hai fatto?', r: ['Mai', '1', '2–5', '6–15', 'Più di 15'] },
    { t: 'Quanto reggi a manetta senza mollare?', r: ['2 minuti e muoio', '5 minuti', '10 minuti', 'Un quarto d’ora', 'Anche un’ora'] },
    { t: 'Quanto pesi con l’attrezzatura addosso?', r: ['Oltre 100 kg', '90–100 kg', '80–90 kg', '70–80 kg', 'Sotto i 70 kg'], salta: 'Preferisco non dirlo' },
    { t: 'Alla Parente, in discesa: come la fai?', r: ['Freno tutto', 'Prudente', 'Normale', 'Spingo', 'Giù a tutta'] }
  ];
  var GIUDIZI = [[2, 'Nettamente'], [1, 'Un po’'], [0, 'Pari'], [-1, 'Un po’'], [-2, 'Nettamente']];
  // due livelli per ogni testa a testa
  var LIVELLI = [
    { t: 'giro', icona: '⚡', titolo: 'Tempo secco', domanda: 'Chi fa il giro più veloce?' },
    { t: 'passo', icona: '🏁', titolo: 'Passo gara', domanda: 'Chi tiene il ritmo più a lungo?' }
  ];

  function nome1(s) { return esc(String(s.nome || '').split(' ')[0]); }
  function num(x, dec) { return (Number(x) || 0).toLocaleString('it-IT', { minimumFractionDigits: dec || 0, maximumFractionDigits: dec || 0 }); }

  // probabilità di vittoria contro tutti (forza = 10^(rating/400)) e quota senza banco = 1/p
  function conQuote(soci) {
    var tot = soci.reduce(function (t, s) { return t + Math.pow(10, s.rating / 400); }, 0);
    soci.forEach(function (s) { s.p = Math.pow(10, s.rating / 400) / tot; s.quota = 1 / s.p; });
    return soci;
  }
  function pTesta(a, b) { return 1 / (1 + Math.pow(10, (b.rating - a.rating) / 400)); }

  // ================================================================ pagina principale
  function mostra(view, sub, ctx) {
    if (!ctx.k || !ctx.me) { view.innerHTML = '<p class="muted pad">Apri l’app dal tuo link personale per usare Ranch Bet.</p>'; return; }
    if (sub === 'questionario') return questionario(view, ctx);
    view.innerHTML = UI.caricamento();
    Promise.all([
      RanchAPI.betScommesseVisibile(ctx.k).catch(function () { return false; }),
      RanchAPI.betSlotVisibile ? RanchAPI.betSlotVisibile(ctx.k).catch(function () { return false; }) : false
    ]).then(function (v) {
      var vis = v[0], slot = v[1];
      var schede = [['griglia', 'Griglia']];
      if (vis) schede.push(['scommesse', 'Scommesse'], ['premi', 'Premi']);
      if (slot) schede.push(['slot', '🎰 Slot']);
      var tab = schede.some(function (t) { return t[0] === sub; }) ? sub : 'griglia';
      var nav = schede.length > 1 ? '<nav class="sottoschede">' + schede.map(function (t) {
        return '<a href="#/bet/' + t[0] + '"' + (t[0] === tab ? ' class="attiva" aria-current="page"' : '') + '>' + t[1] + '</a>';
      }).join('') + '</nav>' : '';
      if (tab === 'griglia') return paginaGriglia(view, ctx, nav);
      view.innerHTML = '<div class="bet-testa"><h1>Ranch Bet</h1></div>' + nav + '<div id="bet-corpo"></div>';
      var corpo = view.querySelector('#bet-corpo');
      if (tab === 'scommesse') BetScommesse.mostra(corpo, ctx, function () { mostra(view, 'scommesse', ctx); });
      else if (tab === 'premi') BetScommesse.premi(corpo, ctx);
      else slotMacchina(corpo, ctx);
    });
  }

  // la slot vive in una pagina a parte (grafica, animazioni e blocco dello zoom tutti suoi)
  var altezzaSlot = null;
  function slotMacchina(el, ctx) {
    el.innerHTML = '<iframe class="slot-frame" title="Lu Ranch Slot" allow="autoplay" src="slot.html?v=89&k=' + encodeURIComponent(ctx.k) + '"></iframe>';
    var fr = el.querySelector('iframe');
    if (altezzaSlot) window.removeEventListener('message', altezzaSlot);
    altezzaSlot = function (e) {
      if (!e.data || e.source !== fr.contentWindow) return;
      if (e.data.tipo === 'slot-altezza' && e.data.h) fr.style.height = Math.ceil(e.data.h) + 'px';
    };
    window.addEventListener('message', altezzaSlot);
  }

  function paginaGriglia(view, ctx, nav) {
    Promise.all([
      RanchAPI.betGriglia(ctx.k),
      RanchAPI.betQuestionario(ctx.k).catch(function () { return null; })
    ]).then(function (r) {
      var g = r[0], q = r[1];
      view.innerHTML =
        '<div class="bet-testa"><h1>Ranch Bet</h1>' +
          (g.fase === 'test' ? '<span class="badge bet-test">Test · visibile solo ai tester</span>' : '') + '</div>' + nav +
        boxQuestionario(q) +
        '<section id="bet-griglia"></section>' +
        (ctx.me.admin ? '<section class="riquadro" id="bet-admin"></section>' : '');
      griglia(view.querySelector('#bet-griglia'), g, ctx);
      if (ctx.me.admin) admin(view.querySelector('#bet-admin'), ctx, view);
    }).catch(function (e) { view.innerHTML = UI.errore(e); });
  }

  function risposteDate(q) {
    return Object.keys(q.dirette).length + q.h2h.length + (q.pronostico ? 1 : 0);
  }
  function risposteAttese(q) { var n = q.soci.length - 1; return 7 + n * (n - 1) + 1; }

  function boxQuestionario(q) {
    if (!q || q.stato !== 'aperto') return '';
    var fatte = risposteDate(q), tot = risposteAttese(q);
    var scad = q.scadenza ? '<p class="muted small">Chiude il ' + UI.data(q.scadenza) + '</p>' : '';
    if (q.inviato) {
      return '<div class="riquadro bet-q fatto"><b>Questionario inviato</b> il ' + UI.data(q.inviato) +
        '<p class="muted small">Hanno risposto ' + q.inviati + ' soci su ' + q.totali + '. Le quote escono alla chiusura.</p>' + scad + '</div>';
    }
    return '<div class="riquadro bet-q"><b>Questionario iniziale</b>' +
      '<p class="small">Serve a calcolare le quote di partenza: 7 domande su di te, i testa a testa tra gli altri soci (tempo secco e passo gara) e un pronostico. ' +
      'Le tue risposte restano riservate.</p>' +
      '<div class="barra"><span style="width:' + Math.round(fatte / tot * 100) + '%"></span></div>' +
      '<p class="muted small">' + fatte + ' risposte su ' + tot + ' · hanno già inviato ' + q.inviati + ' su ' + q.totali + '</p>' + scad +
      '<a class="btn primario" href="#/bet/questionario">' + (fatte ? 'Continua' : 'Compila il questionario') + '</a></div>';
  }

  // ================================================================ griglia
  function griglia(el, g, ctx) {
    if (!g.soci.length) {
      el.innerHTML = '<div class="vuoto"><p><b>Griglia in arrivo</b></p><p class="muted small">Rating e quote dei piloti escono alla chiusura del questionario.</p></div>';
      return;
    }
    var soci = conQuote(g.soci), mioId = ctx.me && ctx.me.id;
    var popolo = soci.slice().sort(function (a, b) { return b.voti - a.voti; })[0];
    var su = soci.slice().sort(function (a, b) { return b.delta - a.delta; })[0];
    var ego = soci.filter(function (s) { return s.auto != null; }).sort(function (a, b) { return (b.auto - b.gruppo) - (a.auto - a.gruppo); })[0];
    el.innerHTML =
      (g.anteprima ? '<p class="bet-anteprima small">Anteprima calcolata sulle risposte di ora: gli altri la vedranno solo alla chiusura.</p>' : '') +
      '<div class="kpi-griglia">' +
        kpi('🏆 Favorito', soci[0], 'quota ' + num(soci[0].quota, 2)) +
        (popolo && popolo.voti ? kpi('📣 Favorito del popolo', popolo, popolo.voti + (popolo.voti === 1 ? ' voto' : ' voti')) : '') +
        (su && su.delta > 0 ? kpi('📈 In crescita', su, '+' + num(su.delta)) : '') +
        (ego ? kpi('🦚 Più ego', ego, (ego.auto - ego.gruppo >= 0 ? '+' : '') + num(ego.auto - ego.gruppo)) : '') +
      '</div>' +
      '<div class="bet-tabella">' +
        '<div class="bet-riga bet-intesta"><span>#</span><span></span><span>Pilota</span><span class="n">Rating</span><span class="n">Quota</span><span class="n">Trend</span></div>' +
        soci.map(function (s, i) {
          var d = Math.round(s.delta);
          return '<button type="button" class="bet-riga' + (s.id === mioId ? ' io' : '') + '" data-id="' + esc(s.id) + '">' +
            '<span class="pos-n">' + (i + 1) + '</span>' + UI.avatar(s, 32) +
            '<span class="bet-nome">' + esc(s.nome) + (i === 0 ? ' 👑' : '') +
              '<span class="sotto-voce">' + (d > 0 ? '<span class="pos">▲ ' + d + '</span>' : d < 0 ? '<span class="neg">▼ ' + (-d) + '</span>' : '= ') +
              ' · ' + Math.round(s.p * 100) + '%' + '</span></span>' +
            '<span class="n"><b>' + num(s.rating) + '</b></span>' +
            '<span class="n">' + num(s.quota, 2) + '</span>' +
            '<span class="n">' + linea(s.storico) + '</span></button>';
        }).join('') +
      '</div>' +
      '<p class="muted small">Rating stile Elo: 200 punti di differenza ≈ 76% di vittoria nel testa a testa. Quota = vittoria contro tutti, senza banco. Tocca un pilota per la sua scheda.</p>';
    el.querySelectorAll('.bet-riga[data-id]').forEach(function (b) {
      b.addEventListener('click', function () {
        var s = soci.filter(function (x) { return x.id === b.getAttribute('data-id'); })[0];
        schedaPilota(s, soci);
      });
    });
  }

  function kpi(etichetta, s, sotto) {
    return '<div class="metrica bet-kpi"><span>' + etichetta + '</span><strong>' + UI.avatar(s, 24) + ' ' + nome1(s) + '</strong>' +
      '<span class="muted small">' + sotto + '</span></div>';
  }

  // andamento del rating: linea piccola (servono almeno 2 punti)
  function linea(storico, w, h) {
    w = w || 48; h = h || 20;
    var v = (storico || []).map(function (x) { return Number(x.rating); });
    if (v.length < 2) return '<span class="muted">—</span>';
    var mn = Math.min.apply(null, v), mx = Math.max.apply(null, v), sp = mx - mn || 1;
    var pts = v.map(function (y, i) { return (i * (w - 2) / (v.length - 1) + 1).toFixed(1) + ',' + (h - 2 - (y - mn) / sp * (h - 4)).toFixed(1); }).join(' ');
    var su = v[v.length - 1] >= v[0];
    return '<svg width="' + w + '" height="' + h + '" aria-hidden="true"><polyline points="' + pts + '" fill="none" stroke="' +
      (su ? 'var(--accent)' : 'var(--muted)') + '" stroke-width="1.6" stroke-linejoin="round"/></svg>';
  }

  function schedaPilota(s, soci) {
    var egoV = s.auto != null ? s.auto - s.gruppo : null;
    var altri = soci.filter(function (x) { return x.id !== s.id; });
    var w = document.createElement('div');
    w.className = 'modal-bg';
    w.innerHTML = '<div class="modal" role="dialog" aria-modal="true" aria-label="Scheda di ' + esc(s.nome) + '">' +
      '<div class="bet-scheda-testa">' + UI.avatar(s, 56) + '<div><h2>' + esc(s.nome) + '</h2>' + UI.numero(s, 30) + '</div></div>' +
      '<div class="kpi-griglia">' +
        '<div class="metrica"><span>Rating</span><strong>' + num(s.rating) + '</strong></div>' +
        '<div class="metrica"><span>Quota titolo</span><strong>' + num(s.quota, 2) + '</strong><span class="muted small">' + Math.round(s.p * 100) + '% di vincere</span></div>' +
        (s.gruppo != null ? '<div class="metrica"><span>Voto del gruppo</span><strong>' + num(s.gruppo) + '</strong></div>' : '') +
        (s.auto != null ? '<div class="metrica"><span>Autostima</span><strong>' + num(s.auto) + '</strong></div>' : '') +
        (egoV != null ? '<div class="metrica"><span>Indice ego</span><strong>' + (egoV >= 0 ? '+' : '') + num(egoV) + '</strong><span class="muted small">' +
          (egoV > 40 ? 'si sopravvaluta' : egoV < -40 ? 'troppo modesto' : 'si vede com’è') + '</span></div>' : '') +
        '<div class="metrica"><span>Pronostici</span><strong>' + (s.voti || 0) + '</strong><span class="muted small">lo danno vincente</span></div>' +
      '</div>' +
      ((s.storico || []).length > 1 ? '<h2>Andamento</h2>' + linea(s.storico, 320, 60) : '') +
      '<h2>Testa a testa</h2><ul class="bet-h2h-lista">' + altri.map(function (o) {
        var p = Math.round(pTesta(s, o) * 100);
        return '<li>' + UI.avatar(o, 24) + '<span>' + nome1(o) + '</span>' +
          '<span class="bet-barra"><span style="width:' + p + '%"></span></span><b>' + p + '%</b></li>';
      }).join('') + '</ul>' +
      '<div class="azioni"><button type="button" class="btn" data-a="no">Chiudi</button></div></div>';
    document.body.appendChild(w);
    w.addEventListener('click', function (e) {
      if (e.target === w || (e.target.getAttribute && e.target.getAttribute('data-a') === 'no')) w.remove();
    });
  }

  // ================================================================ questionario (un passo per schermata)
  function questionario(view, ctx) {
    view.innerHTML = UI.caricamento();
    RanchAPI.betQuestionario(ctx.k).then(function (q) {
      if (q.inviato || q.stato !== 'aperto') { location.hash = '#/bet'; return; }
      var io = q.io, altri = q.soci.filter(function (s) { return s.id !== io; });
      var perId = {}; q.soci.forEach(function (s) { perId[s.id] = s; });
      var h2h = {}; q.h2h.forEach(function (x) { h2h[x.a + '|' + x.b + '|' + x.t] = x.v; });
      function chiave(c, t) { return c.a.id + '|' + c.b.id + '|' + t; }

      // passi: 7 domande, tutte le coppie (ordine mescolato in modo stabile), pronostico, riepilogo
      var coppie = [];
      for (var i = 0; i < altri.length; i++) for (var j = i + 1; j < altri.length; j++) {
        var a = altri[i].id < altri[j].id ? altri[i] : altri[j], b = a === altri[i] ? altri[j] : altri[i];
        coppie.push({ a: a, b: b, ord: hash(io + a.id + b.id) });
      }
      coppie.sort(function (x, y) { return x.ord - y.ord; });
      var passi = [];
      DOMANDE.forEach(function (d, i) { passi.push({ tipo: 'd', n: i + 1 }); });
      coppie.forEach(function (c) { passi.push({ tipo: 'h', c: c }); });
      passi.push({ tipo: 'p' });
      passi.push({ tipo: 'fine' });

      function fatto(p) {
        if (p.tipo === 'd') return String(p.n) in q.dirette;
        if (p.tipo === 'h') return LIVELLI.every(function (l) { return chiave(p.c, l.t) in h2h; });
        if (p.tipo === 'p') return !!q.pronostico;
        return false;
      }
      var at = 0;
      while (at < passi.length - 1 && fatto(passi[at])) at++;

      function salva(promessa, poi, resta) {
        view.querySelectorAll('button').forEach(function (b) { b.disabled = true; });
        promessa.then(function () { poi(); if (!resta || !resta()) at++; disegna(); })
          .catch(function (e) { UI.toast(e && e.utente ? e.message : 'Non salvato. Riprova.'); disegna(); });
      }

      function disegna() {
        var p = passi[at], tot = passi.length - 1;
        var testa = '<div class="bet-q-testa"><a class="indietro" href="#/bet">← Ranch Bet</a>' +
          '<span class="muted small">' + Math.min(at + 1, tot) + ' / ' + tot + '</span></div>' +
          '<div class="barra"><span style="width:' + Math.round(Math.min(at, tot) / tot * 100) + '%"></span></div>';
        var corpo = '', piede = at > 0 ? '<button type="button" class="link bet-indietro">← Indietro</button>' : '';

        if (p.tipo === 'd') {
          var d = DOMANDE[p.n - 1], cur = q.dirette[String(p.n)];
          corpo = '<p class="bet-sezione">Su di te · ' + p.n + ' di 7</p><h2 class="bet-domanda">' + esc(d.t) + '</h2>' +
            '<div class="bet-scelte">' + d.r.map(function (t, v) {
              return '<button type="button" class="btn bet-scelta' + (cur === v ? ' sel' : '') + '" data-v="' + v + '">' + esc(t) + '</button>';
            }).join('') + (d.salta ? '<button type="button" class="btn bet-scelta salta' + (String(p.n) in q.dirette && cur === null ? ' sel' : '') +
              '" data-v="">' + esc(d.salta) + '</button>' : '') + '</div>';
        } else if (p.tipo === 'h') {
          var c = p.c;
          var nh = passi.indexOf(p) - 6;
          corpo = '<p class="bet-sezione">Testa a testa · ' + nh + ' di ' + coppie.length + '</p>' +
            '<div class="bet-duello"><div>' + UI.avatar(c.a, 56) + '<b>' + esc(c.a.nome) + '</b></div><span class="bet-vs">VS</span>' +
              '<div>' + UI.avatar(c.b, 56) + '<b>' + esc(c.b.nome) + '</b></div></div>' +
            LIVELLI.map(function (l) {
              var v0 = h2h[chiave(c, l.t)];
              return '<div class="bet-livello"><h2 class="bet-domanda-liv">' + l.icona + ' ' + esc(l.titolo) + ' <span class="muted small">' + esc(l.domanda) + '</span></h2>' +
                '<div class="bet-giudizi">' + GIUDIZI.map(function (g) {
                  var chi = g[0] > 0 ? nome1(c.a) : g[0] < 0 ? nome1(c.b) : '';
                  return '<button type="button" class="btn bet-giudizio g' + (g[0] + 2) + (v0 === g[0] ? ' sel' : '') + '" data-t="' + l.t + '" data-v="' + g[0] + '">' +
                    esc(g[1]) + (chi ? '<br><b>' + chi + '</b>' : '') + '</button>';
                }).join('') + '</div></div>';
            }).join('');
        } else if (p.tipo === 'p') {
          corpo = '<p class="bet-sezione">Pronostico</p><h2 class="bet-domanda">Chi vince il primo campionato?</h2>' +
            '<p class="muted small">Non conta nel rating: serve a scoprire il favorito del popolo. Puoi votare anche te stesso.</p>' +
            '<div class="bet-pronostico">' + q.soci.map(function (s) {
              return '<button type="button" class="btn bet-scelta' + (q.pronostico === s.id ? ' sel' : '') + '" data-id="' + esc(s.id) + '">' +
                UI.avatar(s, 28) + ' ' + esc(s.nome) + (s.id === io ? ' <em class="muted">(tu)</em>' : '') + '</button>';
            }).join('') + '</div>';
        } else {
          var mancano = passi.filter(function (x) { return x.tipo !== 'fine' && !fatto(x); }).length;
          corpo = '<h2 class="bet-domanda">' + (mancano ? 'Mancano ' + mancano + ' risposte' : 'Tutto pronto') + '</h2>' +
            (mancano ? '<p class="small">Torna indietro per completarle.</p>'
                     : '<p class="small">Quando invii, le risposte si bloccano e non potrai più cambiarle. Nessuno vedrà cosa hai risposto: si vedono solo i risultati.</p>' +
                       '<button type="button" class="btn primario bet-invia">Invia definitivo</button>');
        }
        view.innerHTML = '<div class="bet-wizard">' + testa + '<div class="bet-passo">' + corpo + '</div><div class="bet-piede">' + piede + '</div></div>';

        var ind = view.querySelector('.bet-indietro');
        if (ind) ind.addEventListener('click', function () { at--; disegna(); });
        if (p.tipo === 'd') view.querySelectorAll('.bet-scelta').forEach(function (b) {
          b.addEventListener('click', function () {
            var v = b.getAttribute('data-v') === '' ? null : Number(b.getAttribute('data-v'));
            salva(RanchAPI.betSalvaDiretta(ctx.k, p.n, v), function () { q.dirette[String(p.n)] = v; });
          });
        });
        if (p.tipo === 'h') view.querySelectorAll('.bet-giudizio').forEach(function (b) {
          b.addEventListener('click', function () {
            var v = Number(b.getAttribute('data-v')), t = b.getAttribute('data-t');
            salva(RanchAPI.betSalvaH2h(ctx.k, p.c.a.id, p.c.b.id, t, v), function () { h2h[chiave(p.c, t)] = v; },
              function () { return !fatto(p); });   // resta sulla coppia finché non hai risposto a entrambi i livelli
          });
        });
        if (p.tipo === 'p') view.querySelectorAll('.bet-scelta').forEach(function (b) {
          b.addEventListener('click', function () {
            var id = b.getAttribute('data-id');
            salva(RanchAPI.betSalvaPronostico(ctx.k, id), function () { q.pronostico = id; });
          });
        });
        var inv = view.querySelector('.bet-invia');
        if (inv) inv.addEventListener('click', function () {
          inv.disabled = true;
          RanchAPI.betInvia(ctx.k).then(function () { UI.toast('Questionario inviato'); location.hash = '#/bet'; })
            .catch(function (e) { inv.disabled = false; UI.toast(e && e.utente ? e.message : 'Invio non riuscito. Riprova.'); });
        });
        window.scrollTo(0, 0);
      }
      disegna();
    }).catch(function (e) { view.innerHTML = UI.errore(e); });
  }
  function hash(s) { var h = 0; for (var i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) >>> 0; return h; }

  // ================================================================ admin
  function admin(el, ctx, view) {
    el.innerHTML = '<p class="muted small">Caricamento…</p>';
    RanchAPI.betAdmin(ctx.k).then(function (a) { disegnaAdmin(el, a, ctx, view); })
      .catch(function (e) { el.innerHTML = UI.errore(e); });
  }
  function disegnaAdmin(el, a, ctx, view) {
    var inviati = a.soci.filter(function (s) { return s.inviato; }).length;
    var test = a.fase === 'test';
    el.innerHTML = '<h2 style="margin-top:0">Admin · Ranch Bet</h2>' +
      '<p class="small">Fase <b>' + (test ? 'test (visibile a te e ai tester)' : 'pubblica') + '</b> · questionario <b>' + a.stato + '</b>' +
        (a.scadenza ? ' · scade il ' + UI.data(a.scadenza) : '') + '</p>' +
      '<p class="muted small">Inviati ' + inviati + ' su ' + a.soci.length + '</p>' +
      '<ul class="righe-admin bet-adm-soci">' + a.soci.map(function (s) {
        return '<li>' + UI.avatar(s, 24) + '<span>' + esc(s.nome) + '</span><span class="muted small">' +
          (s.inviato ? '✅ inviato' : s.risposte + '/' + a.attese) + '</span></li>';
      }).join('') + '</ul>' +
      '<div class="riga-btn">' +
        (test && a.stato === 'aperto' ? '<button type="button" class="btn" data-az="simula">Simula le risposte degli altri</button>' : '') +
        (a.stato === 'aperto' ? '<button type="button" class="btn primario" data-az="chiudi">Chiudi e calcola le quote</button>' : '') +
        (test && a.stato === 'chiuso' ? '<button type="button" class="btn" data-az="riapri">Riapri</button>' : '') +
        (test ? '<button type="button" class="btn" data-az="azzera">Azzera il test</button>' : '') +
        (test ? '<button type="button" class="btn" data-az="pubblica">Pubblica a tutti…</button>' : '') +
        '<button type="button" class="btn bet-prova">🔔 Prova la notifica</button>' +
      '</div>' +
      '<p class="muted small">Gli avvisi arrivano solo come notifica dell’app: all’apertura, 2 giorni prima della scadenza a chi manca, ' +
        'a te quando hanno inviato tutti, e a tutti quando escono le quote.</p>';
    el.querySelector('.bet-prova').addEventListener('click', function (e) {
      var b = e.currentTarget; b.disabled = true;
      RanchAPI.betProvaNotifica(ctx.k).then(function (r) {
        UI.toast('Notifica in arrivo entro un minuto su ' + r.dispositivi + (r.dispositivi === 1 ? ' dispositivo' : ' dispositivi'));
      }).catch(function (er) { UI.toast(er && er.utente ? er.message : 'Invio non riuscito.'); })
        .then(function () { b.disabled = false; });
    });
    var TESTI = {
      simula: ['Simula le risposte', 'Riempio il questionario degli altri soci con risposte inventate (ma coerenti) e li segno come inviati. Le tue risposte non vengono toccate.', 'Simula'],
      chiudi: ['Chiudi e calcola', 'Calcolo i rating di partenza con le risposte ' + (test ? 'salvate' : 'inviate') + ' e li scrivo come primo punto dello storico. Il questionario si chiude.', 'Chiudi'],
      riapri: ['Riapri il questionario', 'Tolgo i rating calcolati e riapro il questionario tenendo le risposte.', 'Riapri'],
      azzera: ['Azzera il test', 'Cancello tutte le risposte e i rating di prova, anche le tue.', 'Azzera'],
      pubblica: ['Pubblica a tutti', 'Cancello tutti i dati di prova, la scheda Bet diventa visibile a tutti i soci il questionario resta aperto per 7 giorni e a tutti arriva la notifica dell’app. Non si torna indietro.', 'Pubblica']
    };
    el.querySelectorAll('[data-az]').forEach(function (b) {
      b.addEventListener('click', function () {
        var az = b.getAttribute('data-az'), t = TESTI[az];
        conferma(t[0], esc(t[1]), t[2], function () {
          b.disabled = true;
          RanchAPI.betAdminAzione(ctx.k, az, 7).then(function () {
            UI.toast('Fatto');
            mostra(view, null, ctx);
          }).catch(function (e) { b.disabled = false; UI.toast(e && e.utente ? e.message : 'Operazione non riuscita.'); });
        });
      });
    });
  }
  function conferma(titolo, testoHtml, etichetta, siFn) {
    var w = document.createElement('div');
    w.className = 'modal-bg';
    w.innerHTML = '<div class="modal" role="alertdialog" aria-modal="true" aria-label="' + esc(titolo) + '">' +
      '<h2>' + esc(titolo) + '</h2><p>' + testoHtml + '</p>' +
      '<div class="azioni"><button type="button" class="btn" data-a="no">Annulla</button>' +
      '<button type="button" class="btn primario" data-a="si">' + esc(etichetta) + '</button></div></div>';
    document.body.appendChild(w);
    w.addEventListener('click', function (e) {
      if (e.target === w || (e.target.getAttribute && e.target.getAttribute('data-a') === 'no')) w.remove();
    });
    w.querySelector('[data-a=si]').addEventListener('click', function () { w.remove(); siFn(); });
  }

  return { mostra: mostra };
})();
