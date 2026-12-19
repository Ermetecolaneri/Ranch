-- Ritorno ≈115%: PIT STOP 37% quando c'è la coppia (≈1 giro su 7), DERAPATA 6% (≈1 giro su 17)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.30' in d) = 0 or position('random() < 0.05' in d) = 0 then raise exception 'soglie non trovate'; end if;
  d := replace(replace(d, 'random() < 0.30', 'random() < 0.37'), 'random() < 0.05', 'random() < 0.06');
  execute d;
end $$;
