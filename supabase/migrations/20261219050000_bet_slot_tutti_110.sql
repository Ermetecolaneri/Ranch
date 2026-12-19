-- Tutti uguali (niente regolazioni per socio) e ritorno ≈110%:
-- PIT STOP 30% quando c'è la coppia (≈1 giro su 8), DERAPATA 5% (1 giro su 20)
update public.soci set slot_tenuta = 1, slot_soglia = 0;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.12' in d) = 0 or position('random() < 0.025' in d) = 0 then raise exception 'soglie non trovate'; end if;
  d := replace(replace(d, 'random() < 0.12', 'random() < 0.30'), 'random() < 0.025', 'random() < 0.05');
  execute d;
end $$;
