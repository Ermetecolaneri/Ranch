-- Indici per la slot (la tabella dei giri era rallentata, home in timeout)
create index if not exists bet_slot_giri_socio_data on public.bet_slot_giri (socio_id, data desc);
create index if not exists bet_slot_giri_record on public.bet_slot_giri (vincita desc, id desc) where tipo in ('grande', 'super');
