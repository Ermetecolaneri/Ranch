-- "turbo" è sia una variabile sia una colonna: nelle query vale la colonna
do $$
declare d text;
begin
  d := pg_get_functiondef('public.bet_slot_gira(text,integer)'::regprocedure);
  if position(E'AS $function$\ndeclare' in d) = 0 then raise exception 'testo non trovato'; end if;
  d := replace(d, E'AS $function$\ndeclare', E'AS $function$\n#variable_conflict use_column\ndeclare');
  execute d;
end $$;
