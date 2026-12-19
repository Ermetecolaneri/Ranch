-- Testa a testa solo con 3 soci tutti diversi sulla linea (≈1 giro su 6-7, prima 1 su 4,5)
-- Bandiera peso 7,6 (3 bandiere ≈1 giro su 25, prima 1 su 29); totale pesi 36,85
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 36.85;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = '_slot_valuta';
  if position('and not (a = b and b = c) then' in d) = 0 then raise exception 'condizione h2h non trovata'; end if;
  d := replace(d, 'and not (a = b and b = c) then', 'and a <> b and b <> c and a <> c then');
  execute d;
end $$;
