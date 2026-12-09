-- Ranch Bet: tester. In fase test, oltre all'admin, possono usare la scheda Bet i soci con bet_tester = true
-- (questionario e anteprima della griglia; i comandi admin restano solo all'admin).
-- La simulazione non tocca le risposte dell'admin né quelle dei tester.

alter table public.soci add column if not exists bet_tester boolean not null default false;
update public.soci set bet_tester = true where nome = 'Daniele La Rovere';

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
    -- non tocca le risposte vere: quelle dell'admin e dei tester
    create temp table _bet_veri on commit drop as select id from public.soci where id = a.id or bet_tester;
    delete from public.bet_dirette where socio_id not in (select id from _bet_veri);
    delete from public.bet_h2h where valutatore_id not in (select id from _bet_veri);
    delete from public.bet_pronostici where socio_id not in (select id from _bet_veri);
    delete from public.bet_invii where socio_id not in (select id from _bet_veri);
    create temp table _bet_forza on commit drop as select id, random() as f from public.soci where attivo;

    insert into public.bet_dirette (socio_id, domanda, valore)
      select x.id, d, case when d = 6 and random() < 0.3 then null
                           else least(4, greatest(0, round(x.f * 4 + (random() - 0.5) * 2)))::smallint end
      from _bet_forza x cross join generate_series(1, 7) d where x.id not in (select id from _bet_veri);
    insert into public.bet_h2h (valutatore_id, socio_a, socio_b, valore)
      select v.id, x.id, y.id, least(2, greatest(-2, round((x.f - y.f) * 4 + (random() - 0.5) * 2)))::smallint
      from _bet_forza v, _bet_forza x, _bet_forza y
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

revoke execute on function public._bet_accesso(text, boolean) from public, anon, authenticated;
