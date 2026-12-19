-- Ritorno ≈102,5%: testa a testa paga puntata × quota × 32% (prima 50%),
-- PIT STOP 15% quando c'è la coppia (≈1 giro su 16), DERAPATA 3% (≈1 giro su 33). Presidente e premi invariati.
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = '_slot_valuta';
  if position('punt * lb * 0.5' in d) = 0 then raise exception 'h2h non trovato'; end if;
  execute replace(d, 'punt * lb * 0.5', 'punt * lb * 0.32');
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.37' in d) = 0 or position('random() < 0.06' in d) = 0 then raise exception 'soglie non trovate'; end if;
  execute replace(replace(d, 'random() < 0.37', 'random() < 0.15'), 'random() < 0.06', 'random() < 0.03');
end $$;
