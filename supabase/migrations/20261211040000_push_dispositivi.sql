-- Numero di dispositivi con le notifiche dell'app attive per il socio (per nascondere i riquadri di attivazione)
create or replace function public.push_dispositivi(p_k text) returns int
language sql stable security definer set search_path = public as $$
  select count(*)::int from public.push_iscrizioni i join public.soci s on s.id = i.socio_id where s.codice = p_k and s.attivo
$$;
grant execute on function public.push_dispositivi(text) to anon, authenticated;
