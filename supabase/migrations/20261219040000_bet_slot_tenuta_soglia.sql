-- La regolazione per socio vale solo finché il saldo è ≥ soci.slot_soglia (0 = sempre)
alter table public.soci add column if not exists slot_soglia int not null default 0;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('slot_soglia' in d) > 0 then return; end if;
  if position('tenuta := coalesce((select slot_tenuta from public.soci where id = s.id), 1);' in d) = 0 then raise exception 'riga tenuta non trovata'; end if;
  d := replace(d, 'tenuta := coalesce((select slot_tenuta from public.soci where id = s.id), 1);',
    'tenuta := coalesce((select case when public._bet_saldo(x.id) >= x.slot_soglia then x.slot_tenuta else 1 end from public.soci x where x.id = s.id), 1);');
  execute d;
end $$;

update public.soci set slot_soglia = 2000 where nome ilike 'Daniele%';
