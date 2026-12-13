-- Premi come prima (2 LuRanch ×2, 3 gomme ×4), ma simboli buoni più frequenti: ritorno ≈ 124%
-- pesi: LuRanch 3,75 · Valtinsu 3,5 · casco 4,5 · gomma 7 · bandiera 8 · soci 14 (totale 40,75)
create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 50 when 'moto' then 30 when 'casco' then 13
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    when (a = 'luranch')::int + (b = 'luranch')::int + (c = 'luranch')::int = 2 then 2
    else 0 end
$$;

create or replace function public._slot_simbolo(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 40.75;
begin
  if r < 3.75 then return 'luranch'; end if; r := r - 3.75;
  if r < 3.5 then return 'moto'; end if; r := r - 3.5;
  if r < 4.5 then return 'casco'; end if; r := r - 4.5;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 8 then return 'bandiera'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;
