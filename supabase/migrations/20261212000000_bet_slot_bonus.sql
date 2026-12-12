-- Lu Ranch Slot: combinazioni speciali e giri gratis (tutto deciso dal server)
--  * 3 bandiere su una linea  → ×2 e PARTENZA!: 1 giro gratis "turbo"
--  * stesso socio ×3          → ×10 e SOCIO D'ORO: 3 giri gratis
--  * 3 soci diversi           → ×1 e FOTO DI GRUPPO (solo effetto)
-- I giri gratis usano la stessa puntata del giro che li ha fatti vincere e si possono rivincere.
-- Con la bandiera a ×2 (era ×3) il ritorno complessivo, giri gratis compresi, resta intorno al 92%.

create table if not exists public.bet_slot_bonus (
  socio_id uuid primary key references public.soci(id),
  giri     int not null default 0 check (giri >= 0),
  puntata  int not null default 1 check (puntata between 1 and 5)
);
alter table public.bet_slot_bonus enable row level security;
revoke all on public.bet_slot_bonus from anon, authenticated;

alter table public.bet_slot_giri add column if not exists gratis boolean not null default false;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 25 when 'casco' then 10
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    when a like 's:%' and b like 's:%' and c like 's:%' then 1
    when (a = 'moto')::int + (b = 'moto')::int + (c = 'moto')::int = 2 then 2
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
    'giriGratis', coalesce((select giri from public.bet_slot_bonus where socio_id = s.id), 0),
    'puntataGratis', (select puntata from public.bet_slot_bonus where socio_id = s.id and giri > 0),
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
        b public.bet_slot_bonus; gratis boolean := false; punt int := p_puntata; a text; bb text; c text;
        eventi jsonb := '[]'::jsonb; nuovi int := 0; partenza boolean := false; oro text := null; foto boolean := false;
begin
  s := public._slot_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  perform 1 from public.soci where id = s.id for update;
  if exists (select 1 from public.bet_slot_giri where socio_id = s.id and data > now() - interval '1.2 seconds') then
    raise exception 'Aspetta che i rulli si fermino.' using errcode = 'P0001';
  end if;
  -- prima si usano i giri gratis, con la puntata con cui sono stati vinti
  select * into b from public.bet_slot_bonus where socio_id = s.id;
  if found and b.giri > 0 then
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
    if a = 'bandiera' and bb = 'bandiera' and c = 'bandiera' then partenza := true; end if;
    if a like 's:%' and a = bb and bb = c then oro := substr(a, 3); end if;
    if a like 's:%' and bb like 's:%' and c like 's:%' and not (a = bb and bb = c) then foto := true; end if;
  end loop;
  if partenza then nuovi := nuovi + 1; eventi := eventi || jsonb_build_object('tipo', 'partenza', 'giri', 1); end if;
  if oro is not null then nuovi := nuovi + 3; eventi := eventi || jsonb_build_object('tipo', 'socio_oro', 'giri', 3, 'socio', oro); end if;
  if foto then eventi := eventi || jsonb_build_object('tipo', 'foto_gruppo'); end if;
  if nuovi > 0 then
    insert into public.bet_slot_bonus (socio_id, giri, puntata) values (s.id, nuovi, punt)
    on conflict (socio_id) do update set giri = public.bet_slot_bonus.giri + nuovi,
      puntata = case when public.bet_slot_bonus.giri = 0 then excluded.puntata else public.bet_slot_bonus.puntata end;
  end if;

  tipo := case when maxm >= 100 then 'super' when maxm >= 10 then 'grande' when tot > 0 then 'normale' end;
  insert into public.bet_slot_giri (socio_id, puntata, griglia, vincita, tipo, gratis) values (s.id, punt, to_jsonb(g), tot, tipo, gratis);
  if tot - (case when gratis then 0 else punt end) <> 0 then
    insert into public.bet_coin (socio_id, importo, tipo, nota)
    values (s.id, tot - (case when gratis then 0 else punt end), 'slot',
            case when gratis then 'Slot, giro gratis: vinti ' || tot else 'Slot: puntati ' || punt || ', vinti ' || tot end);
  end if;
  if tipo = 'super' then
    perform public._push(x.id, '🐷 SUPER PORCO DIO! ' || split_part(s.nome, ' ', 1) || ' ha vinto ' || tot || ' Joint a Lu Ranch Slot! {APP}#/bet/slot')
      from public.soci x where x.attivo and ((select slot_fase from public.bet_config where id = 1) = 'live' or x.admin or x.bet_tester);
  end if;
  return jsonb_build_object('griglia', to_jsonb(g), 'linee', linee, 'vincita', tot, 'tipo', tipo, 'saldo', public._bet_saldo(s.id),
    'gratis', gratis, 'puntata', punt, 'eventi', eventi,
    'giriGratis', coalesce((select giri from public.bet_slot_bonus where socio_id = s.id), 0));
end $$;
