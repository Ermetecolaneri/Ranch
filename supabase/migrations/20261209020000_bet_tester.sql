-- Ranch Bet:
--  1) tester: in fase test, oltre all'admin, usano la scheda Bet i soci con bet_tester = true
--     (questionario e anteprima della griglia; i comandi admin restano solo all'admin).
--     La simulazione non tocca le risposte dell'admin né quelle dei tester.
--  2) testa a testa su due livelli: "giro" (tempo secco, giro veloce) e "passo" (passo di gara).
--     Due rating di gruppo separati; il voto del gruppo è la loro media.

alter table public.soci add column if not exists bet_tester boolean not null default false;
update public.soci set bet_tester = true where nome = 'Daniele La Rovere';

-- testa a testa con il tipo; le risposte già date (domanda unica) valgono per entrambi
alter table public.bet_h2h add column if not exists tipo text not null default 'giro' check (tipo in ('giro', 'passo'));
alter table public.bet_h2h drop constraint if exists bet_h2h_pkey;
alter table public.bet_h2h add primary key (valutatore_id, socio_a, socio_b, tipo);
insert into public.bet_h2h (valutatore_id, socio_a, socio_b, valore, tipo)
  select valutatore_id, socio_a, socio_b, valore, 'passo' from public.bet_h2h where tipo = 'giro'
  on conflict do nothing;
alter table public.bet_h2h alter column tipo drop default;

alter table public.bet_rating_storico add column if not exists giro numeric(7,1);
alter table public.bet_rating_storico add column if not exists passo numeric(7,1);

-- ============================================================ accesso

create or replace function public._bet_accesso(p_k text, p_scrivi boolean) returns public.soci
language plpgsql stable set search_path = public as $$
declare s public.soci; c public.bet_config;
begin
  s := public._socio_da_codice(p_k);
  select * into c from public.bet_config where id = 1;
  if c.fase = 'test' and not (s.admin or s.bet_tester) then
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

create or replace function public.bet_visibile(p_k text default null) returns boolean
language sql stable security definer set search_path = public as $$
  select (select fase from public.bet_config where id = 1) = 'live'
      or exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo and (admin or bet_tester))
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
    'h2h', coalesce((select jsonb_agg(jsonb_build_object('a', h.socio_a, 'b', h.socio_b, 't', h.tipo, 'v', h.valore))
            from public.bet_h2h h where h.valutatore_id = s.id), '[]'::jsonb),
    'pronostico', (select scelto_id from public.bet_pronostici where socio_id = s.id),
    'inviati', (select count(*) from public.bet_invii i join public.soci x on x.id = i.socio_id where x.attivo),
    'totali', (select count(*) from public.soci where attivo)
  );
end $$;

drop function if exists public.bet_salva_h2h(text, uuid, uuid, int);
create or replace function public.bet_salva_h2h(p_k text, p_a uuid, p_b uuid, p_tipo text, p_valore int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; a uuid := p_a; b uuid := p_b; v int := p_valore;
begin
  s := public._bet_accesso(p_k, true);
  if a is null or b is null or a = b then raise exception 'Confronto non valido.' using errcode = 'P0001'; end if;
  if p_tipo is null or p_tipo not in ('giro', 'passo') then raise exception 'Confronto non valido.' using errcode = 'P0001'; end if;
  if s.id in (a, b) then raise exception 'Non puoi giudicare un confronto in cui ci sei tu.' using errcode = 'P0001'; end if;
  if v is null or v not between -2 and 2 then raise exception 'Risposta non valida.' using errcode = 'P0001'; end if;
  if (select count(*) from public.soci where id in (a, b) and attivo) <> 2 then
    raise exception 'Socio non trovato.' using errcode = 'P0001';
  end if;
  if a > b then a := p_b; b := p_a; v := -v; end if;
  insert into public.bet_h2h (valutatore_id, socio_a, socio_b, tipo, valore) values (s.id, a, b, p_tipo, v)
  on conflict (valutatore_id, socio_a, socio_b, tipo) do update set valore = excluded.valore;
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
  attese := n * (n - 1);   -- coppie × 2 (giro e passo)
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

-- Per ogni tipo (giro, passo): giudizi → probabilità (85/65/50/35/15%), media per coppia,
-- Bradley-Terry (somma dei logit / numero soci), scala Elo 1000 + 400/ln(10) × forza.
-- Gruppo = media giro e passo. Autostima dalle dirette. Rating = 70% gruppo + 30% autostima.
drop function if exists public._bet_calcola();
create function public._bet_calcola()
returns table (socio_id uuid, giro numeric, passo numeric, gruppo numeric, auto numeric, rating numeric)
language sql stable set search_path = public as $$
  with cfg as (select fase from public.bet_config where id = 1),
  att as (select id from public.soci where attivo),
  validi as (select id from att where (select fase from cfg) = 'test' or id in (select i.socio_id from public.bet_invii i)),
  giud as (
    select h.tipo, h.socio_a as a, h.socio_b as b,
           avg(case h.valore when 2 then 0.85 when 1 then 0.65 when 0 then 0.5 when -1 then 0.35 else 0.15 end) as p
    from public.bet_h2h h
    where h.valutatore_id in (select id from validi) and h.socio_a in (select id from att) and h.socio_b in (select id from att)
    group by 1, 2, 3),
  lg as (select tipo, a as s, ln(p / (1 - p)) as l from giud union all select tipo, b, -ln(p / (1 - p)) from giud),
  gr as (select att.id,
           coalesce(sum(lg.l) filter (where lg.tipo = 'giro'), 0) / greatest(1, (select count(*) from att)) as rg,
           coalesce(sum(lg.l) filter (where lg.tipo = 'passo'), 0) / greatest(1, (select count(*) from att)) as rp
         from att left join lg on lg.s = att.id group by att.id),
  dir as (select d.socio_id, avg(d.valore) / 4.0 as sc from public.bet_dirette d
          where d.valore is not null and d.socio_id in (select id from validi) group by 1),
  media as (select avg(sc) as m from dir),
  base as (
    select att.id,
           1000 + 400 / ln(10::numeric) * gr.rg as gg,
           1000 + 400 / ln(10::numeric) * gr.rp as gp,
           case when dir.sc is null then null else 1000 + 400 * (dir.sc - (select m from media)) end as au
    from att join gr on gr.id = att.id left join dir on dir.socio_id = att.id)
  select id, round(gg, 1), round(gp, 1), round((gg + gp) / 2, 1), round(au, 1),
         round(case when au is null then (gg + gp) / 2 else 0.7 * (gg + gp) / 2 + 0.3 * au end, 1)
  from base
$$;
revoke execute on function public._bet_calcola() from public, anon, authenticated;

-- ============================================================ griglia

create or replace function public.bet_griglia(p_k text default null) returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare c public.bet_config; adm boolean; dati jsonb; voti jsonb; anteprima boolean := false;
begin
  select * into c from public.bet_config where id = 1;
  adm := exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo and (admin or (bet_tester and c.fase = 'test')));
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
        'giro', q.giro, 'passo', q.passo, 'gruppo', q.gruppo, 'auto', q.auto,
        'storico', (select jsonb_agg(jsonb_build_object('data', r3.data, 'rating', r3.rating, 'fonte', r3.fonte) order by r3.data, r3.id)
                    from public.bet_rating_storico r3 where r3.socio_id = x.id),
        'voti', coalesce((voti ->> x.id::text)::int, 0)) order by u.rating desc)
      into dati
    from public.soci x
    join lateral (select r.rating from public.bet_rating_storico r where r.socio_id = x.id order by r.data desc, r.id desc limit 1) u on true
    left join lateral (select r.giro, r.passo, r.gruppo, r.auto from public.bet_rating_storico r
                       where r.socio_id = x.id and r.fonte = 'questionario' order by r.data desc limit 1) q on true
    where x.attivo;
  elsif adm then
    anteprima := true;
    select jsonb_agg(jsonb_build_object(
        'id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
        'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore,
        'rating', k.rating, 'delta', 0, 'giro', k.giro, 'passo', k.passo, 'gruppo', k.gruppo, 'auto', k.auto,
        'storico', '[]'::jsonb, 'voti', coalesce((voti ->> x.id::text)::int, 0)) order by k.rating desc)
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
declare c public.bet_config; n int;
begin
  perform public._admin_da_codice(p_k);
  select * into c from public.bet_config where id = 1;
  select count(*) - 1 into n from public.soci where attivo;
  return jsonb_build_object(
    'fase', c.fase, 'stato', c.stato, 'scadenza', c.scadenza, 'apertoIl', c.aperto_il, 'chiusoIl', c.chiuso_il,
    'attese', n * (n - 1) + 7 + 1,
    'soci', coalesce((select jsonb_agg(jsonb_build_object(
        'id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''), 'tester', x.bet_tester,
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
    -- solo test: risposte inventate (ma coerenti) per i soci che non sono admin né tester
    if c.fase <> 'test' then raise exception 'La simulazione si può usare solo in test.' using errcode = 'P0001'; end if;
    if c.stato = 'chiuso' then raise exception 'Riapri il questionario prima di simulare.' using errcode = 'P0001'; end if;
    create temp table _bet_veri on commit drop as select id from public.soci where id = a.id or bet_tester;
    delete from public.bet_dirette where socio_id not in (select id from _bet_veri);
    delete from public.bet_h2h where valutatore_id not in (select id from _bet_veri);
    delete from public.bet_pronostici where socio_id not in (select id from _bet_veri);
    delete from public.bet_invii where socio_id not in (select id from _bet_veri);
    -- ogni socio ha una bravura di base, con un po' di differenza tra giro secco e passo gara
    create temp table _bet_forza on commit drop as
      select id, f, least(1, greatest(0, f + (random() - 0.5) * 0.5)) as fg, least(1, greatest(0, f + (random() - 0.5) * 0.5)) as fp
      from (select id, random() as f from public.soci where attivo) t;
    insert into public.bet_dirette (socio_id, domanda, valore)
      select x.id, d, case when d = 6 and random() < 0.3 then null
                           else least(4, greatest(0, round(x.f * 4 + (random() - 0.5) * 2)))::smallint end
      from _bet_forza x cross join generate_series(1, 7) d where x.id not in (select id from _bet_veri);
    insert into public.bet_h2h (valutatore_id, socio_a, socio_b, tipo, valore)
      select v.id, x.id, y.id, t.tipo,
             least(2, greatest(-2, round(case t.tipo when 'giro' then x.fg - y.fg else x.fp - y.fp end * 4 + (random() - 0.5) * 2)))::smallint
      from _bet_forza v, _bet_forza x, _bet_forza y, (values ('giro'), ('passo')) t(tipo)
      where v.id not in (select id from _bet_veri) and x.id < y.id and v.id <> x.id and v.id <> y.id;
    insert into public.bet_pronostici (socio_id, scelto_id)
      select v.id, s.id from _bet_forza v
      cross join lateral (select y.id from _bet_forza y where y.id <> v.id or v.id is not null
                          order by y.f + random() * 0.5 desc limit 1) s
      where v.id not in (select id from _bet_veri);
    insert into public.bet_invii (socio_id) select id from _bet_forza where id not in (select id from _bet_veri);

  elsif p_azione = 'chiudi' then
    if c.stato = 'chiuso' then raise exception 'Il questionario è già chiuso.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico where fonte = 'questionario';
    insert into public.bet_rating_storico (socio_id, rating, giro, passo, gruppo, auto, fonte, nota)
      select k.socio_id, k.rating, k.giro, k.passo, k.gruppo, k.auto, 'questionario', 'Rating iniziale dal questionario'
      from public._bet_calcola() k;
    update public.bet_config set stato = 'chiuso', chiuso_il = now() where id = 1;

  elsif p_azione = 'riapri' then
    if c.fase <> 'test' then raise exception 'Si può riaprire solo in test.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico where fonte = 'questionario';
    update public.bet_config set stato = 'aperto', chiuso_il = null where id = 1;

  elsif p_azione = 'azzera' then
    if c.fase <> 'test' then raise exception 'Si può azzerare solo in test.' using errcode = 'P0001'; end if;
    delete from public.bet_rating_storico;
    delete from public.bet_invii; delete from public.bet_pronostici; delete from public.bet_h2h; delete from public.bet_dirette;
    update public.bet_config set stato = 'aperto', aperto_il = now(), chiuso_il = null, scadenza = null where id = 1;

  elsif p_azione = 'pubblica' then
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

grant execute on function public.bet_salva_h2h(text, uuid, uuid, text, int) to anon, authenticated;
revoke execute on function public._bet_accesso(text, boolean) from public, anon, authenticated;
