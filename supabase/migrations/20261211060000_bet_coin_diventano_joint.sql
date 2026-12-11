-- I Ranch Coin si chiamano Joint: aggiorna i testi (errori, notifiche, note dei movimenti) nelle funzioni del database
do $$
declare r record; d text;
begin
  for r in select p.oid from pg_proc p join pg_namespace n on n.oid = p.pronamespace
           where n.nspname = 'public' and (p.prosrc like '%Ranch Coin%' or p.prosrc like '% coin%' or p.prosrc like '%Coin di%') loop
    d := pg_get_functiondef(r.oid);
    d := replace(replace(replace(d, 'Ranch Coin', 'Joint'), 'Coin di partenza', 'Joint di partenza'), ' coin', ' Joint');
    execute d;
  end loop;
end $$;
update public.bet_coin set nota = replace(nota, 'Coin di partenza', 'Joint di partenza') where nota like '%Coin di partenza%';
