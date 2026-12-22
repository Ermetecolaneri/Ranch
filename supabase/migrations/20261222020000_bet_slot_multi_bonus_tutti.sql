-- Multi bonus con tutti i bonus: se nel giro è già scattato un bonus (testa a testa, pit stop, Presidente,
-- partenza, socio d'oro) la DERAPATA arriva nel 15% dei casi (altrimenti 2,5%), e i 3 Presidenti contano
-- anche sulla griglia della derapata. Frequenza complessiva della derapata ≈ invariata.
do $$
declare d text; E text := 's:090e4fe5-cbbf-4b41-8488-61f054b1e407';
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('presidente := 0; p_der := 0.035;' in d) = 0 or position('p_der := 0.25;' in d) = 0 or position('if random() < p_der then' in d) = 0 then
    raise exception 'punti di aggancio non trovati';
  end if;
  d := replace(d, 'presidente := 0; p_der := 0.035;', 'presidente := 0; p_der := 0.025; g3 := null;');
  d := replace(d, 'p_der numeric := 0.035;', 'p_der numeric := 0.025;');
  d := replace(d, 'p_der := 0.25;', 'p_der := 0.15;');
  d := replace(d, 'if random() < p_der then', 'if eventi <> ''[]''::jsonb or partenza or oro is not null
       or (select count(*) from unnest(g) x where x = ''' || E || ''') >= 3 then p_der := 0.15; end if;
    if random() < p_der then');
  d := replace(d, 'if bonus_on and (select count(*) from unnest(g) x where x = ''' || E || ''') >= 3 then',
    'if bonus_on and ((select count(*) from unnest(g) x where x = ''' || E || ''') >= 3
       or (g3 is not null and (select count(*) from unnest(g3) x where x = ''' || E || ''') >= 3)) then');
  if position('unnest(g3)' in d) = 0 then raise exception 'presidente non aggiornato'; end if;
  execute d;
end $$;
