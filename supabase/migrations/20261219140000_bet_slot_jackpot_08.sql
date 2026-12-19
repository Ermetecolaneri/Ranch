-- Jackpot più lento: 0,8% di ogni puntata (con i decimali; si assegna arrotondato per difetto).
-- Per restare ≈100% in totale la Finanza esce meno (peso 1,0). Totale pesi 37,35.
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 37.35;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 2.5 then return 'moto'; end if; r := r - 2.5;
  if r < 3.5 then return 'casco'; end if; r := r - 3.5;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 1.0 then return 'sasso'; end if; r := r - 1.0;
  if r < 0.5 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('importo + punt * 0.10' in d) = 0 then raise exception 'contributo non trovato'; end if;
  execute replace(d, 'importo + punt * 0.10', 'importo + punt * 0.008');
end $$;

-- il jackpot si mostra con un decimale
do $$
declare d text; f text;
begin
  foreach f in array array['bet_slot_gira', 'bet_slot_home', 'bet_slot_jackpot'] loop
    select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
     where ns.nspname = 'public' and p.proname = f;
    d := replace(d, '''jackpotValore'', floor(jp_valore)', '''jackpotValore'', round(jp_valore, 1)');
    d := replace(d, '''jackpot'', floor(public._jackpot_matura())', '''jackpot'', round(public._jackpot_matura(), 1)');
    d := replace(d, '''importo'', floor(v)', '''importo'', round(v, 1)');
    execute d;
  end loop;
end $$;
