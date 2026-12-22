-- Ogni bonus che si verifica viene pagato, anche dentro una sequenza:
--  * PIT STOP: la griglia dopo il pit stop viene rivalutata per intero e si paga tutto ciò che è nato in più
--    (tris, testa a testa, 2 LuRanch…), più partenza e socio d'oro se compaiono
--  * IL PRESIDENTE e il JACKPOT contano su ogni griglia del giro (principale, pit stop, derapata)
do $$
declare d text; E text := 's:090e4fe5-cbbf-4b41-8488-61f054b1e407'; vecchio text; nuovo text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';

  vecchio := '      vinto := 0;
      if nuovo = p_sim then
        vinto := p_val * punt; tot := tot + vinto; maxm := greatest(maxm, p_val);
        if p_sim like ''s:%'' then oro := substr(p_sim, 3); end if;
      end if;
      pit := jsonb_build_object(''linea'', p_linea, ''col'', p_cella / 3, ''riga'', p_cella % 3, ''simbolo'', p_sim, ''nuovo'', nuovo,
                                ''vincita'', vinto, ''molt'', case when vinto > 0 then p_val end, ''griglia'', to_jsonb(g2));';
  nuovo := '      v2 := public._slot_valuta(g2, punt);
      vinto := greatest(0, (v2->>''tot'')::int - (v->>''tot'')::int);
      tot := tot + vinto; maxm := greatest(maxm, (v2->>''maxm'')::int);
      if (v2->>''partenza'')::boolean then partenza := true; end if;
      if v2->>''oro'' is not null then oro := v2->>''oro''; end if;
      pit := jsonb_build_object(''linea'', p_linea, ''col'', p_cella / 3, ''riga'', p_cella % 3, ''simbolo'', p_sim, ''nuovo'', nuovo,
                                ''vincita'', vinto, ''molt'', case when nuovo = p_sim then p_val end, ''griglia'', to_jsonb(g2),
                                ''linee'', v2->''linee'', ''h2h'', case when jsonb_typeof(v2->''h2h'') = ''object'' then v2->''h2h'' end);';
  if position(vecchio in d) = 0 then raise exception 'blocco pit stop non trovato'; end if;
  d := replace(d, vecchio, nuovo);
  d := replace(d, 'p_der numeric := 0.025;', 'p_der numeric := 0.025; v2 jsonb;');
  d := replace(d, 'presidente := 0; p_der := 0.025; g3 := null;', 'presidente := 0; p_der := 0.025; g3 := null; g2 := null;');

  -- Presidente su ogni griglia
  vecchio := 'if bonus_on and ((select count(*) from unnest(g) x where x = ''' || E || ''') >= 3
       or (g3 is not null and (select count(*) from unnest(g3) x where x = ''' || E || ''') >= 3)) then';
  if position(vecchio in d) = 0 then raise exception 'presidente non trovato'; end if;
  d := replace(d, vecchio, 'if bonus_on and ((select count(*) from unnest(g) x where x = ''' || E || ''') >= 3
       or (g2 is not null and (select count(*) from unnest(g2) x where x = ''' || E || ''') >= 3)
       or (g3 is not null and (select count(*) from unnest(g3) x where x = ''' || E || ''') >= 3)) then');

  -- Jackpot su ogni griglia
  vecchio := 'if g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'' then';
  if position(vecchio in d) = 0 then raise exception 'jackpot non trovato'; end if;
  d := replace(d, vecchio, 'if (g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'')
     or (g2 is not null and g2[2] = ''luranch'' and g2[5] = ''luranch'' and g2[8] = ''luranch'')
     or (g3 is not null and g3[2] = ''luranch'' and g3[5] = ''luranch'' and g3[8] = ''luranch'') then');
  execute d;
end $$;
