-- Ranch Bet: elenco delle mie scommesse per il riquadro "Il mio conto"
create or replace function public.bet_scom_home(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; prov jsonb;
begin
  s := public._bet_scom_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  -- finché il questionario non è chiuso: rating provvisorio dalle risposte già inviate
  prov := coalesce((select jsonb_object_agg(k.socio_id::text, k.rating) from public._bet_calcola() k), '{}'::jsonb);
  return jsonb_build_object(
    'fase', (select scommesse_fase from public.bet_config where id = 1),
    'io', jsonb_build_object('id', s.id, 'saldo', public._bet_saldo(s.id)),
    'eventi', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'titolo', e.titolo, 'data', e.data, 'stato', e.stato,
        'piloti', (select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
                      'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore,
                      'posizione', p.posizione, 'giroVeloce', p.giro_veloce,
                      'rating', coalesce((select r.rating from public.bet_rating_storico r where r.socio_id = x.id
                                          order by r.data desc, r.id desc limit 1), (prov ->> x.id::text)::numeric, 1000))
                    order by p.posizione nulls last, lower(x.nome))
                   from public.bet_evento_piloti p join public.soci x on x.id = p.socio_id where p.evento_id = e.id),
        'scommesse', coalesce((select jsonb_agg(public._bet_scommessa_json(sc) order by sc.creata_il desc)
                   from public.bet_scommesse sc where sc.evento_id = e.id and sc.stato <> 'ritirata'), '[]'::jsonb))
        order by (e.stato in ('aperto', 'chiuso')) desc, e.data desc nulls last, e.id desc)
      from (select * from public.bet_eventi where stato in ('aperto', 'chiuso')
            union all (select * from public.bet_eventi where stato in ('concluso', 'annullato') order by id desc limit 6)) e), '[]'::jsonb),
    'classifica', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
          'saldo', public._bet_saldo(x.id),
          'inGioco', coalesce((select sum(case when sc.proponente_id = x.id then sc.posta else sc.contro end) from public.bet_scommesse sc
                               where sc.stato in ('aperta', 'abbinata') and (sc.proponente_id = x.id or sc.accettante_id = x.id)), 0),
          'premi', (select count(*) from public.bet_riscatti r where r.socio_id = x.id))
        order by public._bet_saldo(x.id) desc, lower(x.nome))
      from public.soci x where x.attivo and exists (select 1 from public.bet_coin c where c.socio_id = x.id)), '[]'::jsonb),
    'mie', coalesce((select jsonb_agg(jsonb_build_object(
        'id', sc.id, 'gara', e.titolo, 'stato', sc.stato,
        'frase', public._bet_frase(sc, case when sc.proponente_id = s.id then sc.lato else case sc.lato when 'si' then 'no' else 'si' end end),
        'quota', sc.quota, 'rischio', case when sc.proponente_id = s.id then sc.posta else sc.contro end, 'totale', sc.posta + sc.contro,
        'sfidante', case when sc.proponente_id = s.id then case when sc.accettante_id is null then null else public._bet_mini(sc.accettante_id) end
                         else public._bet_mini(sc.proponente_id) end,
        'esito', case when sc.stato = 'vinta' and sc.vincitore_id = s.id then 'vinta' when sc.stato = 'vinta' then 'persa'
                      when sc.stato in ('annullata', 'scaduta') then 'rimborsata' else null end,
        'data', coalesce(sc.chiusa_il, sc.abbinata_il, sc.creata_il))
        order by (sc.stato in ('aperta', 'abbinata')) desc, coalesce(sc.chiusa_il, sc.abbinata_il, sc.creata_il) desc)
      from public.bet_scommesse sc join public.bet_eventi e on e.id = sc.evento_id
      where (sc.proponente_id = s.id or sc.accettante_id = s.id) and sc.stato <> 'ritirata'), '[]'::jsonb),
    'movimenti', coalesce((select jsonb_agg(jsonb_build_object('data', c.data, 'importo', c.importo, 'tipo', c.tipo, 'nota', c.nota) order by c.id desc)
      from (select * from public.bet_coin where socio_id = s.id order by id desc limit 20) c), '[]'::jsonb)
  );
end $$;
