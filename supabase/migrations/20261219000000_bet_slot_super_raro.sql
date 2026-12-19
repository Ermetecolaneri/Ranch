-- Super Porco Dio più raro: LuRanch peso 1,25 (3 LuRanch ≈ 1 giro su 4900); totale pesi 36,25
-- e per i soci con slot_tenuta < 1 un Super si tiene solo con probabilità tenuta²
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 36.25;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('random() < tenuta;' in d) = 0 then raise exception 'condizione non trovata'; end if;
  d := replace(d, 'random() < tenuta;', 'random() < case when maxm >= 50 then tenuta * tenuta else tenuta end;');
  execute d;
end $$;
