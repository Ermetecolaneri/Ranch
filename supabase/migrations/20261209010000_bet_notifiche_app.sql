-- Ranch Bet: avvisi solo con le notifiche dell'app (push), niente Telegram.
--  * pubblicazione (test → live): a tutti "questionario aperto"
--  * 2 giorni prima della scadenza (pg_cron ogni mattina): promemoria a chi non ha ancora inviato
--  * tutti hanno inviato: avviso agli admin
--  * chiusura in live: a tutti "quote uscite"
--  * bet_prova_notifica: l'admin si manda l'avviso di prova

alter table public.bet_config add column if not exists promemoria_il timestamptz;

create or replace function public._bet_push_tutti(p_testo text, p_solo_mancanti boolean default false) returns void
language plpgsql security definer set search_path = public as $$
declare s record;
begin
  for s in select x.id from public.soci x where x.attivo
             and (not p_solo_mancanti or not exists (select 1 from public.bet_invii i where i.socio_id = x.id)) loop
    perform public._push(s.id, p_testo);
  end loop;
end $$;

create or replace function public._bet_config_avvisi() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.fase = 'test' and new.fase = 'live' then
    perform public._bet_push_tutti('🎲 Ranch Bet è aperto! Compila il questionario iniziale entro il ' ||
      to_char(new.scadenza at time zone 'Europe/Rome', 'DD/MM') || ': servono le tue risposte per calcolare le quote di partenza. {APP}#/bet');
  elsif new.fase = 'live' and old.stato = 'aperto' and new.stato = 'chiuso' then
    perform public._bet_push_tutti('🏁 Ranch Bet: le quote di partenza sono uscite! Guarda chi è il favorito. {APP}#/bet');
  end if;
  return new;
end $$;
drop trigger if exists bet_config_avvisi on public.bet_config;
create trigger bet_config_avvisi after update on public.bet_config
  for each row execute function public._bet_config_avvisi();

create or replace function public._bet_invio_avviso() returns trigger
language plpgsql security definer set search_path = public as $$
declare s record;
begin
  if (select fase from public.bet_config where id = 1) = 'live'
     and (select count(*) from public.soci x where x.attivo and not exists (select 1 from public.bet_invii i where i.socio_id = x.id)) = 0 then
    for s in select id from public.soci where attivo and admin loop
      perform public._push(s.id, '✅ Ranch Bet: tutti hanno inviato il questionario. Puoi chiudere e calcolare le quote. {APP}#/bet');
    end loop;
  end if;
  return new;
end $$;
drop trigger if exists bet_invio_avviso on public.bet_invii;
create trigger bet_invio_avviso after insert on public.bet_invii
  for each row execute function public._bet_invio_avviso();

create or replace function public.bet_promemoria() returns void
language plpgsql security definer set search_path = public as $$
declare c public.bet_config;
begin
  select * into c from public.bet_config where id = 1 for update;
  if c.fase = 'live' and c.stato = 'aperto' and c.promemoria_il is null and c.scadenza is not null
     and c.scadenza > now() and c.scadenza - now() < interval '2 days 18 hours' then
    perform public._bet_push_tutti('⏰ Ranch Bet: il questionario chiude il ' ||
      to_char(c.scadenza at time zone 'Europe/Rome', 'DD/MM') || '. Mancano le tue risposte! {APP}#/bet', true);
    update public.bet_config set promemoria_il = now() where id = 1;
  end if;
end $$;

create or replace function public.bet_prova_notifica(p_k text) returns jsonb
language plpgsql security definer set search_path = public as $$
declare a public.soci; n int;
begin
  a := public._admin_da_codice(p_k);
  select count(*) into n from public.push_iscrizioni where socio_id = a.id;
  if n = 0 then
    raise exception 'Su nessun tuo dispositivo sono attive le notifiche: attivale dal tuo profilo.' using errcode = 'P0001';
  end if;
  perform public._push(a.id, '🎲 Ranch Bet è aperto! Compila il questionario iniziale: servono le tue risposte per calcolare le quote di partenza. {APP}#/bet');
  return jsonb_build_object('ok', true, 'dispositivi', n);
end $$;

grant execute on function public.bet_prova_notifica(text) to anon, authenticated;
revoke execute on function public._bet_push_tutti(text, boolean), public.bet_promemoria() from public, anon, authenticated;

select cron.schedule('bet-promemoria', '15 8 * * *', 'select public.bet_promemoria()');
