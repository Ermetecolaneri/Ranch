-- Lu Ranch Slot: nuovi bonus PIT STOP e DERAPATA (in test per admin e tester)
--  * pesi simboli con i bonus: LuRanch 3 · Valtinsu 3 · casco 4 · gomma 7 · bandiera 8 · soci 14 (totale 39)
--  * PIT STOP: su una linea 2 Valtinsu, 2 caschi o 2 facce dello stesso socio (non già tris);
--    1 volta su 4 le due colonne si bloccano e la terza rigira: se completa il tris paga come sempre
--  * DERAPATA: 1 giro su 20, le righe scorrono di lato e cade una griglia nuova, pagata per intero
--  Ritorno simulato ≈ 130% (premi invariati)

alter table public.bet_config add column if not exists slot_bonus_fase text not null default 'test';

-- pesi per chi ha i bonus (in test: admin e tester); gli altri restano sui pesi attuali
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 39;
begin
  if r < 3 then return 'luranch'; end if; r := r - 3;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 8 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

-- valuta una griglia: linee pagate, testa a testa, partenza, socio d'oro
create or replace function public._slot_valuta(g text[], punt int) returns jsonb
language plpgsql stable as $$
declare L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6]; i int; m int; a text; b text; c text;
        linee jsonb := '[]'::jsonb; tot int := 0; maxm int := 0; partenza boolean := false; oro text := null;
        q numeric; best numeric := 0; h2h int := 0;
begin
  for i in 0..4 loop
    a := g[L[i*3+1]+1]; b := g[L[i*3+2]+1]; c := g[L[i*3+3]+1];
    m := public._slot_linea(a, b, c);
    if m > 0 then
      linee := linee || jsonb_build_object('i', i, 'molt', m, 'coin', m * punt);
      tot := tot + m * punt; maxm := greatest(maxm, m);
    end if;
    if i = 1 and a = 'bandiera' and b = 'bandiera' and c = 'bandiera' then partenza := true; end if;
    if a like 's:%' and a = b and b = c then oro := substr(a, 3); end if;
    if a like 's:%' and b like 's:%' and c like 's:%' and not (a = b and b = c) then
      if a <> b then q := public._slot_quota(substr(a, 3)::uuid, substr(b, 3)::uuid); best := greatest(best, q); end if;
      if b <> c then q := public._slot_quota(substr(b, 3)::uuid, substr(c, 3)::uuid); best := greatest(best, q); end if;
      if a <> c then q := public._slot_quota(substr(a, 3)::uuid, substr(c, 3)::uuid); best := greatest(best, q); end if;
    end if;
  end loop;
  if best > 0 then h2h := round(punt * best * 0.5)::int; tot := tot + h2h; end if;
  return jsonb_build_object('linee', linee, 'tot', tot, 'maxm', maxm, 'partenza', partenza, 'oro', oro,
    'h2h', case when best > 0 then jsonb_build_object('tipo', 'foto_gruppo', 'vincita', h2h, 'quota', round(best, 2)) end);
end $$;

create or replace function public.bet_slot_gira(p_k text, p_puntata integer) returns jsonb
language plpgsql security definer set search_path to 'public' as $function$
#variable_conflict use_column
declare s public.soci; soci uuid[]; g text[] := array[]::text[]; g2 text[]; g3 text[]; i int; r int;
        tot int := 0; maxm int := 0; tipo text; L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6];
        b public.bet_slot_bonus; v_gratis boolean := false; v_turbo boolean := false; punt int := p_puntata;
        a text; bb text; c text; eventi jsonb := '[]'::jsonb; nuovi int := 0; partenza boolean := false; oro text := null;
        extra int := 0; v jsonb; v3 jsonb; bonus_on boolean;
        p_val int := 0; p_val_i int; p_linea int; p_cella int; p_sim text; p_best text; nuovo text; pit jsonb := null; der jsonb := null; vinto int;
begin
  s := public._slot_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  perform 1 from public.soci where id = s.id for update;
  if exists (select 1 from public.bet_slot_giri where socio_id = s.id and data > now() - interval '1.2 seconds') then
    raise exception 'Aspetta che i rulli si fermino.' using errcode = 'P0001';
  end if;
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
  bonus_on := (select slot_bonus_fase from public.bet_config where id = 1) = 'live' or s.admin or s.bet_tester;

  select array_agg(id order by id) into soci from public.soci where attivo;
  for i in 1..9 loop g := g || case when bonus_on then public._slot_simbolo_bonus(soci) else public._slot_simbolo(soci) end; end loop;

  -- giro principale
  v := public._slot_valuta(g, punt);
  tot := (v->>'tot')::int; maxm := (v->>'maxm')::int;
  partenza := (v->>'partenza')::boolean; oro := v->>'oro';
  if v->'h2h' is not null and jsonb_typeof(v->'h2h') = 'object' then eventi := eventi || (v->'h2h'); end if;

  -- PIT STOP: 2 uguali (Valtinsu, casco o stesso socio) su una linea, 1 volta su 4
  if bonus_on then
    for i in 0..4 loop
      a := g[L[i*3+1]+1]; bb := g[L[i*3+2]+1]; c := g[L[i*3+3]+1];
      continue when a = bb and bb = c;
      if a = bb then p_sim := a; r := L[i*3+3];
      elsif bb = c then p_sim := bb; r := L[i*3+1];
      elsif a = c then p_sim := a; r := L[i*3+2];
      else continue; end if;
      p_val_i := case when p_sim = 'moto' then 30 when p_sim = 'casco' then 13 when p_sim like 's:%' then 10 else 0 end;
      if p_val_i > p_val then p_val := p_val_i; p_linea := i; p_cella := r; p_best := p_sim; end if;
    end loop;
    if p_val > 0 and random() < 0.25 then
      p_sim := p_best;
      nuovo := public._slot_simbolo_bonus(soci);
      g2 := g; g2[p_cella + 1] := nuovo;
      vinto := 0;
      if nuovo = p_sim then
        vinto := p_val * punt; tot := tot + vinto; maxm := greatest(maxm, p_val);
        if p_sim like 's:%' then oro := substr(p_sim, 3); end if;
      end if;
      pit := jsonb_build_object('linea', p_linea, 'col', p_cella / 3, 'riga', p_cella % 3, 'simbolo', p_sim, 'nuovo', nuovo,
                                'vincita', vinto, 'molt', case when vinto > 0 then p_val end, 'griglia', to_jsonb(g2));
    end if;

    -- DERAPATA: 1 giro su 20, griglia nuova pagata per intero
    if random() < 0.05 then
      g3 := array[]::text[];
      for i in 1..9 loop g3 := g3 || public._slot_simbolo_bonus(soci); end loop;
      v3 := public._slot_valuta(g3, punt);
      tot := tot + (v3->>'tot')::int; maxm := greatest(maxm, (v3->>'maxm')::int);
      if (v3->>'partenza')::boolean then partenza := true; end if;
      if v3->>'oro' is not null then oro := v3->>'oro'; end if;
      der := jsonb_build_object('griglia', to_jsonb(g3), 'linee', v3->'linee', 'vincita', (v3->>'tot')::int,
                                'h2h', case when jsonb_typeof(v3->'h2h') = 'object' then v3->'h2h' end);
    end if;
  end if;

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

  tipo := case when maxm >= 50 then 'super' when maxm >= 10 then 'grande' when tot > 0 then 'normale' end;
  insert into public.bet_slot_giri (socio_id, puntata, griglia, vincita, tipo, gratis, turbo)
  values (s.id, punt, to_jsonb(g), tot, tipo, v_gratis, v_turbo);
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
  return jsonb_build_object('griglia', to_jsonb(g), 'linee', v->'linee', 'vinciGiro', (v->>'tot')::int,
    'vincita', tot, 'tipo', tipo, 'saldo', public._bet_saldo(s.id),
    'gratis', v_gratis, 'turbo', v_turbo, 'extra', extra, 'puntata', punt, 'eventi', eventi,
    'pitstop', pit, 'derapata', der,
    'giriGratis', coalesce((select giri + turbo from public.bet_slot_bonus where socio_id = s.id), 0),
    'turboPronto', coalesce((select turbo from public.bet_slot_bonus where socio_id = s.id), 0) > 0);
end $function$;
