-- Executar em Supabase local com a migração aplicada.
begin;
set local role service_role;
do $$
declare
  usuario uuid := gen_random_uuid();
  ip inet := '2001:db8::c';
  teto integer := 2147483647;
begin
  for i in 1..3 loop
    if public.reservar_leitura(usuario,ip,teto) <> 'ok' then
      raise exception 'Reserva inesperadamente recusada';
    end if;
  end loop;
  if public.reservar_leitura(usuario,'2001:db8::d',teto) <> 'limite' then
    raise exception 'Limite por usuário ignorado';
  end if;
  for i in 4..10 loop
    if public.reservar_leitura(gen_random_uuid(),ip,teto) <> 'ok' then
      raise exception 'Limite por IP atingido antes de 10 reservas';
    end if;
  end loop;
  if public.reservar_leitura(gen_random_uuid(),'2001:0db8:0:0:0:0:0:000c',teto) <> 'limite' then
    raise exception 'Limite por IP ignorado';
  end if;
  if public.reservar_leitura(gen_random_uuid(),'2001:db8::d',teto) <> 'ok' then
    raise exception 'O limite de um IP afetou outro IP';
  end if;
  teto := (select coalesce(sum(leituras), 0) from public.edital_uso
          where dia = (now() at time zone 'America/Sao_Paulo')::date)
      + (select coalesce(sum(leituras), 0) from public.edital_uso_diario
         where dia = (now() at time zone 'America/Sao_Paulo')::date and tipo = 'usuario');
  if public.reservar_leitura(gen_random_uuid(),'2001:db8::d',teto) <> 'cota' then
    raise exception 'Cota global ignorada';
  end if;
end $$;
set local role anon;
insert into public.edital_reportes(hash,campos,comentario)
values (repeat('a',64),array['Banca'],'Conferir');
do $$
begin
  if has_table_privilege('public.edital_leituras','SELECT') or
     has_table_privilege('public.edital_uso','SELECT') or
     has_table_privilege('public.edital_uso_diario','SELECT') or
     has_table_privilege('public.edital_reportes','SELECT') or
     has_column_privilege('public.edital_reportes','criado_em','INSERT') or
     has_function_privilege('public.reservar_leitura(uuid,inet,integer)','EXECUTE') then
    raise exception 'Privilégio indevido para anon';
  end if;
  begin
    insert into public.edital_reportes(hash,campos,comentario)
    values (repeat('b',64),array['Banca'],repeat('x',501));
    raise exception 'Comentário grande aceito';
  exception when check_violation then null;
  end;
end $$;
set local role authenticated;
do $$
begin
  if has_table_privilege('public.edital_uso_diario','SELECT') or
     has_function_privilege('public.reservar_leitura(uuid,inet,integer)','EXECUTE') then
    raise exception 'Privilégio indevido para authenticated';
  end if;
end $$;
rollback;
