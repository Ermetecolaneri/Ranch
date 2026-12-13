-- Avviso push solo a Ermete quando un socio inizia a giocare alla slot
-- (primo giro dopo almeno 10 minuti di pausa; i giri di Ermete non avvisano)
create or replace function public._slot_avviso_ermete() returns trigger
language plpgsql security definer set search_path = public as $$
declare io uuid := '090e4fe5-cbbf-4b41-8488-61f054b1e407';
begin
  if new.socio_id = io then return new; end if;
  if exists (select 1 from public.bet_slot_giri g where g.socio_id = new.socio_id and g.id <> new.id
             and g.data > new.data - interval '10 minutes') then return new; end if;
  perform public._push(io, '🎰 ' || (select split_part(nome, ' ', 1) from public.soci where id = new.socio_id) ||
    ' ha iniziato a giocare alla slot (saldo ' || public._bet_saldo(new.socio_id) || ' Joint). {APP}#/bet/slot');
  return new;
end $$;

drop trigger if exists slot_avviso_ermete on public.bet_slot_giri;
create trigger slot_avviso_ermete after insert on public.bet_slot_giri
  for each row execute function public._slot_avviso_ermete();
