-- Ranch Bet: chat di commenti su ogni scommessa, sempre visibile a tutti

create table if not exists public.bet_commenti (
  id           bigint generated always as identity primary key,
  scommessa_id bigint not null references public.bet_scommesse(id) on delete cascade,
  socio_id     uuid not null references public.soci(id),
  testo        text not null check (length(trim(testo)) between 1 and 300),
  creato_il    timestamptz not null default now()
);
create index if not exists bet_commenti_scommessa on public.bet_commenti (scommessa_id, id);
alter table public.bet_commenti enable row level security;
revoke all on public.bet_commenti from anon, authenticated;

create or replace function public._bet_commento_json(c public.bet_commenti) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object('id', c.id, 'testo', c.testo, 'data', c.creato_il, 'autore', public._bet_mini(c.socio_id))
$$;

create or replace function public._bet_scommessa_json(sc public.bet_scommesse) returns jsonb
language sql stable set search_path = public as $$
  select jsonb_build_object(
    'id', sc.id, 'evento', sc.evento_id, 'mercato', sc.mercato, 'soggetto', sc.soggetto_id, 'avversario', sc.avversario_id,
    'lato', sc.lato, 'quota', sc.quota, 'posta', sc.posta, 'contro', sc.contro, 'totale', sc.posta + sc.contro,
    'frase', public._bet_frase(sc, sc.lato), 'fraseContro', public._bet_frase(sc, case sc.lato when 'si' then 'no' else 'si' end),
    'proponente', public._bet_mini(sc.proponente_id),
    'accettante', case when sc.accettante_id is null then null else public._bet_mini(sc.accettante_id) end,
    'stato', sc.stato, 'vincitore', sc.vincitore_id, 'creataIl', sc.creata_il,
    'commenti', coalesce((select jsonb_agg(public._bet_commento_json(c) order by c.id) from public.bet_commenti c where c.scommessa_id = sc.id), '[]'::jsonb))
$$;

create or replace function public.bet_commenta(p_k text, p_id bigint, p_testo text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare s public.soci; sc public.bet_scommesse; v text := trim(coalesce(p_testo, '')); c public.bet_commenti; x uuid;
begin
  s := public._bet_scom_accesso(p_k);
  select * into sc from public.bet_scommesse where id = p_id;
  if not found or sc.stato = 'ritirata' then raise exception 'Scommessa non trovata.' using errcode = 'P0001'; end if;
  if v = '' then raise exception 'Scrivi il commento.' using errcode = 'P0001'; end if;
  if length(v) > 300 then raise exception 'Il commento può avere al massimo 300 caratteri.' using errcode = 'P0001'; end if;
  if exists (select 1 from public.bet_commenti where socio_id = s.id and creato_il > now() - interval '3 seconds') then
    raise exception 'Aspetta un attimo prima del prossimo commento.' using errcode = 'P0001';
  end if;
  insert into public.bet_commenti (scommessa_id, socio_id, testo) values (sc.id, s.id, v) returning * into c;
  -- avviso ai due giocatori della scommessa (non a chi scrive)
  foreach x in array array_remove(array[sc.proponente_id, sc.accettante_id], null) loop
    if x <> s.id then
      perform public._push(x, '💬 ' || split_part(s.nome, ' ', 1) || ' su «' || public._bet_frase(sc, sc.lato) || '»: ' || left(v, 120) || ' {APP}#/bet/scommesse');
    end if;
  end loop;
  return public._bet_commento_json(c);
end $$;

grant execute on function public.bet_commenta(text, bigint, text) to anon, authenticated;
revoke execute on function public._bet_commento_json(public.bet_commenti) from public, anon, authenticated;
