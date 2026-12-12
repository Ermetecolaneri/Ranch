-- Lu Ranch Slot: il testa a testa paga.
--  * soci diversi (2 o 3) sulla stessa linea → vincita = puntata × quota più alta × 50% (arrotondata);
--    se succede su più linee vale la quota più alta del giro. Le quote sono quelle delle scommesse (rating).
--  * PARTENZA di nuovo solo con 3 bandiere sulla riga centrale (≈ 1 ogni 100 giri), turbo sempre ≥ ×15
--  * 2 Valtinsu sulla linea non pagano più
-- Ritorno simulato (4 milioni di giri, puntate 1–5): ≈ 99%.

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 25 when 'casco' then 10
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    else 0 end
$$;

create or replace function public._slot_rating(p_socio uuid) returns numeric
language sql stable set search_path = public as $$
  select coalesce((select r.rating from public.bet_rating_storico r where r.socio_id = p_socio order by r.data desc, r.id desc limit 1),
                  (select k.rating from public._bet_calcola() k where k.socio_id = p_socio), 1000)
$$;

-- quota più alta del testa a testa tra due soci (quella dello sfavorito)
create or replace function public._slot_quota(a uuid, b uuid) returns numeric
language sql stable set search_path = public as $$
  select greatest(1 / p, 1 / (1 - p)) from (
    select 1 / (1 + power(10::numeric, (public._slot_rating(b) - public._slot_rating(a)) / 400)) as p) t
$$;

create or replace function public.bet_slot_gira(p_k text, p_puntata int) returns jsonb
language plpgsql security definer set search_path = public as $$
#variable_conflict use_column
declare s public.soci; soci uuid[]; g text[] := array[]::text[]; i int; m int; tot int := 0; maxm int := 0;
        linee jsonb := '[]'::jsonb; tipo text; L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6];
        b public.bet_slot_bonus; v_gratis boolean := false; v_turbo boolean := false; punt int := p_puntata; a text; bb text; c text;
        eventi jsonb := '[]'::jsonb; nuovi int := 0; partenza boolean := false; oro text := null;
        extra int := 0; q numeric; best numeric := 0; h2h int := 0;
begin
  s := public._slot_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  perform 1 from public.soci where id = s.id for update;
  if exists (select 1 from public.bet_slot_giri where socio_id = s.id and data > now() - interval '1.2 seconds') then
    raise exception 'Aspetta che i rulli si fermino.' using errcode = 'P0001';
  end if;
  -- prima il giro turbo, poi gli altri giri gratis, con la puntata con cui sono stati vinti
  select * into b from public.bet_slot_bonus where socio_id = s.id;
  if found and b.turbo > 0 then
    v_gratis := true; v_turbo := true; punt := b.puntata;
    update public.bet_slot_bonus set turbo = turbo - 1 where socio_id = s.id;
  elsif found and b.giri > 0 then
    v_gratis := true; punt := b.puntata;
    update public.bet_slot_bonus set giri = giri - 1 where socio_id = s.id;
  else
    if punt is null or punt not between 1 and 5 then raise exception 'Puoi puntare da 1 a 5 Joint.' using errcode = 'P0001'; end if;
    if public._bet_saldo(s.id) < punt then raise exception 'Non hai abbastanza Joint.' using errcode = 'P0001'; end if;
  end if;

  select array_agg(id order by id) into soci from public.soci where attivo;
  for i in 1..9 loop g := g || public._slot_simbolo(soci); end loop;
  for i in 0..4 loop
    a := g[L[i*3+1]+1]; bb := g[L[i*3+2]+1]; c := g[L[i*3+3]+1];
    m := public._slot_linea(a, bb, c);
    if m > 0 then
      linee := linee || jsonb_build_object('i', i, 'molt', m, 'coin', m * punt);
      tot := tot + m * punt; maxm := greatest(maxm, m);
    end if;
    if i = 1 and a = 'bandiera' and bb = 'bandiera' and c = 'bandiera' then partenza := true; end if;
    if a like 's:%' and a = bb and bb = c then oro := substr(a, 3); end if;
    if a like 's:%' and bb like 's:%' and c like 's:%' and not (a = bb and bb = c) then
      if a <> bb then q := public._slot_quota(substr(a, 3)::uuid, substr(bb, 3)::uuid); best := greatest(best, q); end if;
      if bb <> c then q := public._slot_quota(substr(bb, 3)::uuid, substr(c, 3)::uuid); best := greatest(best, q); end if;
      if a <> c then q := public._slot_quota(substr(a, 3)::uuid, substr(c, 3)::uuid); best := greatest(best, q); end if;
    end if;
  end loop;
  if best > 0 then
    h2h := round(punt * best * 0.5)::int;
    tot := tot + h2h;
    eventi := eventi || jsonb_build_object('tipo', 'foto_gruppo', 'vincita', h2h, 'quota', round(best, 2));
  end if;
  -- il turbo garantisce almeno ×15
  if v_turbo and tot < 15 * punt then
    extra := 15 * punt - tot; tot := 15 * punt; maxm := greatest(maxm, 15);
  end if;
  if v_turbo then eventi := eventi || jsonb_build_object('tipo', 'turbo15', 'extra', extra); end if;
  if oro is not null then nuovi := nuovi + 3; eventi := eventi || jsonb_build_object('tipo', 'socio_oro', 'giri', 3, 'socio', oro); end if;
  if partenza then eventi := eventi || jsonb_build_object('tipo', 'partenza', 'giri', 1); end if;
  if nuovi > 0 or partenza then
    insert into public.bet_slot_bonus (socio_id, giri, turbo, puntata) values (s.id, nuovi, case when partenza then 1 else 0 end, punt)
    on conflict (socio_id) do update set giri = public.bet_slot_bonus.giri + nuovi,
      turbo = public.bet_slot_bonus.turbo + case when partenza then 1 else 0 end,
      puntata = case when public.bet_slot_bonus.giri + public.bet_slot_bonus.turbo = 0 then excluded.puntata else public.bet_slot_bonus.puntata end;
  end if;

  tipo := case when maxm >= 100 then 'super' when maxm >= 10 then 'grande' when tot > 0 then 'normale' end;
  insert into public.bet_slot_giri (socio_id, puntata, griglia, vincita, tipo, gratis, turbo) values (s.id, punt, to_jsonb(g), tot, tipo, v_gratis, v_turbo);
  if tot - (case when v_gratis then 0 else punt end) <> 0 then
    insert into public.bet_coin (socio_id, importo, tipo, nota)
    values (s.id, tot - (case when v_gratis then 0 else punt end), 'slot',
            case when v_turbo then 'Slot, giro turbo: vinti ' || tot when v_gratis then 'Slot, giro gratis: vinti ' || tot
                 else 'Slot: puntati ' || punt || ', vinti ' || tot end);
  end if;
  if tipo = 'super' then
    perform public._push(x.id, '🐷 SUPER PORCO DIO! ' || split_part(s.nome, ' ', 1) || ' ha vinto ' || tot || ' Joint a Lu Ranch Slot! {APP}#/bet/slot')
      from public.soci x where x.attivo and ((select slot_fase from public.bet_config where id = 1) = 'live' or x.admin or x.bet_tester);
  end if;
  return jsonb_build_object('griglia', to_jsonb(g), 'linee', linee, 'vincita', tot, 'tipo', tipo, 'saldo', public._bet_saldo(s.id),
    'gratis', v_gratis, 'turbo', v_turbo, 'extra', extra, 'puntata', punt, 'eventi', eventi,
    'giriGratis', coalesce((select giri + turbo from public.bet_slot_bonus where socio_id = s.id), 0),
    'turboPronto', coalesce((select turbo from public.bet_slot_bonus where socio_id = s.id), 0) > 0);
end $$;

revoke execute on function public._slot_rating(uuid), public._slot_quota(uuid, uuid) from public, anon, authenticated;
