-- Lu Ranch Slot: turbo più frequente (ritorno ≈ 97–98%)
--  * PARTENZA con 3 bandiere su una qualsiasi delle 3 righe (≈ 1 ogni 35 giri), turbo sempre ≥ ×15
--  * 3 soci diversi: FOTO DI GRUPPO resta come effetto, ma non rimborsa più la puntata
do $$
declare d text;
begin
  d := pg_get_functiondef('public.bet_slot_gira(text,integer)'::regprocedure);
  d := replace(d, 'if i = 1 and a = ''bandiera''', 'if i <= 2 and a = ''bandiera''');
  execute d;
end $$;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 100 when 'moto' then 25 when 'casco' then 10
                                     when 'gomma' then 4 when 'bandiera' then 2 else 10 end
    when (a = 'moto')::int + (b = 'moto')::int + (c = 'moto')::int = 2 then 1
    else 0 end
$$;
