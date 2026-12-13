-- Slot più generosa: ritorno ≈ 125% (2 LuRanch ×3, 3 gomme ×5)
create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 50 when 'moto' then 30 when 'casco' then 13
                                     when 'gomma' then 5 when 'bandiera' then 2 else 10 end
    when (a = 'luranch')::int + (b = 'luranch')::int + (c = 'luranch')::int = 2 then 3
    else 0 end
$$;
