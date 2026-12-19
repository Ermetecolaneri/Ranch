-- JACKPOT del Ranch: il 10% di ogni puntata (giri pagati) va nel montepremi, che sale anche di 1 Joint all'ora.
-- Si vince con 3 LuRanch sulla riga centrale (≈1 giro su 27.000); poi riparte da 300.
-- Per tenere la slot intorno al 102% in totale: testa a testa × 25%, Presidente × 4, pit stop 10%, derapata 2%.
create table if not exists public.bet_jackpot (
  id int primary key default 1 check (id = 1),
  importo numeric not null default 300,
  aggiornato timestamptz not null default now(),
  ultimo_vincitore uuid references public.soci(id),
  ultimo_importo int,
  ultimo_il timestamptz
);
insert into public.bet_jackpot (id) values (1) on conflict do nothing;
alter table public.bet_jackpot enable row level security;

-- aggiunge la crescita oraria maturata e restituisce il montepremi
create or replace function public._jackpot_matura() returns numeric
language plpgsql security definer set search_path = public as $$
declare j public.bet_jackpot; ore int;
begin
  select * into j from public.bet_jackpot where id = 1 for update;
  ore := floor(extract(epoch from now() - j.aggiornato) / 3600);
  if ore > 0 then
    update public.bet_jackpot set importo = importo + ore, aggiornato = aggiornato + ore * interval '1 hour' where id = 1
    returning importo into j.importo;
  end if;
  return j.importo;
end $$;

create or replace function public.bet_slot_jackpot(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; j public.bet_jackpot; v numeric;
begin
  s := public._slot_accesso(p_k);
  v := public._jackpot_matura();
  select * into j from public.bet_jackpot where id = 1;
  return jsonb_build_object('importo', floor(v), 'ultimo', case when j.ultimo_vincitore is not null then
    jsonb_build_object('socio', public._bet_mini(j.ultimo_vincitore), 'importo', j.ultimo_importo, 'data', j.ultimo_il) end);
end $$;
grant execute on function public.bet_slot_jackpot(text) to anon, authenticated;

do $$
declare d text;
begin
  -- testa a testa al 25%
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = '_slot_valuta';
  if position('punt * lb * 0.32' in d) = 0 then raise exception 'h2h non trovato'; end if;
  execute replace(d, 'punt * lb * 0.32', 'punt * lb * 0.25');

  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('jackpot' in d) > 0 then raise exception 'jackpot già presente'; end if;
  if position('random() < 0.15' in d) = 0 or position('random() < 0.03' in d) = 0 or position('presidente := 5 * punt' in d) = 0 then
    raise exception 'soglie non trovate';
  end if;
  d := replace(d, 'random() < 0.15', 'random() < 0.10');
  d := replace(d, 'random() < 0.03', 'random() < 0.02');
  d := replace(d, 'presidente := 5 * punt', 'presidente := 4 * punt');
  d := replace(d, 'presidente int := 0;', 'presidente int := 0; jp int := 0; jp_valore numeric;');
  -- dopo il ciclo dei tentativi: contributo al jackpot e vincita con 3 LuRanch sulla riga centrale
  d := replace(d, '
  if v_turbo and tot < 15 * punt then', '
  jp_valore := public._jackpot_matura();
  if not v_gratis then
    update public.bet_jackpot set importo = importo + punt * 0.10 where id = 1 returning importo into jp_valore;
  end if;
  if g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'' then
    jp := floor(jp_valore)::int; tot := tot + jp; maxm := greatest(maxm, 50);
    update public.bet_jackpot set importo = 300, aggiornato = now(), ultimo_vincitore = s.id, ultimo_importo = jp, ultimo_il = now() where id = 1;
    jp_valore := 300;
    perform public._push(x.id, ''💰 JACKPOT! '' || split_part(s.nome, '' '', 1) || '' ha sbancato il jackpot della Lu Ranch Slot: +'' || jp || '' Joint! {APP}#/bet/slot'')
      from public.soci x where x.attivo;
  end if;

  if v_turbo and tot < 15 * punt then');
  d := replace(d, 'if tipo = ''super'' then', 'if tipo = ''super'' and jp = 0 then');
  d := replace(d, '''presidente'', case when presidente > 0 then presidente end,',
                  '''presidente'', case when presidente > 0 then presidente end, ''jackpot'', case when jp > 0 then jp end, ''jackpotValore'', floor(jp_valore),');
  if position('jp_valore := public._jackpot_matura();' in d) = 0 or position('''jackpotValore''' in d) = 0 or position('jp int := 0' in d) = 0 then
    raise exception 'sostituzioni jackpot non riuscite';
  end if;
  execute d;

  -- la home della slot mostra il jackpot
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_home';
  if position('''jackpot''' in d) = 0 then
    d := replace(d, '''saldo'', public._bet_saldo(s.id),', '''saldo'', public._bet_saldo(s.id),
    ''jackpot'', floor(public._jackpot_matura()),');
    execute d;
  end if;
end $$;
