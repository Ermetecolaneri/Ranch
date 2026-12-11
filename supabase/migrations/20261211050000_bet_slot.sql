-- Lu Ranch Slot: slot machine con i Ranch Coin. Il giro lo calcola il server (nessuno può barare).
-- 3 rulli × 3 righe, 5 linee (3 righe + 2 diagonali); puntata 1–5 coin, ogni linea paga puntata × moltiplicatore.
-- Simboli e pesi: luranch 2, moto 3, casco 4, gomma 7, bandiera 8, ogni socio 1.75 → ritorno ≈ 92%.
-- 3 uguali: luranch ×100 (Super Porco Dio), moto ×25, casco ×10, stesso socio ×10, gomma ×4, bandiera ×3;
-- 3 soci diversi ×1; 2 moto sulla linea ×2.
-- fase 'test': solo admin e tester; 'live': tutti.

alter table public.bet_config add column if not exists slot_fase text not null default 'test' check (slot_fase in ('test', 'live'));

alter table public.bet_coin drop constraint if exists bet_coin_tipo_check;
alter table public.bet_coin add constraint bet_coin_tipo_check
  check (tipo in ('iniziale', 'ricarica', 'posta', 'rimborso', 'vincita', 'premio', 'admin', 'slot'));

create table if not exists public.bet_slot_giri (
  id       bigint generated always as identity primary key,
  socio_id uuid not null references public.soci(id),
  data     timestamptz not null default now(),
  puntata  int not null check (puntata between 1 and 5),
  griglia  jsonb not null,
  vincita  int not null default 0,
  tipo     text check (tipo in ('normale', 'grande', 'super'))
);
create index if not exists bet_slot_giri_socio on public.bet_slot_giri (socio_id, id desc);
alter table public.bet_slot_giri enable row level security;
revoke all on public.bet_slot_giri from anon, authenticated;

create or replace function public._slot_accesso(p_k text) returns public.soci
language plpgsql stable set search_path = public as $$
declare s public.soci;
begin
  s := public._socio_da_codice(p_k);
  if (select slot_fase from public.bet_config where id = 1) = 'test' and not (s.admin or s.bet_tester) then
    raise exception 'La slot non è ancora aperta.' using errcode = 'P0001';
  end if;
  return s;
end $$;

create or replace function public.bet_slot_visibile(p_k text default null) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo
                   and ((select slot_fase from public.bet_config where id = 1) = 'live' or admin or bet_tester))
$$;

-- un simbolo a caso secondo i pesi; i soci sono 's:<id>'
create or replace function public._slot_simbolo(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 38;
begin
  if r < 2 then return 'luranch'; end if; r := r - 2;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 8 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 25 when 'casco' then 10
                                     when 'gomma' then 4 when 'bandiera' then 3 else 10 end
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
    'soci', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''), 'numeroGara', x.numero_gara) order by lower(x.nome))
                      from public.soci x where x.attivo), '[]'::jsonb),
    'record', coalesce((select jsonb_agg(jsonb_build_object('socio', public._bet_mini(g.socio_id), 'vincita', g.vincita, 'puntata', g.puntata, 'tipo', g.tipo, 'data', g.data) order by g.vincita desc, g.id desc)
                        from (select * from public.bet_slot_giri where tipo in ('grande', 'super') order by vincita desc, id desc limit 5) g), '[]'::jsonb),
    'miei', jsonb_build_object(
       'giri', (select count(*) from public.bet_slot_giri where socio_id = s.id),
       'puntati', coalesce((select sum(puntata) from public.bet_slot_giri where socio_id = s.id), 0),
       'vinti', coalesce((select sum(vincita) from public.bet_slot_giri where socio_id = s.id), 0))
  );
end $$;

create or replace function public.bet_slot_gira(p_k text, p_puntata int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; soci uuid[]; g text[] := array[]::text[]; i int; m int; tot int := 0; maxm int := 0;
        linee jsonb := '[]'::jsonb; tipo text; L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6];
begin
  s := public._slot_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  if p_puntata is null or p_puntata not between 1 and 5 then raise exception 'Puoi puntare da 1 a 5 coin.' using errcode = 'P0001'; end if;
  perform 1 from public.soci where id = s.id for update;
  if exists (select 1 from public.bet_slot_giri where socio_id = s.id and data > now() - interval '1.5 seconds') then
    raise exception 'Aspetta che i rulli si fermino.' using errcode = 'P0001';
  end if;
  if public._bet_saldo(s.id) < p_puntata then raise exception 'Non hai abbastanza coin.' using errcode = 'P0001'; end if;
  select array_agg(id order by id) into soci from public.soci where attivo;
  -- griglia: posizione = colonna*3 + riga
  for i in 1..9 loop g := g || public._slot_simbolo(soci); end loop;
  for i in 0..4 loop
    m := public._slot_linea(g[L[i*3+1]+1], g[L[i*3+2]+1], g[L[i*3+3]+1]);
    if m > 0 then
      linee := linee || jsonb_build_object('i', i, 'molt', m, 'coin', m * p_puntata);
      tot := tot + m * p_puntata; maxm := greatest(maxm, m);
    end if;
  end loop;
  tipo := case when maxm >= 100 then 'super' when maxm >= 10 then 'grande' when tot > 0 then 'normale' end;
  insert into public.bet_slot_giri (socio_id, puntata, griglia, vincita, tipo) values (s.id, p_puntata, to_jsonb(g), tot, tipo);
  if tot - p_puntata <> 0 then
    insert into public.bet_coin (socio_id, importo, tipo, nota)
    values (s.id, tot - p_puntata, 'slot', 'Slot: puntati ' || p_puntata || ', vinti ' || tot);
  end if;
  if tipo = 'super' then
    -- in test l'avviso arriva solo ad admin e tester
    perform public._push(x.id, '🐷 SUPER PORCO DIO! ' || split_part(s.nome, ' ', 1) || ' ha vinto ' || tot || ' coin a Lu Ranch Slot! {APP}#/bet/slot')
      from public.soci x where x.attivo and ((select slot_fase from public.bet_config where id = 1) = 'live' or x.admin or x.bet_tester);
  end if;
  return jsonb_build_object('griglia', to_jsonb(g), 'linee', linee, 'vincita', tot, 'tipo', tipo, 'saldo', public._bet_saldo(s.id));
end $$;

grant execute on function public.bet_slot_visibile(text), public.bet_slot_home(text), public.bet_slot_gira(text, int) to anon, authenticated;
revoke execute on function public._slot_accesso(text), public._slot_simbolo(uuid[]), public._slot_linea(text, text, text) from public, anon, authenticated;
