-- Ranch Bet, parte 2: scommesse tra soci con i Ranch Coin. Nessun banco: ogni scommessa ha esattamente due soci.
--  * chi propone sceglie mercato, esito (lato sì/no), quota libera e posta; la posta resta bloccata
--  * un solo socio accetta il lato opposto e mette contro = posta × (quota − 1), arrotondato
--  * chi vince incassa posta + contro; proposta non accettata alla chiusura = rimborso
--  * mercati: vincente della gara, testa a testa (A davanti a B), giro più veloce
--  * 1.000 coin a testa all'inizio, +150 il primo di ogni mese; negozio premi pagato dal fondocassa
--  * fase 'test': solo admin e tester (soci.bet_tester); 'live': tutti

alter table public.bet_config add column if not exists scommesse_fase text not null default 'test'
  check (scommesse_fase in ('test', 'live'));

create table if not exists public.bet_eventi (
  id          bigint generated always as identity primary key,
  titolo      text not null check (length(trim(titolo)) between 1 and 80),
  data        date,
  stato       text not null default 'aperto' check (stato in ('aperto', 'chiuso', 'concluso', 'annullato')),
  creato_il   timestamptz not null default now(),
  concluso_il timestamptz
);
create table if not exists public.bet_evento_piloti (
  evento_id   bigint not null references public.bet_eventi(id) on delete cascade,
  socio_id    uuid not null references public.soci(id),
  posizione   smallint,
  giro_veloce boolean not null default false,
  primary key (evento_id, socio_id)
);
create table if not exists public.bet_scommesse (
  id            bigint generated always as identity primary key,
  evento_id     bigint not null references public.bet_eventi(id) on delete cascade,
  mercato       text not null check (mercato in ('vincente', 'h2h', 'giro')),
  soggetto_id   uuid not null references public.soci(id),
  avversario_id uuid references public.soci(id),
  lato          text not null check (lato in ('si', 'no')),
  quota         numeric(8,2) not null check (quota > 1),
  posta         int not null check (posta > 0),
  contro        int not null check (contro > 0),
  proponente_id uuid not null references public.soci(id),
  accettante_id uuid references public.soci(id),
  stato         text not null default 'aperta' check (stato in ('aperta', 'abbinata', 'ritirata', 'scaduta', 'vinta', 'annullata')),
  vincitore_id  uuid references public.soci(id),
  creata_il     timestamptz not null default now(),
  abbinata_il   timestamptz,
  chiusa_il     timestamptz,
  check ((mercato = 'h2h') = (avversario_id is not null)),
  check (avversario_id is null or avversario_id <> soggetto_id),
  check (accettante_id is null or accettante_id <> proponente_id)
);
create index if not exists bet_scommesse_evento on public.bet_scommesse (evento_id);

create table if not exists public.bet_premi (
  id     bigint generated always as identity primary key,
  nome   text not null,
  prezzo int not null check (prezzo > 0),
  ordine int not null default 0,
  attivo boolean not null default true
);
insert into public.bet_premi (nome, prezzo, ordine)
select * from (values ('Adesivi o portachiavi Ranch', 2000, 1), ('Maglietta Ranch', 4000, 2), ('Felpa o cappellino Ranch', 7000, 3)) v
where not exists (select 1 from public.bet_premi);

create table if not exists public.bet_riscatti (
  id            bigint generated always as identity primary key,
  socio_id      uuid not null references public.soci(id),
  premio_id     bigint not null references public.bet_premi(id),
  prezzo        int not null,
  data          timestamptz not null default now(),
  consegnato_il timestamptz
);

-- registro dei coin: il saldo è la somma; niente modifiche, le correzioni sono nuove righe
create table if not exists public.bet_coin (
  id           bigint generated always as identity primary key,
  socio_id     uuid not null references public.soci(id),
  data         timestamptz not null default now(),
  importo      int not null check (importo <> 0),
  tipo         text not null check (tipo in ('iniziale', 'ricarica', 'posta', 'rimborso', 'vincita', 'premio', 'admin')),
  scommessa_id bigint references public.bet_scommesse(id) on delete set null,
  nota         text not null default ''
);
create index if not exists bet_coin_socio on public.bet_coin (socio_id);

alter table public.bet_eventi enable row level security;
alter table public.bet_evento_piloti enable row level security;
alter table public.bet_scommesse enable row level security;
alter table public.bet_premi enable row level security;
alter table public.bet_riscatti enable row level security;
alter table public.bet_coin enable row level security;
revoke all on public.bet_eventi, public.bet_evento_piloti, public.bet_scommesse, public.bet_premi,
              public.bet_riscatti, public.bet_coin from anon, authenticated;

-- ============================================================ aiuti

create or replace function public._bet_saldo(p_socio uuid) returns int
language sql stable set search_path = public as $$
  select coalesce(sum(importo), 0)::int from public.bet_coin where socio_id = p_socio
$$;

create or replace function public._bet_scom_accesso(p_k text) returns public.soci
language plpgsql stable set search_path = public as $$
declare s public.soci;
begin
  s := public._socio_da_codice(p_k);
  if (select scommesse_fase from public.bet_config where id = 1) = 'test' and not (s.admin or s.bet_tester) then
    raise exception 'Le scommesse non sono ancora aperte.' using errcode = 'P0001';
  end if;
  return s;
end $$;

-- 1.000 coin a chi non li ha ancora ricevuti
create or replace function public._bet_coin_iniziali(p_socio uuid) returns void
language sql security definer set search_path = public as $$
  insert into public.bet_coin (socio_id, importo, tipo, nota)
  select p_socio, 1000, 'iniziale', 'Coin di partenza'
  where not exists (select 1 from public.bet_coin where socio_id = p_socio and tipo = 'iniziale')
$$;

create or replace function public.bet_scommesse_visibile(p_k text default null) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.soci where p_k is not null and codice = p_k and attivo
                   and ((select scommesse_fase from public.bet_config where id = 1) = 'live' or admin or bet_tester))
$$;

-- frase dell'esito dal punto di vista di chi sta sul lato indicato
create or replace function public._bet_frase(sc public.bet_scommesse, p_lato text) returns text
language sql stable set search_path = public as $$
  select case sc.mercato
    when 'vincente' then split_part(a.nome, ' ', 1) || case when p_lato = 'si' then ' vince' else ' non vince' end
    when 'giro' then split_part(a.nome, ' ', 1) || case when p_lato = 'si' then ' fa il giro più veloce' else ' non fa il giro più veloce' end
    else case when p_lato = 'si' then split_part(a.nome, ' ', 1) || ' batte ' || split_part(b.nome, ' ', 1)
                                 else split_part(b.nome, ' ', 1) || ' batte ' || split_part(a.nome, ' ', 1) end
  end
  from public.soci a left join public.soci b on b.id = sc.avversario_id where a.id = sc.soggetto_id
$$;

-- vero se chi sta sul lato p_lato scommetterebbe contro sé stesso
create or replace function public._bet_contro_se(p_socio uuid, p_mercato text, p_soggetto uuid, p_avversario uuid, p_lato text) returns boolean
language sql immutable as $$
  select (p_lato = 'no' and p_socio = p_soggetto) or (p_mercato = 'h2h' and p_lato = 'si' and p_socio = p_avversario)
$$;

create or replace function public._bet_mini(p_id uuid) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('id', s.id, 'nome', s.nome, 'foto', coalesce(s.foto_path, '')) from public.soci s where s.id = p_id
$$;

create or replace function public._bet_scommessa_json(sc public.bet_scommesse) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object(
    'id', sc.id, 'evento', sc.evento_id, 'mercato', sc.mercato, 'soggetto', sc.soggetto_id, 'avversario', sc.avversario_id,
    'lato', sc.lato, 'quota', sc.quota, 'posta', sc.posta, 'contro', sc.contro, 'totale', sc.posta + sc.contro,
    'frase', public._bet_frase(sc, sc.lato), 'fraseContro', public._bet_frase(sc, case sc.lato when 'si' then 'no' else 'si' end),
    'proponente', public._bet_mini(sc.proponente_id),
    'accettante', case when sc.accettante_id is null then null else public._bet_mini(sc.accettante_id) end,
    'stato', sc.stato, 'vincitore', sc.vincitore_id, 'creataIl', sc.creata_il)
$$;

-- ============================================================ pagina scommesse

create or replace function public.bet_scom_home(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci;
begin
  s := public._bet_scom_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  return jsonb_build_object(
    'fase', (select scommesse_fase from public.bet_config where id = 1),
    'io', jsonb_build_object('id', s.id, 'saldo', public._bet_saldo(s.id)),
    'eventi', coalesce((select jsonb_agg(jsonb_build_object(
        'id', e.id, 'titolo', e.titolo, 'data', e.data, 'stato', e.stato,
        'piloti', (select jsonb_agg(jsonb_build_object('id', x.id, 'nome', x.nome, 'foto', coalesce(x.foto_path, ''),
                      'numeroGara', x.numero_gara, 'numeroFont', x.numero_font, 'numeroColore', x.numero_colore,
                      'posizione', p.posizione, 'giroVeloce', p.giro_veloce,
                      'rating', coalesce((select r.rating from public.bet_rating_storico r where r.socio_id = x.id
                                          order by r.data desc, r.id desc limit 1), 1000))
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
    'movimenti', coalesce((select jsonb_agg(jsonb_build_object('data', c.data, 'importo', c.importo, 'tipo', c.tipo, 'nota', c.nota) order by c.id desc)
      from (select * from public.bet_coin where socio_id = s.id order by id desc limit 20) c), '[]'::jsonb)
  );
end $$;

create or replace function public.bet_premi_home(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci;
begin
  s := public._bet_scom_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  return jsonb_build_object(
    'saldo', public._bet_saldo(s.id),
    'premi', coalesce((select jsonb_agg(jsonb_build_object('id', p.id, 'nome', p.nome, 'prezzo', p.prezzo) order by p.ordine, p.prezzo)
                       from public.bet_premi p where p.attivo), '[]'::jsonb),
    'riscatti', coalesce((select jsonb_agg(jsonb_build_object('id', r.id, 'socio', public._bet_mini(r.socio_id), 'premio', p.nome,
                       'prezzo', r.prezzo, 'data', r.data, 'consegnatoIl', r.consegnato_il) order by r.data desc)
                       from public.bet_riscatti r join public.bet_premi p on p.id = r.premio_id), '[]'::jsonb)
  );
end $$;

-- ============================================================ scommettere

create or replace function public.bet_proponi(p_k text, p_evento bigint, p_mercato text, p_soggetto uuid, p_avversario uuid,
                                              p_lato text, p_quota numeric, p_posta int) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; e public.bet_eventi; sc public.bet_scommesse; v_contro int; x record;
begin
  s := public._bet_scom_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  select * into e from public.bet_eventi where id = p_evento for update;
  if not found then raise exception 'Gara non trovata.' using errcode = 'P0001'; end if;
  if e.stato <> 'aperto' then raise exception 'Le scommesse su questa gara sono chiuse.' using errcode = 'P0001'; end if;
  if p_mercato not in ('vincente', 'h2h', 'giro') then raise exception 'Tipo di scommessa non valido.' using errcode = 'P0001'; end if;
  if p_lato not in ('si', 'no') then raise exception 'Scegli l''esito.' using errcode = 'P0001'; end if;
  if not exists (select 1 from public.bet_evento_piloti where evento_id = e.id and socio_id = p_soggetto) then
    raise exception 'Il pilota scelto non corre questa gara.' using errcode = 'P0001';
  end if;
  if p_mercato = 'h2h' then
    if p_avversario is null or p_avversario = p_soggetto
       or not exists (select 1 from public.bet_evento_piloti where evento_id = e.id and socio_id = p_avversario) then
      raise exception 'Scegli due piloti diversi della gara.' using errcode = 'P0001';
    end if;
  elsif p_avversario is not null then
    raise exception 'Scommessa non valida.' using errcode = 'P0001';
  end if;
  if public._bet_contro_se(s.id, p_mercato, p_soggetto, p_avversario, p_lato) then
    raise exception 'Non puoi scommettere contro te stesso.' using errcode = 'P0001';
  end if;
  if p_quota is null or p_quota < 1.01 or p_quota > 1000 or p_quota <> round(p_quota, 2) then
    raise exception 'La quota deve essere tra 1,01 e 1000.' using errcode = 'P0001';
  end if;
  if p_posta is null or p_posta < 1 then raise exception 'Scegli quanti coin puntare.' using errcode = 'P0001'; end if;
  perform 1 from public.soci where id = s.id for update;
  if public._bet_saldo(s.id) < p_posta then
    raise exception 'Non hai abbastanza coin: ne hai %.', public._bet_saldo(s.id) using errcode = 'P0001';
  end if;
  v_contro := greatest(1, round(p_posta * (p_quota - 1)))::int;
  insert into public.bet_scommesse (evento_id, mercato, soggetto_id, avversario_id, lato, quota, posta, contro, proponente_id)
  values (e.id, p_mercato, p_soggetto, case when p_mercato = 'h2h' then p_avversario end, p_lato, p_quota, p_posta, v_contro, s.id)
  returning * into sc;
  insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
  values (s.id, -p_posta, 'posta', sc.id, 'Proposta: ' || public._bet_frase(sc, sc.lato));
  -- avviso a chi può accettarla
  for x in select id from public.soci where attivo and id <> s.id
             and ((select scommesse_fase from public.bet_config where id = 1) = 'live' or admin or bet_tester)
             and not public._bet_contro_se(id, sc.mercato, sc.soggetto_id, sc.avversario_id, case sc.lato when 'si' then 'no' else 'si' end) loop
    perform public._push(x.id, '🎲 ' || split_part(s.nome, ' ', 1) || ' scommette «' || public._bet_frase(sc, sc.lato) || '» (' || e.titolo ||
      '). Accetti «' || public._bet_frase(sc, case sc.lato when 'si' then 'no' else 'si' end) || '»? Rischi ' || sc.contro ||
      ', vinci ' || (sc.posta + sc.contro) || ' coin. {APP}#/bet/scommesse');
  end loop;
  return jsonb_build_object('ok', true, 'scommessa', public._bet_scommessa_json(sc), 'saldo', public._bet_saldo(s.id));
end $$;

create or replace function public.bet_accetta(p_k text, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; sc public.bet_scommesse; e public.bet_eventi; lato_acc text;
begin
  s := public._bet_scom_accesso(p_k);
  perform public._bet_coin_iniziali(s.id);
  select * into sc from public.bet_scommesse where id = p_id for update;
  if not found then raise exception 'Scommessa non trovata.' using errcode = 'P0001'; end if;
  if sc.stato <> 'aperta' then raise exception 'Questa scommessa è già stata presa o ritirata.' using errcode = 'P0001'; end if;
  select * into e from public.bet_eventi where id = sc.evento_id;
  if e.stato <> 'aperto' then raise exception 'Le scommesse su questa gara sono chiuse.' using errcode = 'P0001'; end if;
  if sc.proponente_id = s.id then raise exception 'Non puoi accettare una tua scommessa.' using errcode = 'P0001'; end if;
  lato_acc := case sc.lato when 'si' then 'no' else 'si' end;
  if public._bet_contro_se(s.id, sc.mercato, sc.soggetto_id, sc.avversario_id, lato_acc) then
    raise exception 'Non puoi scommettere contro te stesso.' using errcode = 'P0001';
  end if;
  perform 1 from public.soci where id = s.id for update;
  if public._bet_saldo(s.id) < sc.contro then
    raise exception 'Non hai abbastanza coin: servono %, ne hai %.', sc.contro, public._bet_saldo(s.id) using errcode = 'P0001';
  end if;
  update public.bet_scommesse set accettante_id = s.id, stato = 'abbinata', abbinata_il = now() where id = sc.id returning * into sc;
  insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
  values (s.id, -sc.contro, 'posta', sc.id, 'Accettata: ' || public._bet_frase(sc, lato_acc));
  perform public._push(sc.proponente_id, '🤝 ' || split_part(s.nome, ' ', 1) || ' ha accettato la tua scommessa «' ||
    public._bet_frase(sc, sc.lato) || '». In palio ' || (sc.posta + sc.contro) || ' coin. {APP}#/bet/scommesse');
  return jsonb_build_object('ok', true, 'scommessa', public._bet_scommessa_json(sc), 'saldo', public._bet_saldo(s.id));
end $$;

create or replace function public.bet_ritira(p_k text, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; sc public.bet_scommesse;
begin
  s := public._bet_scom_accesso(p_k);
  select * into sc from public.bet_scommesse where id = p_id for update;
  if not found or sc.proponente_id <> s.id then raise exception 'Scommessa non trovata.' using errcode = 'P0001'; end if;
  if sc.stato <> 'aperta' then raise exception 'Questa scommessa è già stata accettata: non si può più ritirare.' using errcode = 'P0001'; end if;
  update public.bet_scommesse set stato = 'ritirata', chiusa_il = now() where id = sc.id;
  insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
  values (s.id, sc.posta, 'rimborso', sc.id, 'Ritirata: ' || public._bet_frase(sc, sc.lato));
  return jsonb_build_object('ok', true, 'saldo', public._bet_saldo(s.id));
end $$;

create or replace function public.bet_riscatta(p_k text, p_premio bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; p public.bet_premi; r bigint; x record;
begin
  s := public._bet_scom_accesso(p_k);
  select * into p from public.bet_premi where id = p_premio and attivo;
  if not found then raise exception 'Premio non trovato.' using errcode = 'P0001'; end if;
  perform 1 from public.soci where id = s.id for update;
  if public._bet_saldo(s.id) < p.prezzo then
    raise exception 'Non hai abbastanza coin: servono %.', p.prezzo using errcode = 'P0001';
  end if;
  insert into public.bet_riscatti (socio_id, premio_id, prezzo) values (s.id, p.id, p.prezzo) returning id into r;
  insert into public.bet_coin (socio_id, importo, tipo, nota) values (s.id, -p.prezzo, 'premio', 'Premio: ' || p.nome);
  for x in select id from public.soci where attivo and admin loop
    perform public._push(x.id, '🎁 ' || s.nome || ' ha riscattato «' || p.nome || '» con ' || p.prezzo || ' coin. Da consegnare! {APP}#/bet/premi');
  end loop;
  return jsonb_build_object('ok', true, 'saldo', public._bet_saldo(s.id));
end $$;

-- ============================================================ admin: gare e risultati

create or replace function public.bet_evento_crea(p_k text, p_titolo text, p_data date, p_piloti uuid[]) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; e bigint;
begin
  a := public._admin_da_codice(p_k);
  if trim(coalesce(p_titolo, '')) = '' then raise exception 'Scrivi il nome della gara.' using errcode = 'P0001'; end if;
  if p_piloti is null or array_length(p_piloti, 1) is null or array_length(p_piloti, 1) < 2 then
    raise exception 'Scegli almeno 2 piloti.' using errcode = 'P0001';
  end if;
  if (select count(*) from public.soci where id = any(p_piloti) and attivo) <> (select count(distinct x) from unnest(p_piloti) x) then
    raise exception 'Pilota non trovato.' using errcode = 'P0001';
  end if;
  insert into public.bet_eventi (titolo, data) values (trim(p_titolo), p_data) returning id into e;
  insert into public.bet_evento_piloti (evento_id, socio_id) select e, x from (select distinct unnest(p_piloti) x) t;
  return jsonb_build_object('ok', true, 'id', e);
end $$;

-- chiude le scommesse di una gara: le proposte non accettate tornano a chi le ha fatte
create or replace function public._bet_evento_chiudi(p_evento bigint) returns void
language plpgsql security definer set search_path = public as $$
declare sc public.bet_scommesse;
begin
  for sc in select * from public.bet_scommesse where evento_id = p_evento and stato = 'aperta' for update loop
    update public.bet_scommesse set stato = 'scaduta', chiusa_il = now() where id = sc.id;
    insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
    values (sc.proponente_id, sc.posta, 'rimborso', sc.id, 'Non accettata: ' || public._bet_frase(sc, sc.lato));
  end loop;
  update public.bet_eventi set stato = 'chiuso' where id = p_evento and stato = 'aperto';
end $$;

create or replace function public.bet_evento_azione(p_k text, p_id bigint, p_azione text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; e public.bet_eventi; sc public.bet_scommesse;
begin
  a := public._admin_da_codice(p_k);
  select * into e from public.bet_eventi where id = p_id for update;
  if not found then raise exception 'Gara non trovata.' using errcode = 'P0001'; end if;
  if p_azione = 'chiudi' then
    if e.stato <> 'aperto' then raise exception 'Le scommesse sono già chiuse.' using errcode = 'P0001'; end if;
    perform public._bet_evento_chiudi(e.id);
  elsif p_azione = 'riapri' then
    if e.stato <> 'chiuso' then raise exception 'Si possono riaprire solo le gare chiuse e senza risultato.' using errcode = 'P0001'; end if;
    update public.bet_eventi set stato = 'aperto' where id = e.id;
  elsif p_azione = 'annulla' then
    if e.stato in ('concluso', 'annullato') then raise exception 'Gara già conclusa.' using errcode = 'P0001'; end if;
    for sc in select * from public.bet_scommesse where evento_id = e.id and stato in ('aperta', 'abbinata') for update loop
      update public.bet_scommesse set stato = 'annullata', chiusa_il = now() where id = sc.id;
      insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
      values (sc.proponente_id, sc.posta, 'rimborso', sc.id, 'Gara annullata: ' || public._bet_frase(sc, sc.lato));
      if sc.accettante_id is not null then
        insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
        values (sc.accettante_id, sc.contro, 'rimborso', sc.id, 'Gara annullata: ' || public._bet_frase(sc, case sc.lato when 'si' then 'no' else 'si' end));
      end if;
    end loop;
    update public.bet_eventi set stato = 'annullato', concluso_il = now() where id = e.id;
  else
    raise exception 'Azione non valida.' using errcode = 'P0001';
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- risultato: ordine d'arrivo (chi non è nell'elenco = ritirato, dietro a tutti) e giro più veloce.
-- Paga le scommesse e, con le scommesse pubbliche, aggiorna il rating dei piloti (Elo).
create or replace function public.bet_evento_risultato(p_k text, p_id bigint, p_ordine uuid[], p_giro uuid) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; e public.bet_eventi; sc public.bet_scommesse; esito boolean; ps int; pa int; vinc uuid; perd uuid;
        n int; pagate int := 0; pari int := 0; r record;
begin
  a := public._admin_da_codice(p_k);
  select * into e from public.bet_eventi where id = p_id for update;
  if not found then raise exception 'Gara non trovata.' using errcode = 'P0001'; end if;
  if e.stato not in ('aperto', 'chiuso') then raise exception 'Il risultato è già stato inserito.' using errcode = 'P0001'; end if;
  if p_ordine is null or array_length(p_ordine, 1) is null then raise exception 'Inserisci l''ordine d''arrivo.' using errcode = 'P0001'; end if;
  if exists (select 1 from unnest(p_ordine) x where not exists (select 1 from public.bet_evento_piloti where evento_id = e.id and socio_id = x))
     or (select count(distinct x) from unnest(p_ordine) x) <> array_length(p_ordine, 1) then
    raise exception 'Ordine d''arrivo non valido.' using errcode = 'P0001';
  end if;
  if p_giro is not null and not exists (select 1 from public.bet_evento_piloti where evento_id = e.id and socio_id = p_giro) then
    raise exception 'Giro veloce non valido.' using errcode = 'P0001';
  end if;
  if e.stato = 'aperto' then perform public._bet_evento_chiudi(e.id); end if;

  update public.bet_evento_piloti p set posizione = o.pos, giro_veloce = (p.socio_id = p_giro)
  from unnest(p_ordine) with ordinality o(x, pos) where p.evento_id = e.id and p.socio_id = o.x;
  update public.bet_evento_piloti set posizione = null, giro_veloce = (socio_id = p_giro)
  where evento_id = e.id and not (socio_id = any(p_ordine));

  for sc in select * from public.bet_scommesse where evento_id = e.id and stato = 'abbinata' for update loop
    select coalesce(posizione, 99) into ps from public.bet_evento_piloti where evento_id = e.id and socio_id = sc.soggetto_id;
    if sc.mercato = 'vincente' then esito := ps = 1;
    elsif sc.mercato = 'giro' then esito := sc.soggetto_id = p_giro;
    else
      select coalesce(posizione, 99) into pa from public.bet_evento_piloti where evento_id = e.id and socio_id = sc.avversario_id;
      if ps = pa then esito := null; else esito := ps < pa; end if;
    end if;
    if esito is null then
      -- entrambi ritirati: nessun vincitore, si rimborsa
      update public.bet_scommesse set stato = 'annullata', chiusa_il = now() where id = sc.id;
      insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota) values
        (sc.proponente_id, sc.posta, 'rimborso', sc.id, 'Pari: ' || public._bet_frase(sc, sc.lato)),
        (sc.accettante_id, sc.contro, 'rimborso', sc.id, 'Pari: ' || public._bet_frase(sc, case sc.lato when 'si' then 'no' else 'si' end));
      pari := pari + 1;
      continue;
    end if;
    if esito = (sc.lato = 'si') then vinc := sc.proponente_id; perd := sc.accettante_id; else vinc := sc.accettante_id; perd := sc.proponente_id; end if;
    update public.bet_scommesse set stato = 'vinta', vincitore_id = vinc, chiusa_il = now() where id = sc.id;
    insert into public.bet_coin (socio_id, importo, tipo, scommessa_id, nota)
    values (vinc, sc.posta + sc.contro, 'vincita', sc.id, 'Vinta: ' || public._bet_frase(sc, case when esito then 'si' else 'no' end));
    perform public._push(vinc, '🏆 Hai vinto ' || (sc.posta + sc.contro) || ' coin: «' || public._bet_frase(sc, case when esito then 'si' else 'no' end) || '» (' || e.titolo || '). {APP}#/bet/scommesse');
    perform public._push(perd, '😬 Scommessa persa: «' || public._bet_frase(sc, case when esito then 'si' else 'no' end) || '» (' || e.titolo || '). {APP}#/bet/scommesse');
    pagate := pagate + 1;
  end loop;

  update public.bet_eventi set stato = 'concluso', concluso_il = now() where id = e.id;

  -- rating dalla pista (solo con le scommesse pubbliche): Elo a coppie, K = 40
  if (select scommesse_fase from public.bet_config where id = 1) = 'live' then
    select count(*) into n from public.bet_evento_piloti where evento_id = e.id;
    for r in
      with base as (
        select p.socio_id, coalesce(p.posizione, 99) as pos,
               coalesce((select rs.rating from public.bet_rating_storico rs where rs.socio_id = p.socio_id order by rs.data desc, rs.id desc limit 1), 1000) as rt
        from public.bet_evento_piloti p where p.evento_id = e.id)
      select x.socio_id, x.rt + 40.0 / greatest(1, n - 1) * sum(
               (case when x.pos < y.pos then 1 when x.pos = y.pos then 0.5 else 0 end) - 1 / (1 + power(10, (y.rt - x.rt) / 400.0))) as nuovo
      from base x join base y on y.socio_id <> x.socio_id group by x.socio_id, x.rt
    loop
      insert into public.bet_rating_storico (socio_id, rating, fonte, nota) values (r.socio_id, round(r.nuovo, 1), 'gara', e.titolo);
    end loop;
  end if;
  return jsonb_build_object('ok', true, 'pagate', pagate, 'pari', pari);
end $$;

create or replace function public.bet_admin_consegna(p_k text, p_id bigint) returns jsonb
language plpgsql security definer set search_path = public as $$
begin
  perform public._admin_da_codice(p_k);
  update public.bet_riscatti set consegnato_il = coalesce(consegnato_il, now()) where id = p_id;
  if not found then raise exception 'Riscatto non trovato.' using errcode = 'P0001'; end if;
  return jsonb_build_object('ok', true);
end $$;

-- test: azzera tutto e ridà 1.000 coin ad admin e tester; pubblica: azzera e apre a tutti con 1.000 coin
create or replace function public.bet_scommesse_fase(p_k text, p_azione text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; f text; x record;
begin
  a := public._admin_da_codice(p_k);
  select scommesse_fase into f from public.bet_config where id = 1 for update;
  if f <> 'test' then raise exception 'Le scommesse sono già pubbliche.' using errcode = 'P0001'; end if;
  if p_azione not in ('azzera', 'pubblica') then raise exception 'Azione non valida.' using errcode = 'P0001'; end if;
  delete from public.bet_coin; delete from public.bet_riscatti; delete from public.bet_scommesse;
  delete from public.bet_evento_piloti; delete from public.bet_eventi;
  delete from public.bet_rating_storico where fonte = 'gara';
  if p_azione = 'pubblica' then
    update public.bet_config set scommesse_fase = 'live' where id = 1;
    for x in select id from public.soci where attivo loop
      perform public._bet_coin_iniziali(x.id);
      perform public._push(x.id, '💰 Le scommesse di Ranch Bet sono aperte! Hai 1.000 Ranch Coin, +150 ogni mese. Sfida gli altri soci e riscatta i premi. {APP}#/bet/scommesse');
    end loop;
  else
    for x in select id from public.soci where attivo and (admin or bet_tester) loop perform public._bet_coin_iniziali(x.id); end loop;
  end if;
  return jsonb_build_object('ok', true);
end $$;

-- ricarica mensile (pg_cron, il primo del mese): +150 coin a tutti, una volta per mese
create or replace function public.bet_ricarica_mensile() returns void
language plpgsql security definer set search_path = public as $$
declare x record; v_nota text := 'Ricarica ' || to_char(now() at time zone 'Europe/Rome', 'MM/YYYY');
begin
  if (select scommesse_fase from public.bet_config where id = 1) <> 'live' then return; end if;
  for x in select id from public.soci s where attivo
             and not exists (select 1 from public.bet_coin c where c.socio_id = s.id and c.tipo = 'ricarica' and c.nota = v_nota) loop
    perform public._bet_coin_iniziali(x.id);
    insert into public.bet_coin (socio_id, importo, tipo, nota) values (x.id, 150, 'ricarica', v_nota);
    perform public._push(x.id, '💰 +150 Ranch Coin: è arrivata la ricarica del mese. {APP}#/bet/scommesse');
  end loop;
end $$;

grant execute on function public.bet_scommesse_visibile(text), public.bet_scom_home(text), public.bet_premi_home(text),
  public.bet_proponi(text, bigint, text, uuid, uuid, text, numeric, int), public.bet_accetta(text, bigint), public.bet_ritira(text, bigint),
  public.bet_riscatta(text, bigint), public.bet_evento_crea(text, text, date, uuid[]), public.bet_evento_azione(text, bigint, text),
  public.bet_evento_risultato(text, bigint, uuid[], uuid), public.bet_admin_consegna(text, bigint), public.bet_scommesse_fase(text, text)
  to anon, authenticated;
revoke execute on function public._bet_saldo(uuid), public._bet_scom_accesso(text), public._bet_coin_iniziali(uuid),
  public._bet_frase(public.bet_scommesse, text), public._bet_contro_se(uuid, text, uuid, uuid, text), public._bet_mini(uuid),
  public._bet_scommessa_json(public.bet_scommesse), public._bet_evento_chiudi(bigint), public.bet_ricarica_mensile()
  from public, anon, authenticated;

-- coin di prova per admin e tester
insert into public.bet_coin (socio_id, importo, tipo, nota)
select s.id, 1000, 'iniziale', 'Coin di partenza' from public.soci s
where s.attivo and (s.admin or s.bet_tester) and not exists (select 1 from public.bet_coin c where c.socio_id = s.id and c.tipo = 'iniziale');

select cron.schedule('bet-ricarica', '20 7 1 * *', 'select public.bet_ricarica_mensile()');
