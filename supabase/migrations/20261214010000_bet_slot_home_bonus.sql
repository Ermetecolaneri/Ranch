-- bet_slot_home dice al client se il socio ha i bonus PIT STOP / DERAPATA
do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace n on n.oid = p.pronamespace
   where n.nspname = 'public' and p.proname = 'bet_slot_home';
  if position('''bonus'',' in d) > 0 then return; end if;
  d := replace(d, '''fase'', (select slot_fase from public.bet_config where id = 1),',
    '''fase'', (select slot_fase from public.bet_config where id = 1),
    ''bonus'', (select slot_bonus_fase from public.bet_config where id = 1) = ''live'' or s.admin or s.bet_tester,');
  execute d;
end $$;
