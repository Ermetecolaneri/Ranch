-- Lu Ranch Slot: il giro turbo paga sempre almeno ×15 la puntata.
--  * PARTENZA solo con 3 bandiere sulla riga centrale (≈ 1 ogni 100 giri) → 1 giro turbo
--  * il giro turbo paga il massimo tra la vincita normale e 15 × puntata
--  * 2 Valtinsu sulla linea: ×1 (rimborso) invece di ×2
-- Ritorno complessivo simulato (5 milioni di giri): ≈ 94%.

alter table public.bet_slot_bonus add column if not exists turbo int not null default 0 check (turbo >= 0);
alter table public.bet_slot_giri add column if not exists turbo boolean not null default false;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 25 when 'casco' then 10
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    when a like 's:%' and b like 's:%' and c like 's:%' then 1
    when (a = 'moto')::int + (b = 'moto')::int + (c = 'moto')::int = 2 then 1
    else 0 end
$$;

create or replace function public.bet_slot_home(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci;
begin
  s := public._slot_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  return jsonb_build_object(
    'fase', (select slot_fase from public.bet_config where id = 1),
    'saldo', public._bet_saldo(s.id),
    'giriGratis', coalesce((select giri + turbo from public.bet_slot_bonus where socio_id = s.id), 0),
    'turbo', coalesce((select turbo from public.bet_slot_bonus where socio_id = s.id), 0),
    'soci', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''), 'numeroGara', x.numero_gara) order by lower(x.nome))
                      from public.soci x where x.attivo), '[]'::jsonb),
    'record', coalesce((select jsonb_agg(jsonb_build_object('socio', public._bet_mini(g.socio_id), 'vincita', g.vincita, 'puntata', g.puntata, 'tipo', g.tipo, 'data', g.data) order by g.vincita desc, g.id desc)
                        from (select * from public.bet_slot_giri where tipo in ('grande', 'super') order by vincita desc, id desc limit 5) g), '[]'::jsonb),
    'miei', jsonb_build_object(
       'giri', (select count(*) from public.bet_slot_giri where socio_id = s.id),
       'puntati', coalesce((select sum(puntata) from public.bet_slot_giri where socio_id = s.id and not gratis), 0),
       'vinti', coalesce((select sum(vincita) from public.bet_slot_giri where socio_id = s.id), 0))
  );
end $$;

create or replace function public.bet_slot_gira(p_k text, p_puntata int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; soci uuid[]; g text[] := array[]::text[]; i int; m int; tot int := 0; maxm int := 0;
        linee jsonb := '[]'::jsonb; tipo text; L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6];
        b public.bet_slot_bonus; gratis boolean := false; turbo boolean := false; punt int := p_puntata; a text; bb text; c text;
        eventi jsonb := '[]'::jsonb; nuovi int := 0; partenza boolean := false; oro text := null; foto boolean := false; extra int := 0;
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
    gratis := true; turbo := true; punt := b.puntata;
    update public.bet_slot_bonus set turbo = turbo - 1 where socio_id = s.id;
  elsif found and b.giri > 0 then
    gratis := true; punt := b.puntata;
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
    if a like 's:%' and bb like 's:%' and c like 's:%' and not (a = bb and bb = c) then foto := true; end if;
  end loop;
  -- il turbo garantisce almeno ×15
  if turbo and tot < 15 * punt then
    extra := 15 * punt - tot; tot := 15 * punt; maxm := greatest(maxm, 15);
  end if;
  if turbo then eventi := eventi || jsonb_build_object('tipo', 'turbo15', 'extra', extra); end if;
  if oro is not null then nuovi := nuovi + 3; eventi := eventi || jsonb_build_object('tipo', 'socio_oro', 'giri', 3, 'socio', oro); end if;
  if foto then eventi := eventi || jsonb_build_object('tipo', 'foto_gruppo'); end if;
  if partenza then eventi := eventi || jsonb_build_object('tipo', 'partenza', 'giri', 1); end if;
  if nuovi > 0 or partenza then
    insert into public.bet_slot_bonus (socio_id, giri, turbo, puntata) values (s.id, nuovi, case when partenza then 1 else 0 end, punt)
    on conflict (socio_id) do update set giri = public.bet_slot_bonus.giri + nuovi,
      turbo = public.bet_slot_bonus.turbo + case when partenza then 1 else 0 end,
      puntata = case when public.bet_slot_bonus.giri + public.bet_slot_bonus.turbo = 0 then excluded.puntata else public.bet_slot_bonus.puntata end;
  end if;

  tipo := case when maxm >= 100 then 'super' when maxm >= 10 then 'grande' when tot > 0 then 'normale' end;
  insert into public.bet_slot_giri (socio_id, puntata, griglia, vincita, tipo, gratis, turbo) values (s.id, punt, to_jsonb(g), tot, tipo, gratis, turbo);
  if tot - (case when gratis then 0 else punt end) <> 0 then
    insert into public.bet_coin (socio_id, importo, tipo, nota)
    values (s.id, tot - (case when gratis then 0 else punt end), 'slot',
            case when turbo then 'Slot, giro turbo: vinti ' || tot when gratis then 'Slot, giro gratis: vinti ' || tot
                 else 'Slot: puntati ' || punt || ', vinti ' || tot end);
  end if;
  if tipo = 'super' then
    perform public._push(x.id, '🐷 SUPER PORCO DIO! ' || split_part(s.nome, ' ', 1) || ' ha vinto ' || tot || ' Joint a Lu Ranch Slot! {APP}#/bet/slot')
      from public.soci x where x.attivo and ((select slot_fase from public.bet_config where id = 1) = 'live' or x.admin or x.bet_tester);
  end if;
  return jsonb_build_object('griglia', to_jsonb(g), 'linee', linee, 'vincita', tot, 'tipo', tipo, 'saldo', public._bet_saldo(s.id),
    'gratis', gratis, 'turbo', turbo, 'extra', extra, 'puntata', punt, 'eventi', eventi,
    'giriGratis', coalesce((select giri + turbo from public.bet_slot_bonus where socio_id = s.id), 0),
    'turboPronto', coalesce((select turbo from public.bet_slot_bonus where socio_id = s.id), 0) > 0);
end $$;
