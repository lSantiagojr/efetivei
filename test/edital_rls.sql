-- Executar em Supabase local com a migração aplicada.
begin;
set local role service_role;
do $$
declare
  device uuid := gen_random_uuid();
begin
  for i in 1..3 loop
    if public.reservar_leitura(device,2147483647) <> 'ok' then
      raise exception 'Reserva inesperadamente recusada';
    end if;
  end loop;
  if public.reservar_leitura(device,2147483647) <> 'limite' then
    raise exception 'Limite por aparelho ignorado';
  end if;
  if public.reservar_leitura(gen_random_uuid(),0) <> 'cota' then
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
     has_table_privilege('public.edital_reportes','SELECT') or
     has_column_privilege('public.edital_reportes','criado_em','INSERT') or
     has_function_privilege('public.reservar_leitura(uuid,integer)','EXECUTE') then
    raise exception 'Privilégio indevido para anon';
  end if;
  begin
    insert into public.edital_reportes(hash,campos,comentario)
    values (repeat('b',64),array['Banca'],repeat('x',501));
    raise exception 'Comentário grande aceito';
  exception when check_violation then null;
  end;
end $$;
rollback;
