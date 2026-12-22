-- Multi bonus: dopo un PIT STOP la DERAPATA scatta nel 25% dei casi (altrimenti 3,5%).
-- Frequenza complessiva della derapata ≈ invariata (1 su ~18), PIT STOP + DERAPATA ≈ 1 giro su 45.
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('if random() < 0.05 then' in d) = 0 then raise exception 'derapata non trovata'; end if;
  d := replace(d, 'p_val := 0; pit := null; der := null; presidente := 0;', 'p_val := 0; pit := null; der := null; presidente := 0; p_der := 0.035;');
  d := replace(d, 'jp_valore numeric;', 'jp_valore numeric; p_der numeric := 0.035;');
  d := replace(d, '                                ''vincita'', vinto, ''molt'', case when vinto > 0 then p_val end, ''griglia'', to_jsonb(g2));
    end if;', '                                ''vincita'', vinto, ''molt'', case when vinto > 0 then p_val end, ''griglia'', to_jsonb(g2));
      p_der := 0.25;
    end if;');
  d := replace(d, 'if random() < 0.05 then', 'if random() < p_der then');
  execute d;
end $$;
