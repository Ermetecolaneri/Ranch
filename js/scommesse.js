// Ranch Bet: scommesse tra soci (sempre e solo due giocatori, nessun banco) e negozio premi con i Joint.
window.BetScommesse = (function () {
  var esc = UI.esc;
  var MERCATI = { vincente: 'Vincente', h2h: 'Testa a testa', giro: 'Giro più veloce' };
  var STATI_GARA = { aperto: 'Scommesse aperte', chiuso: 'Scommesse chiuse', concluso: 'Conclusa', annullato: 'Annullata' };

  function coin(n) { return '<span class="coin">' + (Number(n) || 0).toLocaleString('it-IT') + ' ' + UI.foglia(18) + '</span>'; }
  function quota(q) { return (Number(q) || 0).toLocaleString('it-IT', { minimumFractionDigits: 2, maximumFractionDigits: 2 }); }
  function nome1(s) { return esc(String(s.nome || '').split(' ')[0]); }
  function opposto(l) { return l === 'si' ? 'no' : 'si'; }
  function controSe(io, m, sog, avv, lato) { return (lato === 'no' && io === sog) || (m === 'h2h' && lato === 'si' && io === avv); }

  // frase dell'esito (come nel database)
  function frase(m, a, b, lato) {
    if (m === 'vincente') return nome1(a) + (lato === 'si' ? ' vince' : ' non vince');
    if (m === 'giro') return nome1(a) + (lato === 'si' ? ' fa il giro più veloce' : ' non fa il giro più veloce');
    return lato === 'si' ? nome1(a) + ' batte ' + nome1(b) : nome1(b) + ' batte ' + nome1(a);
  }
  // quota di riferimento dal rating (senza banco: 1/probabilità)
  function quotaRif(piloti, m, a, b, lato) {
    var p;
    if (m === 'h2h') p = 1 / (1 + Math.pow(10, (b.rating - a.rating) / 400));
    else {
      var tot = piloti.reduce(function (t, x) { return t + Math.pow(10, x.rating / 400); }, 0);
      p = Math.pow(10, a.rating / 400) / tot;
    }
    if (lato === 'no') p = 1 - p;
    return Math.max(1.01, Math.round(100 / Math.max(p, 0.001)) / 100);
  }
  function numero(v) { return Number(String(v == null ? '' : v).trim().replace(',', '.')); }
  function contro(posta, q) { return Math.max(1, Math.round(posta * (q - 1))); }

  // ================================================================ pagina scommesse
  function mostra(el, ctx, ricarica) {
    el.innerHTML = UI.caricamento();
    RanchAPI.betScomHome(ctx.k).then(function (d) {
      var io = d.io.id;
      var aperti = d.eventi.filter(function (e) { return e.stato === 'aperto' || e.stato === 'chiuso'; });
      var passati = d.eventi.filter(function (e) { return e.stato === 'concluso' || e.stato === 'annullato'; });
      el.innerHTML =
        (d.fase === 'test' ? '<p class="bet-anteprima small">Scommesse in test: le vedete solo tu e i tester. I Joint di prova verranno azzerati.</p>' : '') +
        mioConto(d) +
        (aperti.length ? aperti.map(function (e) { return cardGara(e, io, ctx); }).join('')
                       : '<div class="vuoto"><p><b>Nessuna gara in programma</b></p><p class="muted small">Quando l’admin crea una gara, qui potrai proporre e accettare scommesse.</p></div>') +
        '<h2>Classifica Joint</h2><ol class="bet-classifica">' + d.classifica.map(function (c, i) {
          return '<li' + (c.id === io ? ' class="io"' : '') + '><span class="pos-n">' + (i + 1) + '</span>' + UI.avatar(c, 28) +
            '<span class="bet-nome">' + esc(c.nome) + (c.inGioco ? '<span class="sotto-voce">' + c.inGioco.toLocaleString('it-IT') + ' in gioco</span>' : '') + '</span>' +
            (c.premi ? '<span class="small">🎁 ' + c.premi + '</span>' : '<span></span>') + coin(c.saldo) + '</li>';
        }).join('') + '</ol>' +
        (passati.length ? '<h2>Gare passate</h2>' + passati.map(function (e) { return cardGara(e, io, ctx); }).join('') : '') +
        '<details class="bet-movimenti"><summary>I miei movimenti</summary><ul class="elenco">' + d.movimenti.map(function (m) {
          return '<li><span>' + UI.data(m.data) + ' · ' + esc(m.nota || m.tipo) + '</span><b class="' + (m.importo > 0 ? 'pos' : '') + '">' +
            (m.importo > 0 ? '+' : '−') + Math.abs(m.importo).toLocaleString('it-IT') + '</b></li>';
        }).join('') + '</ul></details>' +
        (ctx.me.admin ? '<section class="riquadro" id="scom-admin"></section>' : '');

      el.querySelectorAll('[data-proponi]').forEach(function (b) {
        b.addEventListener('click', function () {
          var e = d.eventi.filter(function (x) { return String(x.id) === b.getAttribute('data-proponi'); })[0];
          proponi(e, io, d.io.saldo, ctx, ricarica);
        });
      });
      el.querySelectorAll('[data-accetta]').forEach(function (b) {
        b.addEventListener('click', function () {
          var sc = trova(d, b.getAttribute('data-accetta'));
          conferma('Accetta la scommessa',
            '<p class="bet-frase">«' + esc(sc.fraseContro) + '»</p>' + riepilogo(sc.contro, sc.totale, 'Rischi') +
            '<p class="muted small">Sfidi ' + esc(sc.proponente.nome) + ', che punta ' + sc.posta + ' su «' + esc(sc.frase) + '».</p>' +
            '<label class="campo">Commento (facoltativo)<input type="text" maxlength="300" id="acc-msg" placeholder="Preparati a perdere…"></label>',
            'Accetta', function (w) {
              var msg = w.querySelector('#acc-msg').value.trim();
              RanchAPI.betAccetta(ctx.k, sc.id).then(function () {
                return msg ? RanchAPI.betCommenta(ctx.k, sc.id, msg).catch(function () {}) : null;
              }).then(function () { UI.toast('Scommessa accettata'); ricarica(); })
                .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
            });
        });
      });
      el.querySelectorAll('.bet-chat-form').forEach(function (f) {
        f.addEventListener('submit', function (ev) {
          ev.preventDefault();
          var inp = f.querySelector('input'), btn = f.querySelector('button'), t = inp.value.trim();
          if (!t) return;
          var id = f.parentNode.getAttribute('data-chat');
          btn.disabled = true;
          RanchAPI.betCommenta(ctx.k, id, t).then(function (c) {
            f.parentNode.querySelector('ul').insertAdjacentHTML('beforeend', rigaCommento(c));
            inp.value = '';
          }).catch(function (er) { UI.toast(er && er.utente ? er.message : 'Commento non inviato.'); })
            .then(function () { btn.disabled = false; });
        });
      });
      el.querySelectorAll('[data-ritira]').forEach(function (b) {
        b.addEventListener('click', function () {
          var sc = trova(d, b.getAttribute('data-ritira'));
          conferma('Ritira la proposta', '<p>Ti tornano ' + coin(sc.posta) + '.</p>', 'Ritira', function () {
            RanchAPI.betRitira(ctx.k, sc.id).then(function () { UI.toast('Proposta ritirata'); ricarica(); })
              .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
          });
        });
      });
      var conto = el.querySelector('.bet-conto');
      if (conto) conto.addEventListener('toggle', function () { contoAperto = conto.open; });
      if (ctx.me.admin) admin(el.querySelector('#scom-admin'), d, ctx, ricarica);
    }).catch(function (e) { el.innerHTML = UI.errore(e); });
  }
  // riquadro "Il mio conto": saldo, Joint in gioco, bilancio e tutte le mie scommesse
  function mioConto(d) {
    var io = d.classifica.filter(function (c) { return c.id === d.io.id; })[0] || {};
    var mie = d.mie || [], inGioco = io.inGioco || 0;
    var attesa = mie.filter(function (m) { return m.stato === 'aperta'; });
    var gioco = mie.filter(function (m) { return m.stato === 'abbinata'; });
    var fatte = mie.filter(function (m) { return m.esito; });
    var vinte = fatte.filter(function (m) { return m.esito === 'vinta'; }), perse = fatte.filter(function (m) { return m.esito === 'persa'; });
    var netto = vinte.reduce(function (t, m) { return t + m.totale - m.rischio; }, 0) - perse.reduce(function (t, m) { return t + m.rischio; }, 0);
    function riga(m) {
      var es = m.esito === 'vinta' ? '<span class="bet-esito vinta">+' + (m.totale - m.rischio) + '</span>'
             : m.esito === 'persa' ? '<span class="bet-esito persa">−' + m.rischio + '</span>'
             : m.esito === 'rimborsata' ? '<span class="bet-esito">rimborsata</span>' : '';
      return '<li><span class="bet-mia-testo"><b>«' + esc(m.frase) + '»</b><span class="sotto-voce">' + esc(m.gara) +
        (m.sfidante ? ' · contro ' + nome1(m.sfidante) : m.stato === 'aperta' ? ' · aspetta uno sfidante' : '') + '</span></span>' +
        '<span class="bet-mia-soldi">' + (es || 'rischi <b>' + m.rischio + '</b><br>vinci <b>' + m.totale + '</b>') + '</span></li>';
    }
    // richiudibile: da chiuso si vedono solo i tre numeri
    return '<details class="bet-saldo bet-conto"' + (contoAperto ? ' open' : '') + '><summary>' +
      '<span class="bet-conto-titolo"><b>Il mio conto</b><span class="bet-conto-cta"><span class="chiuso">Dettagli</span><span class="aperto">Chiudi</span> ›</span></span>' +
      '<span class="bet-conto-numeri"><span><span>Disponibili</span><strong>' + coin(d.io.saldo) + '</strong></span>' +
        '<span><span>In gioco</span><strong>' + coin(inGioco) + '</strong></span>' +
        '<span><span>Totale</span><strong>' + coin(d.io.saldo + inGioco) + '</strong></span></span></summary>' +
      '<p class="small">Vinte <b>' + vinte.length + '</b> · perse <b>' + perse.length + '</b> · bilancio <b class="' + (netto > 0 ? 'pos' : netto < 0 ? 'neg' : '') + '">' +
        (netto > 0 ? '+' : netto < 0 ? '−' : '') + Math.abs(netto).toLocaleString('it-IT') + '</b> Joint</p>' +
      (gioco.length ? '<h3 class="bet-h3">In gioco</h3><ul class="bet-mie">' + gioco.map(riga).join('') + '</ul>' : '') +
      (attesa.length ? '<h3 class="bet-h3">In attesa di sfidante</h3><ul class="bet-mie">' + attesa.map(riga).join('') + '</ul>' : '') +
      (fatte.length ? '<details><summary class="small">Concluse (' + fatte.length + ')</summary><ul class="bet-mie">' + fatte.map(riga).join('') + '</ul></details>' : '') +
      (!mie.length ? '<p class="muted small">Non hai ancora scommesse: proponine una o accetta una sfida qui sotto.</p>' : '') +
      '<p class="muted small">+150 Joint ogni mese · si scommette sempre in due, senza banco</p></details>';
  }

  var contoAperto = false;   // resta come l'hai lasciato quando la pagina si ricarica
  function trova(d, id) {
    var r = null;
    d.eventi.forEach(function (e) { e.scommesse.forEach(function (s) { if (String(s.id) === String(id)) r = s; }); });
    return r;
  }
  function riepilogo(rischi, totale, etichetta) {
    return '<div class="bet-riepilogo"><div><span>' + (etichetta || 'Punti') + '</span><b>' + coin(rischi) + '</b></div>' +
      '<div class="vincita"><span>Se vinci incassi</span><b>' + coin(totale) + '</b><em>+' + (totale - rischi).toLocaleString('it-IT') + ' di guadagno</em></div></div>';
  }

  function cardGara(e, io, ctx) {
    var aperta = e.stato === 'aperto', finita = e.stato === 'concluso';
    var proposte = e.scommesse.filter(function (s) { return s.stato === 'aperta'; });
    var abbinate = e.scommesse.filter(function (s) { return s.stato === 'abbinata'; });
    var chiuse = e.scommesse.filter(function (s) { return s.stato === 'vinta' || s.stato === 'annullata'; });
    var giro = (e.piloti || []).filter(function (p) { return p.giroVeloce; })[0];
    return '<section class="riquadro bet-gara">' +
      '<div class="bet-gara-testa"><div><h2>' + esc(e.titolo) + '</h2><span class="muted small">' + (e.data ? UI.data(e.data) + ' · ' : '') + STATI_GARA[e.stato] + '</span></div>' +
        (aperta ? '<button type="button" class="btn primario" data-proponi="' + e.id + '">Proponi</button>' : '') + '</div>' +
      '<div class="bet-piloti">' + (e.piloti || []).map(function (p) {
        return '<span class="bet-pilota">' + (finita ? '<b class="bet-pos">' + (p.posizione || 'rit.') + '</b>' : '') + UI.avatar(p, 30) +
          '<span>' + nome1(p) + (p.giroVeloce ? ' ⏱️' : '') + '</span></span>';
      }).join('') + '</div>' +
      (finita && giro ? '<p class="muted small">⏱️ Giro più veloce: ' + esc(giro.nome) + '</p>' : '') +
      (proposte.length ? '<h3 class="bet-h3">Da accettare</h3>' + proposte.map(function (s) { return carta(s, rigaProposta(s, io, aperta, e.piloti)); }).join('') : '') +
      (abbinate.length ? '<h3 class="bet-h3">In gioco</h3>' + abbinate.map(function (s) { return carta(s, rigaSfida(s, io)); }).join('') : '') +
      (chiuse.length ? '<h3 class="bet-h3">Risultati</h3>' + chiuse.map(function (s) { return carta(s, rigaSfida(s, io)); }).join('') : '') +
      (aperta && !e.scommesse.length ? '<p class="muted small">Ancora nessuna scommessa: lancia tu la prima sfida.</p>' : '') +
    '</section>';
  }

  // ogni scommessa ha il suo riquadro, con la chat sempre visibile sotto
  function carta(s, corpo) {
    return '<article class="bet-card bet-card-' + s.stato + '">' + corpo +
      '<div class="bet-chat" data-chat="' + s.id + '"><ul>' + (s.commenti || []).map(rigaCommento).join('') + '</ul>' +
      '<form class="bet-chat-form"><input type="text" maxlength="300" placeholder="Scrivi un commento…" aria-label="Commento">' +
      '<button type="submit" class="btn">Invia</button></form></div></article>';
  }
  function quando(iso) {
    var d = new Date(iso), oggi = new Date();
    return d.toDateString() === oggi.toDateString() ? d.toLocaleTimeString('it-IT', { hour: '2-digit', minute: '2-digit' }) : UI.data(iso);
  }
  function rigaCommento(c) {
    return '<li>' + UI.avatar(c.autore, 22) + '<span><b>' + nome1(c.autore) + '</b> ' + esc(c.testo) + ' <span class="muted">' + quando(c.data) + '</span></span></li>';
  }

  function rigaProposta(s, io, aperta, piloti) {
    var mia = s.proponente.id === io;
    var vietata = !mia && controSe(io, s.mercato, s.soggetto, s.avversario, opposto(s.lato));
    function pil(id) { return (piloti || []).filter(function (p) { return p.id === id; })[0]; }
    function faccia(id) { var p = pil(id); return p ? '<span class="bp-pil">' + UI.avatar(p, 58) + '<b>' + nome1(p) + '</b></span>' : ''; }
    var duello = s.mercato === 'h2h' && s.avversario
      ? faccia(s.soggetto) + '<span class="bp-vs">VS</span>' + faccia(s.avversario)
      : faccia(s.soggetto) + '<span class="bp-mercato">' + (s.mercato === 'giro' ? '⏱️ Giro più veloce' : '🏆 Vincente') + '</span>';
    var qContro = s.contro ? s.totale / s.contro : 0;
    var lato2 = mia ? 'Lo sfidante' : 'Tu';
    return '<div class="bp' + (mia ? ' mia' : '') + '">' +
      '<div class="bp-testa">' + UI.avatar(s.proponente, 26) + '<span><b>' + nome1(s.proponente) + '</b> lancia la sfida</span></div>' +
      '<div class="bp-duello">' + duello + '</div>' +
      '<div class="bp-quote">' +
        '<div class="bp-q"><span class="bp-chi">' + nome1(s.proponente) + '</span><span class="bp-frase">«' + esc(s.frase) + '»</span>' +
          '<b class="bp-num">' + quota(s.quota) + '</b><span class="bp-punta">punta ' + s.posta + ' ' + UI.foglia(14) + '</span></div>' +
        '<div class="bp-q bp-q-tu"><span class="bp-chi">' + lato2 + '</span><span class="bp-frase">«' + esc(s.fraseContro) + '»</span>' +
          '<b class="bp-num">' + quota(qContro) + '</b><span class="bp-punta">rischia ' + s.contro + ' ' + UI.foglia(14) + '</span></div>' +
      '</div>' +
      '<div class="bp-palio">In palio <b>' + s.totale.toLocaleString('it-IT') + '</b> ' + UI.foglia(18) + '</div>' +
      (mia ? '<div class="bp-attesa"><span>⏳ Aspetti uno sfidante che bilanci</span>' +
               (aperta ? '<button type="button" class="link" data-ritira="' + s.id + '">Ritira</button>' : '') + '</div>'
           : vietata ? '<p class="bp-attesa">Non puoi accettarla: dovresti scommettere contro te stesso.</p>'
           : aperta ? '<button type="button" class="bp-accetta" data-accetta="' + s.id + '"><span class="bp-acc-t">🤝 ACCETTA E BILANCIA</span>' +
                      '<span class="bp-acc-s">Rischi ' + s.contro + ' → vinci ' + s.totale + ' ' + UI.foglia(14) + '</span></button>' : '') +
    '</div>';
  }

  function rigaSfida(s, io) {
    var miaParte = s.proponente.id === io ? 'p' : (s.accettante && s.accettante.id === io ? 'a' : '');
    var esito = '';
    if (s.stato === 'vinta') {
      var v = s.vincitore === s.proponente.id ? s.proponente : s.accettante;
      esito = '<span class="bet-esito' + (s.vincitore === io ? ' vinta' : miaParte ? ' persa' : '') + '">🏆 ' + nome1(v) + ' +' + s.totale + '</span>';
    } else if (s.stato === 'annullata') esito = '<span class="bet-esito">Rimborsata</span>';
    return '<div class="bet-sfida' + (miaParte ? ' mia' : '') + '">' +
      '<div class="bet-lato">' + UI.avatar(s.proponente, 24) + '<span><b>' + nome1(s.proponente) + '</b> «' + esc(s.frase) + '»<span class="sotto-voce">punta ' + s.posta + '</span></span></div>' +
      '<span class="bet-vs-mini">vs</span>' +
      '<div class="bet-lato">' + UI.avatar(s.accettante, 24) + '<span><b>' + nome1(s.accettante) + '</b> «' + esc(s.fraseContro) + '»<span class="sotto-voce">punta ' + s.contro + '</span></span></div>' +
      '<div class="bet-piatto">In palio ' + coin(s.totale) + ' · quota ' + quota(s.quota) + ' ' + esito + '</div>' +
    '</div>';
  }

  // ================================================================ nuova proposta
  function proponi(e, io, saldo, ctx, ricarica) {
    var st = { mercato: 'h2h', a: null, b: null, lato: 'si', quota: null, posta: Math.min(50, saldo), quotaToccata: false };
    var piloti = e.piloti;
    var w = document.createElement('div');
    w.className = 'modal-bg';
    document.body.appendChild(w);
    w.addEventListener('click', function (ev) { if (ev.target === w) w.remove(); });

    function pil(id) { return piloti.filter(function (p) { return p.id === id; })[0]; }
    function pronta() { return st.a && (st.mercato !== 'h2h' || (st.b && st.b !== st.a)); }

    function disegna() {
      var a = pil(st.a), b = pil(st.b), ok = pronta();
      if (ok && !st.quotaToccata) st.quota = quotaRif(piloti, st.mercato, a, b, st.lato);
      var vieta = ok && controSe(io, st.mercato, st.a, st.b, st.lato);
      w.innerHTML = '<div class="modal bet-modal" role="dialog" aria-modal="true" aria-label="Nuova scommessa">' +
        '<h2>Nuova scommessa · ' + esc(e.titolo) + '</h2>' +
        '<div class="segmenti">' + Object.keys(MERCATI).map(function (m) {
          return '<button type="button" class="chip' + (st.mercato === m ? ' sel' : '') + '" data-m="' + m + '">' + MERCATI[m] + '</button>';
        }).join('') + '</div>' +
        '<p class="small muted">' + (st.mercato === 'h2h' ? 'Scegli chi arriva davanti' : 'Scegli il pilota') + '</p>' +
        '<div class="bet-scegli">' + piloti.map(function (x) {
          return '<button type="button" class="bet-pil' + (st.a === x.id ? ' sel' : '') + '" data-a="' + x.id + '">' + UI.avatar(x, 32) + '<span>' + nome1(x) + '</span></button>';
        }).join('') + '</div>' +
        (st.mercato === 'h2h' ? '<p class="small muted">…contro chi</p><div class="bet-scegli">' + piloti.filter(function (x) { return x.id !== st.a; }).map(function (x) {
          return '<button type="button" class="bet-pil' + (st.b === x.id ? ' sel' : '') + '" data-b="' + x.id + '">' + UI.avatar(x, 32) + '<span>' + nome1(x) + '</span></button>';
        }).join('') + '</div>' : '') +
        (ok && st.mercato !== 'h2h' ? '<div class="segmenti">' +
          '<button type="button" class="chip' + (st.lato === 'si' ? ' sel' : '') + '" data-l="si">' + esc(frase(st.mercato, a, b, 'si')) + '</button>' +
          '<button type="button" class="chip' + (st.lato === 'no' ? ' sel' : '') + '" data-l="no">' + esc(frase(st.mercato, a, b, 'no')) + '</button></div>' : '') +
        (ok ? '<p class="bet-frase">Scommetti: «' + esc(frase(st.mercato, a, b, st.lato)) + '»</p>' +
          (vieta ? '<p class="errore">Non puoi scommettere contro te stesso.</p>' : '') +
          '<div class="due"><label class="campo">Quota<input type="text" inputmode="decimal" autocomplete="off" id="bq" value="' + esc(String(st.quota || '').replace('.', ',')) + '"></label>' +
          '<label class="campo">Joint da puntare<input type="text" inputmode="numeric" autocomplete="off" id="bp" value="' + esc(String(st.posta || '')) + '"></label></div>' +
          '<p class="muted small">Quota suggerita dai rating (provvisori finché il questionario è aperto): ' + quota(quotaRif(piloti, st.mercato, a, b, st.lato)) + ' · ne hai ' + saldo.toLocaleString('it-IT') + ' ' + UI.foglia(14) + '</p>' +
          '<div id="brie"></div>' +
          '<label class="campo">Commento (facoltativo)<input type="text" maxlength="300" id="bmsg" placeholder="Chi ha il coraggio?" value="' + esc(st.msg || '') + '"></label>' +
          '<p class="errore" id="berr"></p>' : '') +
        '<div class="azioni"><button type="button" class="btn" data-x>Annulla</button>' +
          (ok ? '<button type="button" class="btn primario" id="bok"' + (vieta ? ' disabled' : '') + '>Proponi</button>' : '') + '</div></div>';

      w.querySelector('[data-x]').addEventListener('click', function () { w.remove(); });
      w.querySelectorAll('[data-m]').forEach(function (x) { x.addEventListener('click', function () {
        st.mercato = x.getAttribute('data-m'); st.lato = 'si'; st.quotaToccata = false; if (st.mercato !== 'h2h') st.b = null; disegna(); }); });
      w.querySelectorAll('[data-a]').forEach(function (x) { x.addEventListener('click', function () {
        st.a = x.getAttribute('data-a'); if (st.b === st.a) st.b = null; st.quotaToccata = false; disegna(); }); });
      w.querySelectorAll('[data-b]').forEach(function (x) { x.addEventListener('click', function () { st.b = x.getAttribute('data-b'); st.quotaToccata = false; disegna(); }); });
      w.querySelectorAll('[data-l]').forEach(function (x) { x.addEventListener('click', function () { st.lato = x.getAttribute('data-l'); st.quotaToccata = false; disegna(); }); });
      var bq = w.querySelector('#bq'), bp = w.querySelector('#bp');
      // aggiorna solo il riepilogo mentre si scrive (niente ridisegno: la tastiera resta aperta)
      function rie() {
        var box = w.querySelector('#brie'); if (!box) return;
        var q = numero(st.quota), p = Math.floor(numero(st.posta));
        if (!(q > 1) || !(p > 0)) { box.innerHTML = ''; return; }
        var c = contro(p, q);
        box.innerHTML = riepilogo(p, p + c) + '<p class="small muted">Chi accetta rischia <b>' + c + '</b> per vincere <b>' + (p + c) + '</b>.</p>';
      }
      if (bq) bq.addEventListener('input', function () { st.quota = bq.value; st.quotaToccata = true; w.querySelector('#berr').textContent = ''; rie(); });
      if (bp) bp.addEventListener('input', function () { st.posta = bp.value; w.querySelector('#berr').textContent = ''; rie(); });
      var bm = w.querySelector('#bmsg'); if (bm) bm.addEventListener('input', function () { st.msg = bm.value; });
      rie();
      var bok = w.querySelector('#bok');
      if (bok) bok.addEventListener('click', function () {
        var err = w.querySelector('#berr');
        var qq = Math.round(numero(st.quota) * 100) / 100, pp = Math.floor(numero(st.posta));
        if (!(qq >= 1.01)) { err.textContent = 'La quota deve essere almeno 1,01.'; return; }
        if (!(pp >= 1)) { err.textContent = 'Scegli quanti Joint puntare.'; return; }
        if (pp > saldo) { err.textContent = 'Hai solo ' + saldo + ' Joint.'; return; }
        bok.disabled = true;
        RanchAPI.betProponi(ctx.k, { evento: e.id, mercato: st.mercato, soggetto: st.a, avversario: st.mercato === 'h2h' ? st.b : null,
                                     lato: st.lato, quota: qq, posta: pp })
          .then(function (r) {
            var msg = (st.msg || '').trim();
            return msg ? RanchAPI.betCommenta(ctx.k, r.scommessa.id, msg).catch(function () {}) : null;
          })
          .then(function () { w.remove(); UI.toast('Proposta pubblicata: aspetta uno sfidante'); ricarica(); })
          .catch(function (er) { bok.disabled = false; err.textContent = er && er.utente ? er.message : 'Non riuscito. Riprova.'; });
      });
    }
    disegna();
  }

  // ================================================================ premi
  function premi(el, ctx) {
    el.innerHTML = UI.caricamento();
    RanchAPI.betPremiHome(ctx.k).then(function (d) {
      var daConsegnare = d.riscatti.filter(function (r) { return !r.consegnatoIl; });
      var perSocio = {};
      d.riscatti.forEach(function (r) { var x = perSocio[r.socio.id] || (perSocio[r.socio.id] = { socio: r.socio, premi: [] }); x.premi.push(r.premio); });
      var classifica = Object.keys(perSocio).map(function (k) { return perSocio[k]; }).sort(function (a, b) { return b.premi.length - a.premi.length; });
      el.innerHTML =
        '<div class="bet-saldo"><span>Il tuo saldo</span><strong>' + coin(d.saldo) + '</strong><span class="muted small">I premi li paga il fondocassa. I Joint spesi escono dal gioco.</span></div>' +
        '<div class="bet-premi">' + d.premi.map(function (p) {
          var ok = d.saldo >= p.prezzo, manca = p.prezzo - d.saldo;
          return '<div class="riquadro bet-premio"><b>' + esc(p.nome) + '</b>' + coin(p.prezzo) +
            '<div class="barra"><span style="width:' + Math.min(100, Math.round(d.saldo / p.prezzo * 100)) + '%"></span></div>' +
            (ok ? '<button type="button" class="btn primario" data-premio="' + p.id + '">Riscatta</button>'
                : '<span class="muted small">Ti mancano ' + manca.toLocaleString('it-IT') + ' Joint</span>') + '</div>';
        }).join('') + '</div>' +
        '<h2>Classifica premi</h2>' + (classifica.length ? '<ol class="bet-classifica">' + classifica.map(function (c, i) {
          return '<li><span class="pos-n">' + (i + 1) + '</span>' + UI.avatar(c.socio, 28) + '<span class="bet-nome">' + esc(c.socio.nome) +
            '<span class="sotto-voce">' + c.premi.map(esc).join(' · ') + '</span></span><span></span><b>🎁 ' + c.premi.length + '</b></li>';
        }).join('') + '</ol>' : '<p class="muted small">Nessuno ha ancora riscattato un premio.</p>') +
        (ctx.me.admin && daConsegnare.length ? '<section class="riquadro"><h2>Da consegnare</h2><ul class="righe-admin">' + daConsegnare.map(function (r) {
          return '<li>' + UI.avatar(r.socio, 24) + '<span style="flex:1">' + esc(r.socio.nome) + ' · ' + esc(r.premio) + '<span class="sotto-voce">' + UI.data(r.data) + '</span></span>' +
            '<button type="button" class="btn" data-consegna="' + r.id + '">Consegnato</button></li>';
        }).join('') + '</ul></section>' : '');
      el.querySelectorAll('[data-premio]').forEach(function (b) {
        b.addEventListener('click', function () {
          var p = d.premi.filter(function (x) { return String(x.id) === b.getAttribute('data-premio'); })[0];
          conferma('Riscatta il premio', '<p>«' + esc(p.nome) + '» per ' + coin(p.prezzo) + '. Ti restano ' + coin(d.saldo - p.prezzo) + '. Ermete riceve l’avviso per la consegna.</p>', 'Riscatta', function () {
            RanchAPI.betRiscatta(ctx.k, p.id).then(function () { UI.toast('Premio riscattato!'); premi(el, ctx); })
              .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
          });
        });
      });
      el.querySelectorAll('[data-consegna]').forEach(function (b) {
        b.addEventListener('click', function () {
          RanchAPI.betAdminConsegna(ctx.k, b.getAttribute('data-consegna')).then(function () { premi(el, ctx); })
            .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
        });
      });
    }).catch(function (e) { el.innerHTML = UI.errore(e); });
  }

  // ================================================================ admin: gare
  function admin(el, d, ctx, ricarica) {
    var attive = d.eventi.filter(function (e) { return e.stato === 'aperto' || e.stato === 'chiuso'; });
    el.innerHTML = '<h2>Admin · Gare</h2>' +
      '<div class="riga-btn"><button type="button" class="btn primario" id="nuova-gara">Nuova gara</button>' +
        (d.fase === 'test' ? '<button type="button" class="btn" data-fase="azzera">Azzera le scommesse di prova</button>' +
                             '<button type="button" class="btn" data-fase="pubblica">Apri le scommesse a tutti…</button>' : '') + '</div>' +
      (attive.length ? '<ul class="righe-admin">' + attive.map(function (e) {
        return '<li><span style="flex:1"><b>' + esc(e.titolo) + '</b><span class="sotto-voce">' + STATI_GARA[e.stato] + '</span></span>' +
          '<span class="riga-btn">' + (e.stato === 'aperto' ? '<button type="button" class="btn" data-ev="chiudi" data-id="' + e.id + '">Chiudi scommesse</button>'
                                                            : '<button type="button" class="btn" data-ev="riapri" data-id="' + e.id + '">Riapri</button>') +
          '<button type="button" class="btn" data-ris="' + e.id + '">Risultato</button>' +
          '<button type="button" class="btn" data-ev="annulla" data-id="' + e.id + '">Annulla</button></span></li>';
      }).join('') + '</ul>' : '');
    el.querySelector('#nuova-gara').addEventListener('click', function () { nuovaGara(ctx, ricarica); });
    var TESTI = {
      chiudi: ['Chiudi le scommesse', 'Da ora non si propone e non si accetta più. Le proposte non accettate tornano a chi le ha fatte.'],
      riapri: ['Riapri le scommesse', 'Si torna a proporre e accettare su questa gara.'],
      annulla: ['Annulla la gara', 'Tutte le scommesse vengono rimborsate a entrambi i giocatori.']
    };
    el.querySelectorAll('[data-ev]').forEach(function (b) {
      b.addEventListener('click', function () {
        var az = b.getAttribute('data-ev');
        conferma(TESTI[az][0], '<p>' + TESTI[az][1] + '</p>', TESTI[az][0].split(' ')[0], function () {
          RanchAPI.betEventoAzione(ctx.k, b.getAttribute('data-id'), az).then(function () { UI.toast('Fatto'); ricarica(); })
            .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
        });
      });
    });
    el.querySelectorAll('[data-ris]').forEach(function (b) {
      b.addEventListener('click', function () {
        risultato(d.eventi.filter(function (x) { return String(x.id) === b.getAttribute('data-ris'); })[0], ctx, ricarica);
      });
    });
    el.querySelectorAll('[data-fase]').forEach(function (b) {
      b.addEventListener('click', function () {
        var az = b.getAttribute('data-fase');
        conferma(az === 'pubblica' ? 'Apri le scommesse a tutti' : 'Azzera le scommesse di prova',
          az === 'pubblica' ? '<p>Cancello gare, scommesse e Joint di prova. Tutti i soci ricevono 1.000 Joint e la notifica. Non si torna indietro.</p>'
                            : '<p>Cancello gare, scommesse, premi e Joint di prova. Tu e i tester ripartite da 1.000 Joint.</p>',
          az === 'pubblica' ? 'Apri' : 'Azzera', function () {
            RanchAPI.betScommesseFase(ctx.k, az).then(function () { UI.toast('Fatto'); ricarica(); })
              .catch(function (er) { UI.toast(er && er.utente ? er.message : 'Non riuscito.'); });
          });
      });
    });
  }

  function nuovaGara(ctx, ricarica) {
    RanchAPI.betQuestionario(ctx.k).catch(function () { return null; }).then(function (q) {
      return q && q.soci ? q.soci : RanchAPI.getSoci().then(function (d) { return d.soci; });
    }).then(function (soci) {
      var w = document.createElement('div');
      w.className = 'modal-bg';
      w.innerHTML = '<div class="modal" role="dialog" aria-modal="true" aria-label="Nuova gara"><h2>Nuova gara</h2>' +
        '<label class="campo">Nome<input type="text" id="gt" maxlength="80" placeholder="Batteria 1 – Gara d’inverno"></label>' +
        '<label class="campo">Data<input type="date" id="gd"></label>' +
        '<p class="small muted">Chi corre</p><div class="scelta-soci">' + soci.map(function (s) {
          return '<label class="sel-socio"><input type="checkbox" value="' + esc(s.id) + '"> ' + UI.avatar(s, 24) + ' ' + esc(s.nome) + '</label>';
        }).join('') + '</div><p class="errore" id="ge"></p>' +
        '<div class="azioni"><button type="button" class="btn" data-x>Annulla</button><button type="button" class="btn primario" id="gok">Crea</button></div></div>';
      document.body.appendChild(w);
      w.addEventListener('click', function (ev) { if (ev.target === w || ev.target.hasAttribute('data-x')) w.remove(); });
      w.querySelector('#gok').addEventListener('click', function () {
        var t = w.querySelector('#gt').value.trim(), dt = w.querySelector('#gd').value;
        var ids = [].slice.call(w.querySelectorAll('input[type=checkbox]:checked')).map(function (c) { return c.value; });
        var err = w.querySelector('#ge');
        if (!t) { err.textContent = 'Scrivi il nome della gara.'; return; }
        if (ids.length < 2) { err.textContent = 'Scegli almeno 2 piloti.'; return; }
        RanchAPI.betEventoCrea(ctx.k, t, dt, ids).then(function () { w.remove(); UI.toast('Gara creata: scommesse aperte'); ricarica(); })
          .catch(function (er) { err.textContent = er && er.utente ? er.message : 'Non riuscito.'; });
      });
    });
  }

  // ordine d'arrivo: tocchi i piloti nell'ordine in cui sono arrivati; chi resta fuori è ritirato
  function risultato(e, ctx, ricarica) {
    var ordine = [], giro = null;
    var w = document.createElement('div');
    w.className = 'modal-bg';
    document.body.appendChild(w);
    w.addEventListener('click', function (ev) { if (ev.target === w) w.remove(); });
    function disegna() {
      w.innerHTML = '<div class="modal" role="dialog" aria-modal="true" aria-label="Risultato"><h2>Risultato · ' + esc(e.titolo) + '</h2>' +
        '<p class="small muted">Tocca i piloti nell’ordine d’arrivo. Chi non tocchi risulta ritirato.</p>' +
        '<div class="bet-scegli">' + e.piloti.map(function (p) {
          var i = ordine.indexOf(p.id);
          return '<button type="button" class="bet-pil' + (i >= 0 ? ' sel' : '') + '" data-o="' + p.id + '">' + (i >= 0 ? '<b class="bet-pos">' + (i + 1) + '</b>' : '') +
            UI.avatar(p, 32) + '<span>' + esc(String(p.nome).split(' ')[0]) + '</span></button>';
        }).join('') + '</div>' +
        '<p class="small muted">⏱️ Giro più veloce</p><div class="bet-scegli">' + e.piloti.map(function (p) {
          return '<button type="button" class="bet-pil' + (giro === p.id ? ' sel' : '') + '" data-g="' + p.id + '">' + UI.avatar(p, 32) + '<span>' + esc(String(p.nome).split(' ')[0]) + '</span></button>';
        }).join('') + '</div><p class="errore" id="re"></p>' +
        '<div class="azioni"><button type="button" class="btn" data-x>Annulla</button>' +
          (ordine.length ? '<button type="button" class="btn" data-reset>Ricomincia</button>' : '') +
          '<button type="button" class="btn primario" id="rok">Conferma e paga</button></div></div>';
      w.querySelector('[data-x]').addEventListener('click', function () { w.remove(); });
      var rs = w.querySelector('[data-reset]'); if (rs) rs.addEventListener('click', function () { ordine = []; disegna(); });
      w.querySelectorAll('[data-o]').forEach(function (b) { b.addEventListener('click', function () {
        var id = b.getAttribute('data-o'), i = ordine.indexOf(id);
        if (i >= 0) ordine.splice(i, 1); else ordine.push(id);
        disegna(); }); });
      w.querySelectorAll('[data-g]').forEach(function (b) { b.addEventListener('click', function () { giro = b.getAttribute('data-g'); disegna(); }); });
      w.querySelector('#rok').addEventListener('click', function () {
        var err = w.querySelector('#re');
        if (!ordine.length) { err.textContent = 'Tocca almeno il vincitore.'; return; }
        if (!giro) { err.textContent = 'Scegli chi ha fatto il giro più veloce.'; return; }
        RanchAPI.betEventoRisultato(ctx.k, e.id, ordine, giro).then(function (r) {
          w.remove(); UI.toast('Risultato salvato: ' + r.pagate + ' scommesse pagate'); ricarica();
        }).catch(function (er) { err.textContent = er && er.utente ? er.message : 'Non riuscito.'; });
      });
    }
    disegna();
  }

  function conferma(titolo, html, etichetta, si) {
    var w = document.createElement('div');
    w.className = 'modal-bg';
    w.innerHTML = '<div class="modal" role="alertdialog" aria-modal="true" aria-label="' + esc(titolo) + '"><h2>' + esc(titolo) + '</h2>' + html +
      '<div class="azioni"><button type="button" class="btn" data-x>Annulla</button><button type="button" class="btn primario" data-si>' + esc(etichetta) + '</button></div></div>';
    document.body.appendChild(w);
    w.addEventListener('click', function (ev) { if (ev.target === w || ev.target.hasAttribute('data-x')) w.remove(); });
    w.querySelector('[data-si]').addEventListener('click', function () { si(w); w.remove(); });
  }

  return { mostra: mostra, premi: premi };
})();
