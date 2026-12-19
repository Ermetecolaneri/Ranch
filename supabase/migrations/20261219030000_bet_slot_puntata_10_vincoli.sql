-- Puntata 10: vincoli delle tabelle della slot
alter table public.bet_slot_giri drop constraint bet_slot_giri_puntata_check;
alter table public.bet_slot_giri add constraint bet_slot_giri_puntata_check check (puntata in (1, 2, 3, 4, 5, 10));
alter table public.bet_slot_bonus drop constraint bet_slot_bonus_puntata_check;
alter table public.bet_slot_bonus add constraint bet_slot_bonus_puntata_check check (puntata in (1, 2, 3, 4, 5, 10));
