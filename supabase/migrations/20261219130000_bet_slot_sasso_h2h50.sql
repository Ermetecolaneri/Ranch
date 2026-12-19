-- Testa a testa torna al 50%. Per restare ≈100% in totale (jackpot compreso) senza toccare i premi
-- entra un simbolo che non paga: il SASSO (peso 2,2). Totale pesi 38,55.
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 38.55;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 2.5 then return 'moto'; end if; r := r - 2.5;
  if r < 3.5 then return 'casco'; end if; r := r - 3.5;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 2.2 then return 'sasso'; end if; r := r - 2.2;
  if r < 0.5 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

create or replace function public._slot_linea(a text, b text, c text) returns int
language sql immutable as $$
  select case
    when a = b and b = c then case a when 'luranch' then 50 when 'moto' then 30 when 'casco' then 13
                                     when 'gomma' then 4 when 'bandiera' then 2 when 'sasso' then 0 else 10 end
    when (a = 'luranch')::int + (b = 'luranch')::int + (c = 'luranch')::int = 2 then 2
    else 0 end
$$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = '_slot_valuta';
  if position('punt * lb * 0.25' in d) = 0 then raise exception 'h2h non trovato'; end if;
  execute replace(d, 'punt * lb * 0.25', 'punt * lb * 0.5');
end $$;
