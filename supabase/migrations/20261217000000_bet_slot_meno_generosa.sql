-- Slot un po' meno generosa: ritorno ≈ 110% (premi invariati)
-- pesi: LuRanch 1,75 · Valtinsu 3 · casco 4 · gomma 7 · bandiera 7 · soci 14 (totale 36,75)
-- PIT STOP 12% quando c'è la coppia (≈1 giro su 21), DERAPATA 2,5% (≈1 giro su 40)
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 36.75;
begin
  if r < 1.75 then return 'luranch'; end if; r := r - 1.75;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.25' in d) = 0 or position('random() < 0.05' in d) = 0 then raise exception 'soglie non trovate'; end if;
  d := replace(replace(d, 'random() < 0.25', 'random() < 0.12'), 'random() < 0.05', 'random() < 0.025');
  execute d;
end $$;
