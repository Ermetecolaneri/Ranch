-- Jackpot all'1,5% di ogni puntata. Per restare ≈100% in totale la Finanza esce meno (peso 1,05). Totale pesi 37,4.
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 37.4;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 2.5 then return 'moto'; end if; r := r - 2.5;
  if r < 3.5 then return 'casco'; end if; r := r - 3.5;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 1.05 then return 'sasso'; end if; r := r - 1.05;
  if r < 0.5 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('importo + punt * 0.08' in d) = 0 then raise exception 'contributo non trovato'; end if;
  execute replace(d, 'importo + punt * 0.08', 'importo + punt * 0.015');
end $$;
