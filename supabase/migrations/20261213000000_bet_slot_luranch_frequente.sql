-- Slot più generosa e meno "a colpi rari": ritorno ≈ 113%
-- LuRanch più frequente (peso 3 su 39), 3 LuRanch ×50, 2 LuRanch sulla stessa linea ×2
create or replace function public._slot_simbolo(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 39;
begin
  if r < 3 then return 'luranch'; end if; r := r - 3;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 8 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 50 when 'moto' then 30 when 'casco' then 13
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    when (a = 'luranch')::int + (b = 'luranch')::int + (c = 'luranch')::int = 2 then 2
    else 0 end
$$;

-- il Super Porco Dio ora scatta con 3 LuRanch (×50)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('maxm >= 100' in d) = 0 then raise exception 'soglia super non trovata'; end if;
  execute replace(d, 'maxm >= 100', 'maxm >= 50');
end $$;
