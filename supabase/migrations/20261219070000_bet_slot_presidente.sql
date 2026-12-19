-- Bonus IL PRESIDENTE: a sorpresa circa 1 giro su 50, paga puntata × 5 (si aggiunge al resto, ritorno ≈125%)
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('presidente' in d) > 0 then return; end if;
  d := replace(d, 'tent int := 0;', 'tent int := 0; presidente int := 0;');
  d := replace(d, 'eventi := ''[]''::jsonb; p_val := 0; pit := null; der := null;',
                  'eventi := ''[]''::jsonb; p_val := 0; pit := null; der := null; presidente := 0;');
  d := replace(d, '
  exit when v_turbo', '
  if bonus_on and random() < 0.02 then
    presidente := 5 * punt; tot := tot + presidente; maxm := greatest(maxm, 5);
  end if;
  exit when v_turbo');
  d := replace(d, '''pitstop'', pit, ''derapata'', der,', '''pitstop'', pit, ''derapata'', der, ''presidente'', case when presidente > 0 then presidente end,');
  if position('presidente := 5 * punt' in d) = 0 or position('''presidente'', case' in d) = 0 or position('presidente := 0;' in d) = 0 then
    raise exception 'sostituzioni non riuscite';
  end if;
  execute d;
end $$;
