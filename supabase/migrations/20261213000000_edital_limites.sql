create table public.edital_uso_diario (
 dia date not null,
 tipo text not null check (tipo in ('usuario', 'ip')),
 chave text not null,
 leituras integer not null check (
   leituras between 1 and case tipo when 'usuario' then 3 else 10 end
 ),
 primary key (dia, tipo, chave)
);
alter table public.edital_uso_diario enable row level security;
revoke all on public.edital_uso_diario from public, anon, authenticated;
grant select, insert, update on public.edital_uso_diario to service_role;

drop function public.reservar_leitura(uuid, integer);
create function public.reservar_leitura(p_usuario uuid, p_ip inet, p_teto integer)
returns text language plpgsql security invoker set search_path = '' as $$
declare
 hoje date := (now() at time zone 'America/Sao_Paulo')::date;
 ip text := host(p_ip);
begin
 if p_usuario is null or ip is null then return 'limite'; end if;
 perform pg_advisory_xact_lock(82124643);
 -- Inclui as reservas feitas pela versão anterior no dia da atualização.
 if (select coalesce(sum(leituras), 0) from public.edital_uso where dia = hoje)
   + (select coalesce(sum(leituras), 0) from public.edital_uso_diario
      where dia = hoje and tipo = 'usuario') >= p_teto then
   return 'cota';
 end if;
 if exists (select 1 from public.edital_uso_diario where dia = hoje and (
   (tipo = 'usuario' and chave = p_usuario::text and leituras >= 3) or
   (tipo = 'ip' and chave = ip and leituras >= 10)
 )) then
   return 'limite';
 end if;
 insert into public.edital_uso_diario as u values
   (hoje, 'usuario', p_usuario::text, 1), (hoje, 'ip', ip, 1)
 on conflict (dia, tipo, chave) do update set leituras = u.leituras + 1;
 return 'ok';
end;
$$;
revoke all on function public.reservar_leitura(uuid, inet, integer) from public, anon, authenticated;
grant execute on function public.reservar_leitura(uuid, inet, integer) to service_role;
