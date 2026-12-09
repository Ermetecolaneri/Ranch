-- Ranch Bet, parte 1: questionario iniziale (domande dirette, testa a testa, pronostico) e rating dei soci.
--
-- fase 'test' : tutto visibile e usabile solo dagli admin (gli altri soci non vedono nulla)
-- fase 'live' : questionario aperto a tutti fino alla scadenza, poi chiuso
-- stato 'aperto' / 'chiuso' : alla chiusura il calcolo scrive il rating iniziale nello storico
--
-- Le risposte dei singoli restano riservate: ogni socio rilegge solo le proprie, gli altri vedono solo i risultati.

create table if not exists public.bet_config (
  id        int primary key default 1 check (id = 1),
  fase      text not null default 'test' check (fase in ('test', 'live')),
  stato     text not null default 'aperto' check (stato in ('aperto', 'chiuso')),
  scadenza  timestamptz,
  aperto_il timestamptz not null default now(),
  chiuso_il timestamptz
);
insert into public.bet_config (id) values (1) on conflict do nothing;

-- domande dirette: 1..7, valore 0..4 (la 6, peso, ammette null = "preferisco non dirlo")
create table if not exists public.bet_dirette (
  socio_id uuid not null references public.soci(id),
  domanda  smallint not null check (domanda between 1 and 7),
  valore   smallint check (valore between 0 and 4),
  primary key (socio_id, domanda),
  check (valore is not null or domanda = 6)
);

-- testa a testa: coppia sempre con socio_a < socio_b; valore +2 = nettamente A ... -2 = nettamente B
create table if not exists public.bet_h2h (
  valutatore_id uuid not null references public.soci(id),
  socio_a       uuid not null references public.soci(id),
  socio_b       uuid not null references public.soci(id),
  valore        smallint not null check (valore between -2 and 2),
  primary key (valutatore_id, socio_a, socio_b),
  check (socio_a < socio_b),
  check (valutatore_id <> socio_a and valutatore_id <> socio_b)
);

create table if not exists public.bet_pronostici (
  socio_id  uuid primary key references public.soci(id),
  scelto_id uuid not null references public.soci(id)
);

create table if not exists public.bet_invii (
  socio_id   uuid primary key references public.soci(id),
  inviato_il timestamptz not null default now()
);

-- storico del rating: il primo punto viene dal questionario, poi solo dalla pista
create table if not exists public.bet_rating_storico (
  id       bigint generated always as identity primary key,
  socio_id uuid not null references public.soci(id),
  data     timestamptz not null default now(),
  rating   numeric(7,1) not null,
  gruppo   numeric(7,1),
  auto     numeric(7,1),
  fonte    text not null check (fonte in ('questionario', 'gara', 'admin')),
  nota     text not null default ''
);
create index if not exists bet_storico_socio on public.bet_rating_storico (socio_id, data);

alter table public.bet_config enable row level security;
alter table public.bet_dirette enable row level security;
alter table public.bet_h2h enable row level security;
alter table public.bet_pronostici enable row level security;
alter table public.bet_invii enable row level security;
alter table public.bet_rating_storico enable row level security;
revoke all on public.bet_config, public.bet_dirette, public.bet_h2h, public.bet_pronostici,
              public.bet_invii, public.bet_rating_storico from anon, authenticated;

-- ============================================================ accesso

create or replace function public._bet_accesso(p_k text, p_scrivi boolean) returns public.soci
language plpgsql stable set search_path = public as $$
declare s public.soci; c public.bet_config;
begin
  s := public._socio_da_codice(p_k);
  select * into c from public.bet_config where id = 1;
  if c.fase = 'test' and not s.admin then
    raise exception 'Ranch Bet non è ancora disponibile.' using errcode = 'P0001';
  end if;
  if p_scrivi then
    if c.stato = 'chiuso' then raise exception 'Il questionario è chiuso.' using errcode = 'P0001'; end if;
    if c.fase = 'live' and c.scadenza is not null and c.scadenza < now() then
      raise exception 'Il questionario è scaduto.' using errcode = 'P0001';
    end if;
    if exists (select 1 from public.bet_invii where socio_id = s.id) then
      raise exception 'Hai già inviato il questionario: le risposte sono bloccate.' using errcode = 'P0001';
    end if;
  end if;
  return s;
end $$;

-- la scheda Bet si vede: in fase live tutti, in test solo gli admin
create or replace function public.bet_visibile(p_k text default null) returns boolean
language sql stable security definer set search_path = public as $$
  select (select fase from public.bet_config where id = 1) = 'live'
      or exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo and admin)
$$;

-- ============================================================ questionario

create or replace function public.bet_questionario(p_k text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare s public.soci; c public.bet_config;
begin
  s := public._bet_accesso(p_k, false);
  select * into c from public.bet_config where id = 1;
  return jsonb_build_object(
    'fase', c.fase, 'stato', c.stato, 'scadenza', c.scadenza, 'io', s.id,
    'inviato', (select inviato_il from public.bet_invii where socio_id = s.id),
    'soci', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
              'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore) order by lower(x.nome))
            from public.soci x where x.attivo), '[]'::jsonb),
    'dirette', coalesce((select jsonb_object_agg(d.domanda::text, d.valore) from public.bet_dirette d where d.socio_id = s.id), '{}'::jsonb),
    'h2h', coalesce((select jsonb_agg(jsonb_build_object('a', h.socio_a, 'b', h.socio_b, 'v', h.valore))
            from public.bet_h2h h where h.valutatore_id = s.id), '[]'::jsonb),
    'pronostico', (select scelto_id from public.bet_pronostici where socio_id = s.id),
    'inviati', (select count(*) from public.bet_invii i join public.soci x on x.id = i.socio_id where x.attivo),
    'totali', (select count(*) from public.soci where attivo)
  );
end $$;

create or replace function public.bet_salva_diretta(p_k text, p_domanda int, p_valore int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci;
begin
  s := public._bet_accesso(p_k, true);
  if p_domanda is null or p_domanda not between 1 and 7 then raise exception 'Domanda non valida.' using errcode = 'P0001'; end if;
  if p_valore is null and p_domanda <> 6 then raise exception 'Scegli una risposta.' using errcode = 'P0001'; end if;
  if p_valore is not null and p_valore not between 0 and 4 then raise exception 'Risposta non valida.' using errcode = 'P0001'; end if;
  insert into public.bet_dirette (socio_id, domanda, valore) values (s.id, p_domanda, p_valore)
  on conflict (socio_id, domanda) do update set valore = excluded.valore;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.bet_salva_h2h(p_k text, p_a uuid, p_b uuid, p_valore int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; a uuid := p_a; b uuid := p_b; v int := p_valore;
begin
  s := public._bet_accesso(p_k, true);
  if a is null or b is null or a = b then raise exception 'Confronto non valido.' using errcode = 'P0001'; end if;
  if s.id in (a, b) then raise exception 'Non puoi giudicare un confronto in cui ci sei tu.' using errcode = 'P0001'; end if;
  if v is null or v not between -2 and 2 then raise exception 'Risposta non valida.' using errcode = 'P0001'; end if;
  if (select count(*) from public.soci where id in (a, b) and attivo) <> 2 then
    raise exception 'Socio non trovato.' using errcode = 'P0001';
  end if;
  if a > b then a := p_b; b := p_a; v := -v; end if;
  insert into public.bet_h2h (valutatore_id, socio_a, socio_b, valore) values (s.id, a, b, v)
  on conflict (valutatore_id, socio_a, socio_b) do update set valore = excluded.valore;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.bet_salva_pronostico(p_k text, p_socio uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci;
begin
  s := public._bet_accesso(p_k, true);
  if not exists (select 1 from public.soci where id = p_socio and attivo) then
    raise exception 'Socio non trovato.' using errcode = 'P0001';
  end if;
  insert into public.bet_pronostici (socio_id, scelto_id) values (s.id, p_socio)
  on conflict (socio_id) do update set scelto_id = excluded.scelto_id;
  return jsonb_build_object('ok', true);
end $$;

create or replace function public.bet_invia(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; n int; attese int;
begin
  s := public._bet_accesso(p_k, true);
  if (select count(*) from public.bet_dirette where socio_id = s.id) < 7 then
    raise exception 'Mancano alcune domande dirette.' using errcode = 'P0001';
  end if;
  select count(*) into n from public.soci where attivo and id <> s.id;
  attese := n * (n - 1) / 2;
  if (select count(*) from public.bet_h2h h
        join public.soci x on x.id = h.socio_a and x.attivo
        join public.soci y on y.id = h.socio_b and y.attivo
       where h.valutatore_id = s.id) < attese then
    raise exception 'Mancano alcuni testa a testa.' using errcode = 'P0001';
  end if;
  if not exists (select 1 from public.bet_pronostici where socio_id = s.id) then
    raise exception 'Manca il pronostico.' using errcode = 'P0001';
  end if;
  insert into public.bet_invii (socio_id) values (s.id);
  return jsonb_build_object('ok', true);
end $$;

-- ============================================================ calcolo

-- Testa a testa: ogni giudizio diventa una probabilità (nettamente 85%, leggermente 65%, pari 50%),
-- media per coppia, poi modello Bradley-Terry: forza = somma dei logit contro tutti / numero soci.
-- Scala Elo: 1000 + 400/ln(10) × forza. Domande dirette: media/4, centrata sulla media del gruppo, ±400.
-- Rating = 70% gruppo + 30% autostima (solo gruppo se mancano le dirette).
-- In test contano tutte le risposte salvate, in live solo i questionari inviati.
create or replace function public._bet_calcola()
returns table (socio_id uuid, gruppo numeric, auto numeric, rating numeric)
language sql stable set search_path = public as $$
  with cfg as (select fase from public.bet_config where id = 1),
  att as (select id from public.soci where attivo),
  validi as (select id from att where (select fase from cfg) = 'test' or id in (select i.socio_id from public.bet_invii i)),
  giud as (
    select h.socio_a as a, h.socio_b as b,
           avg(case h.valore when 2 then 0.85 when 1 then 0.65 when 0 then 0.5 when -1 then 0.35 else 0.15 end) as p
    from public.bet_h2h h
    where h.valutatore_id in (select id from validi) and h.socio_a in (select id from att) and h.socio_b in (select id from att)
    group by 1, 2),
  lg as (select a as s, ln(p / (1 - p)) as l from giud union all select b, -ln(p / (1 - p)) from giud),
  gr as (select att.id, coalesce(sum(lg.l), 0) / greatest(1, (select count(*) from att)) as r
         from att left join lg on lg.s = att.id group by att.id),
  dir as (select d.socio_id, avg(d.valore) / 4.0 as sc from public.bet_dirette d
          where d.valore is not null and d.socio_id in (select id from validi) group by 1),
  media as (select avg(sc) as m from dir),
  base as (
    select att.id, 1000 + 400 / ln(10::numeric) * gr.r as g,
           case when dir.sc is null then null else 1000 + 400 * (dir.sc - (select m from media)) end as au
    from att join gr on gr.id = att.id left join dir on dir.socio_id = att.id)
  select id, round(g, 1), round(au, 1), round(case when au is null then g else 0.7 * g + 0.3 * au end, 1) from base
$$;

-- ============================================================ griglia

create or replace function public.bet_griglia(p_k text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.bet_config; adm boolean; dati jsonb; voti jsonb; anteprima boolean := false;
begin
  select * into c from public.bet_config where id = 1;
  adm := exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo and admin);
  if c.fase = 'test' and not adm then raise exception 'Ranch Bet non è ancora disponibile.' using errcode = 'P0001'; end if;

  if c.stato = 'chiuso' or adm then
    voti := coalesce((select jsonb_object_agg(scelto_id::text, n) from (
              select p.scelto_id, count(*) as n from public.bet_pronostici p
              where c.fase = 'test' or p.socio_id in (select socio_id from public.bet_invii)
              group by 1) t), '{}'::jsonb);
  end if;

  if c.stato = 'chiuso' then
    select jsonb_agg(jsonb_build_object(
        'id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
        'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore,
        'rating', u.rating,
        'delta', u.rating - coalesce((select r2.rating from public.bet_rating_storico r2 where r2.socio_id = x.id
                                       order by r2.data desc, r2.id desc offset 1 limit 1), u.rating),
        'gruppo', q.gruppo, 'auto', q.auto,
        'storico', (select jsonb_agg(jsonb_build_object('data', r3.data, 'rating', r3.rating, 'fonte', r3.fonte) order by r3.data, r3.id)
                    from public.bet_rating_storico r3 where r3.socio_id = x.id),
        'voti', coalesce((voti ->> x.id::text)::int, 0)) order by u.rating desc)
      into dati
    from public.soci x
    join lateral (select r.rating from public.bet_rating_storico r where r.socio_id = x.id order by r.data desc, r.id desc limit 1) u on true
    left join lateral (select r.gruppo, r.auto from public.bet_rating_storico r where r.socio_id = x.id and r.fonte = 'questionario'
                       order by r.data desc limit 1) q on true
    where x.attivo;
  elsif adm then
    anteprima := true;
    select jsonb_agg(jsonb_build_object(
        'id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
        'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore,
        'rating', k.rating, 'delta', 0, 'gruppo', k.gruppo, 'auto', k.auto, 'storico', '[]'::jsonb,
        'voti', coalesce((voti ->> x.id::text)::int, 0)) order by k.rating desc)
      into dati
    from public.soci x join public._bet_calcola() k on k.socio_id = x.id
    where x.attivo;
  end if;

  return jsonb_build_object('fase', c.fase, 'stato', c.stato, 'scadenza', c.scadenza, 'chiusoIl', c.chiuso_il,
                            'anteprima', anteprima, 'soci', coalesce(dati, '[]'::jsonb));
end $$;

-- ============================================================ admin

create or replace function public.bet_admin(p_k text) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.bet_config;
begin
  perform public._admin_da_codice(p_k);
  select * into c from public.bet_config where id = 1;
  return jsonb_build_object(
    'fase', c.fase, 'stato', c.stato, 'scadenza', c.scadenza, 'apertoIl', c.aperto_il, 'chiusoIl', c.chiuso_il,
    'attese', (select count(*) - 1 from public.soci where attivo) * ((select count(*) - 1 from public.soci where attivo) - 1) / 2 + 7 + 1,
    'soci', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
        'inviato', (select inviato_il from public.bet_invii i where i.socio_id = x.id),
        'risposte', (select count(*) from public.bet_dirette d where d.socio_id = x.id)
                  + (select count(*) from public.bet_h2h h where h.valutatore_id = x.id)
                  + (select count(*) from public.bet_pronostici p where p.socio_id = x.id)) order by lower(x.nome))
      from public.soci x where x.attivo), '[]'::jsonb)
  );
end $$;

create or replace function public.bet_admin_azione(p_k text, p_azione text, p_giorni int default 7) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; c public.bet_config;
begin
  a := public._admin_da_codice(p_k);
  select * into c from public.bet_config where id = 1 for update;

  if p_azione = 'simula' then
    -- solo test: risposte inventate (ma coerenti) per tutti gli altri soci, che risultano inviati
    if c.fase <> 'test' then raise exception 'La simulazione si può usare solo in test.' using errcode = 'P0001'; end if;
    if c.stato = 'chiuso' then raise exception 'Riapri il questionario prima di simulare.' using errcode = 'P0001'; end if;
    delete from public.bet_dirette where socio_id <> a.id;
    delete from public.bet_h2h where valutatore_id <> a.id;
    delete from public.bet_pronostici where socio_id <> a.id;
    delete from public.bet_invii where socio_id <> a.id;
    create temp table _bet_forza on commit drop as select id, random() as f from public.soci where attivo;
    insert into public.bet_dirette (socio_id, domanda, valore)
      select x.id, d, case when d = 6 and random() < 0.3 then null
                           else least(4, greatest(0, round(x.f * 4 + (random() - 0.5) * 2)))::smallint end
      from _bet_forza x cross join generate_series(1, 7) d where x.id <> a.id;
    insert into public.bet_h2h (valutatore_id, socio_a, socio_b, valore)
      select v.id, x.id, y.id, least(2, greatest(-2, round((x.f - y.f) * 4 + (random() - 0.5) * 2)))::smallint
      from _bet_forza v, _bet_forza x, _bet_forza y
      where v.id <> a.id and x.id < y.id and v.id <> x.id and v.id <> y.id;
    insert into public.bet_pronostici (socio_id, scelto_id)
      select v.id, s.id from _bet_forza v
      cross join lateral (select y.id from _bet_forza y where y.id <> v.id or v.id is not null
                          order by y.f + random() * 0.5 desc limit 1) s
      where v.id <> a.id;
    insert into public.bet_invii (socio_id) select id from _bet_forza where id <> a.id;

  elsif p_azione = 'chiudi' then
    if c.stato = 'chiuso' then raise exception 'Il questionario è già chiuso.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico where fonte = 'questionario';
    insert into public.bet_rating_storico (socio_id, rating, gruppo, auto, fonte, nota)
      select k.socio_id, k.rating, k.gruppo, k.auto, 'questionario', 'Rating iniziale dal questionario'
      from public._bet_calcola() k;
    update public.bet_config set stato = 'chiuso', chiuso_il = now() where id = 1;

  elsif p_azione = 'riapri' then
    -- solo test: torna ad aperto tenendo le risposte
    if c.fase <> 'test' then raise exception 'Si può riaprire solo in test.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico where fonte = 'questionario';
    update public.bet_config set stato = 'aperto', chiuso_il = null where id = 1;

  elsif p_azione = 'azzera' then
    if c.fase <> 'test' then raise exception 'Si può azzerare solo in test.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico;
    delete from public.bet_invii; delete from public.bet_pronostici; delete from public.bet_h2h; delete from public.bet_dirette;
    update public.bet_config set stato = 'aperto', aperto_il = now(), chiuso_il = null, scadenza = null where id = 1;

  elsif p_azione = 'pubblica' then
    -- dal test alla versione vera: cancella tutti i dati di prova e apre il questionario a tutti
    if c.fase <> 'test' then raise exception 'Ranch Bet è già pubblico.' using errcode = 'P0001'; end if;
    if p_giorni is null or p_giorni not between 1 and 60 then raise exception 'Durata non valida.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico;
    delete from public.bet_invii; delete from public.bet_pronostici; delete from public.bet_h2h; delete from public.bet_dirette;
    update public.bet_config set fase = 'live', stato = 'aperto', aperto_il = now(), chiuso_il = null,
      scadenza = (date_trunc('day', now() at time zone 'Europe/Rome') + make_interval(days => p_giorni + 1)) at time zone 'Europe/Rome' - interval '1 second'
      where id = 1;

  else
    raise exception 'Azione non valida.' using errcode = 'P0001';
  end if;
  return public.bet_admin(p_k);
end $$;

grant execute on function public.bet_visibile(text), public.bet_questionario(text), public.bet_salva_diretta(text, int, int),
  public.bet_salva_h2h(text, uuid, uuid, int), public.bet_salva_pronostico(text, uuid), public.bet_invia(text),
  public.bet_griglia(text), public.bet_admin(text), public.bet_admin_azione(text, text, int) to anon, authenticated;
revoke execute on function public._bet_accesso(text, boolean), public._bet_calcola() from public, anon, authenticated;
