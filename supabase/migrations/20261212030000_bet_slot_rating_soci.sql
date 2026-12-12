-- Lu Ranch Slot: rating dei soci nella home della slot, per mostrare le quote del testa a testa quando escono i soci
do $$
declare d text;
begin
  d := pg_get_functiondef('public.bet_slot_home(text)'::regprocedure);
  if position('''numeroGara'', x.numero_gara) order by lower(x.nome))' in d) = 0 then raise exception 'testo non trovato'; end if;
  d := replace(d, '''numeroGara'', x.numero_gara) order by lower(x.nome))',
    '''numeroGara'', x.numero_gara, ''rating'', coalesce((select r.rating from public.bet_rating_storico r where r.socio_id = x.id order by r.data desc, r.id desc limit 1), (select k.rating from public._bet_calcola() k where k.socio_id = x.id), 1000)) order by lower(x.nome))');
  execute d;
end $$;
