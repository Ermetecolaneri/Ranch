-- Regolazione per socio del ritorno della slot (soci.slot_tenuta = probabilità di tenere un giro vincente;
-- se il giro vince e non viene tenuto, la griglia viene rigenerata, max 6 tentativi). 1 = normale.
alter table public.soci add column if not exists slot_tenuta numeric not null default 1;

do $$
declare d text; n int;
begin
  select pg_get_functiondef(p.oid) into d from pg_proc p join pg_namespace ns on ns.oid = p.pronamespace
   where ns.nspname = 'public' and p.proname = 'bet_slot_gira';
  if position('tenuta' in d) > 0 then return; end if;
  d := replace(d, 'vinto int;
begin', 'vinto int; tenuta numeric := 1; tent int := 0;
begin');
  d := replace(d, '  select array_agg(id order by id) into soci from public.soci where attivo;
  for i in 1..9 loop g := g ||', '  select array_agg(id order by id) into soci from public.soci where attivo;
  tenuta := coalesce((select slot_tenuta from public.soci where id = s.id), 1);
  loop
  tent := tent + 1; g := array[]::text[]; tot := 0; maxm := 0; partenza := false; oro := null;
  eventi := ''[]''::jsonb; p_val := 0; pit := null; der := null;
  for i in 1..9 loop g := g ||');
  d := replace(d, '
  if v_turbo and tot < 15 * punt then', '
  exit when v_turbo or tot = 0 or tent >= 6 or random() < tenuta;
  end loop;

  if v_turbo and tot < 15 * punt then');
  if position('end loop;

  if v_turbo' in d) = 0 or position('tent := tent + 1' in d) = 0 or position('tent int := 0' in d) = 0 then
    raise exception 'sostituzioni non riuscite';
  end if;
  execute d;
end $$;

update public.soci set slot_tenuta = 0.36 where nome ilike 'Francesco%';
