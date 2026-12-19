-- Slot ≈99-100% in totale (jackpot compreso), premi invariati: solo probabilità più basse.
-- Pesi: LuRanch 1,25 · Valtinsu 2,5 · casco 3,5 · gomma 7 · bandiera 7,6 · Presidente +0,5 · soci 14 (totale 36,35)
-- PIT STOP 7% quando c'è la coppia, DERAPATA 1,5%
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 36.35;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 2.5 then return 'moto'; end if; r := r - 2.5;
  if r < 3.5 then return 'casco'; end if; r := r - 3.5;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 0.5 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < 0.10' in d) = 0 or position('random() < 0.02' in d) = 0 then raise exception 'soglie non trovate'; end if;
  execute replace(replace(d, 'random() < 0.10', 'random() < 0.07'), 'random() < 0.02', 'random() < 0.015');
end $$;
