-- Testa a testa: paga OGNI linea con 3 soci tutti diversi (prima solo il migliore della griglia).
-- Per ogni linea vale la sfida con la quota più alta: puntata × quota × 50%.
-- L'evento ora elenca le sfide pagate (linea, i due soci, quota, vincita).
create or replace function public._slot_valuta(g text[], punt int) returns jsonb
language plpgsql stable as $$
declare L int[] := array[0,3,6, 1,4,7, 2,5,8, 0,4,8, 2,4,6]; i int; m int; a text; b text; c text;
        linee jsonb := '[]'::jsonb; tot int := 0; maxm int := 0; partenza boolean := false; oro text := null;
        q numeric; lb numeric; pa text; pb text; sfide jsonb := '[]'::jsonb; h2h int := 0; v int; best numeric := 0;
begin
  for i in 0..4 loop
    a := g[L[i*3+1]+1]; b := g[L[i*3+2]+1]; c := g[L[i*3+3]+1];
    m := public._slot_linea(a, b, c);
    if m > 0 then
      linee := linee || jsonb_build_object('i', i, 'molt', m, 'coin', m * punt);
      tot := tot + m * punt; maxm := greatest(maxm, m);
    end if;
    if i = 1 and a = 'bandiera' and b = 'bandiera' and c = 'bandiera' then partenza := true; end if;
    if a like 's:%' and a = b and b = c then oro := substr(a, 3); end if;
    if a like 's:%' and b like 's:%' and c like 's:%' and a <> b and b <> c and a <> c then
      lb := public._slot_quota(substr(a, 3)::uuid, substr(b, 3)::uuid); pa := a; pb := b;
      q := public._slot_quota(substr(b, 3)::uuid, substr(c, 3)::uuid); if q > lb then lb := q; pa := b; pb := c; end if;
      q := public._slot_quota(substr(a, 3)::uuid, substr(c, 3)::uuid); if q > lb then lb := q; pa := a; pb := c; end if;
      v := round(punt * lb * 0.5)::int; h2h := h2h + v; best := greatest(best, lb);
      sfide := sfide || jsonb_build_object('linea', i, 'a', substr(pa, 3), 'b', substr(pb, 3), 'quota', round(lb, 2), 'vincita', v);
    end if;
  end loop;
  tot := tot + h2h;
  return jsonb_build_object('linee', linee, 'tot', tot, 'maxm', maxm, 'partenza', partenza, 'oro', oro,
    'h2h', case when h2h > 0 then jsonb_build_object('tipo', 'foto_gruppo', 'vincita', h2h, 'quota', round(best, 2), 'sfide', sfide) end);
end $$;
