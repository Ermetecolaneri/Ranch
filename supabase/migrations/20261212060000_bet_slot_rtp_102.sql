-- Slot più generosa: ritorno ≈ 102,5% (3 Valtinsu ×30, 3 caschi ×13)
create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 30 when 'casco' then 13
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    else 0 end
$$;
