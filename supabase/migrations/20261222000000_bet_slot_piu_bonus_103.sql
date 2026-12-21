-- Slot più avvincente, ≈103% (solo probabilità, premi e bonus invariati):
-- PIT STOP 30% quando c'è la coppia (≈1 giro su 11), DERAPATA 5% (1 giro su 20);
-- Valtinsu 1,5 · casco 2,5 · gomma 8 · Finanza 2,4. Totale pesi 37,75.
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 37.75;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 1.5 then return 'moto'; end if; r := r - 1.5;
  if r < 2.5 then return 'casco'; end if; r := r - 2.5;
  if r < 8 then return 'gomma'; end if; r := r - 8;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 2.4 then return 'sasso'; end if; r := r - 2.4;
  if r < 0.5 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.07' in d) = 0 or position('random() < 0.015' in d) = 0 then raise exception 'soglie non trovate'; end if;
  execute replace(replace(d, 'random() < 0.07', 'random() < 0.30'), 'random() < 0.015', 'random() < 0.05');
end $$;
