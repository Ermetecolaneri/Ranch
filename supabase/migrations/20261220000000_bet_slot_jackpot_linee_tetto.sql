-- Jackpot più frequente e con tetto: si vince con 3 LuRanch su QUALSIASI linea (≈1 giro su 5.900,
-- circa una volta a settimana) e non supera mai 5.000 Joint.
create or replace function public._jackpot_matura() returns numeric
language plpgsql security definer set search_path = public as $$
declare j public.bet_jackpot; ore int;
begin
  select * into j from public.bet_jackpot where id = 1 for update;
  ore := floor(extract(epoch from now() - j.aggiornato) / 3600);
  if ore > 0 then
    update public.bet_jackpot set importo = least(5000, importo + ore), aggiornato = aggiornato + ore * interval '1 hour' where id = 1
    returning importo into j.importo;
  end if;
  return j.importo;
end $$;

do $$
declare d text;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('if g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'' then' in d) = 0
     or position('set importo = importo + punt * 0.08' in d) = 0 then raise exception 'jackpot non trovato'; end if;
  d := replace(d, 'if g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'' then',
    'if (g[1] = ''luranch'' and g[4] = ''luranch'' and g[7] = ''luranch'') or (g[2] = ''luranch'' and g[5] = ''luranch'' and g[8] = ''luranch'')
     or (g[3] = ''luranch'' and g[6] = ''luranch'' and g[9] = ''luranch'') or (g[1] = ''luranch'' and g[5] = ''luranch'' and g[9] = ''luranch'')
     or (g[3] = ''luranch'' and g[5] = ''luranch'' and g[7] = ''luranch'') then');
  d := replace(d, 'set importo = importo + punt * 0.08', 'set importo = least(5000, importo + punt * 0.08)');
  execute d;
end $$;
