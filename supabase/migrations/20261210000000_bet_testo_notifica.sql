-- Ranch Bet: nuovo testo della notifica di apertura
create or replace function public._bet_config_avvisi() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if old.fase = 'test' and new.fase = 'live' then
    perform public._bet_push_tutti('🎲 Ranch Bet è aperto! Giudica gli altri soci in segreto e decidi chi parte favorito. Le quote le fate voi, poi parla la pista 🏁 (entro il ' ||
      to_char(new.scadenza at time zone 'Europe/Rome', 'DD/MM') || ') {APP}#/bet');
  elsif new.fase = 'live' and old.stato = 'aperto' and new.stato = 'chiuso' then
    perform public._bet_push_tutti('🏁 Ranch Bet: le quote di partenza sono uscite! Guarda chi è il favorito. {APP}#/bet');
  end if;
  return new;
end $$;
