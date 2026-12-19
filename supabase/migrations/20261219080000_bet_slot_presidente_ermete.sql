-- IL PRESIDENTE non più a sorpresa: scatta con 3 o più facce di Ermete (il Presidente) in qualsiasi punto
-- dei rulli. La faccia del Presidente esce un po' più spesso (peso 1,75 + 0,8): ≈1 giro su 52. Paga puntata × 5.
create or replace function public._slot_simbolo_bonus(p_soci uuid[]) returns text
language plpgsql volatile as $$
declare r double precision := random() * 37.65;
begin
  if r < 1.25 then return 'luranch'; end if; r := r - 1.25;
  if r < 3 then return 'moto'; end if; r := r - 3;
  if r < 4 then return 'casco'; end if; r := r - 4;
  if r < 7 then return 'gomma'; end if; r := r - 7;
  if r < 7.6 then return 'bandiera'; end if; r := r - 7.6;
  if r < 0.8 then return 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; end if;
  return 's:' || p_soci[1 + floor(random() * array_length(p_soci, 1))::int];
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('if bonus_on and random() < 0.02 then' in d) = 0 then raise exception 'trigger presidente non trovato'; end if;
  d := replace(d, 'if bonus_on and random() < 0.02 then',
    'if bonus_on and (select count(*) from unnest(g) x where x = ''s:090e4fe5-cbbf-4b41-8488-61f054b1e407'') >= 3 then');
  execute d;
end $$;
