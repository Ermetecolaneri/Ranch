-- Slot: puntata 10 Joint (foglia d'oro) oltre a 1–5
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('punt not between 1 and 5' in d) = 0 then raise exception 'controllo puntata non trovato'; end if;
  d := replace(d, 'punt not between 1 and 5 then raise exception ''Puoi puntare da 1 a 5 Joint.''',
                  'punt not in (1, 2, 3, 4, 5, 10) then raise exception ''Puoi puntare da 1 a 5 Joint, oppure 10.''');
  execute d;
end $$;
