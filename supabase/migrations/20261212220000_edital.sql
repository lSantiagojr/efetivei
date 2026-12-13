create table public.edital_leituras (
 hash text primary key check (hash ~ '^[0-9a-f]{64}$'),
 resultado jsonb not null,
 criado_em timestamptz not null default now()
);
create table public.edital_uso (
 dia date not null,
 aparelho uuid not null,
 leituras integer not null check (leituras between 1 and 3),
 primary key (dia, aparelho)
);
create table public.edital_reportes (
 hash text not null check (hash ~ '^[0-9a-f]{64}$'),
 campos text[] not null check (cardinality(campos) between 1 and 8 and
 campos <@ array['Órgão','Cargo','Banca','Data','Redação','Duração','Matérias','Tópicos']),
 comentario text not null check (char_length(comentario)<=500),
 criado_em timestamptz not null default now()
);
alter table public.edital_leituras enable row level security;
alter table public.edital_uso enable row level security;
alter table public.edital_reportes enable row level security;
revoke all on public.edital_leituras, public.edital_uso, public.edital_reportes from public, anon, authenticated;
grant select,insert on public.edital_leituras to service_role;
grant select,insert,update on public.edital_uso to service_role;
grant insert(hash,campos,comentario) on public.edital_reportes to anon;
create policy reportar on public.edital_reportes for insert to anon with check (true);

create function public.reservar_leitura(p_aparelho uuid,p_teto integer)
returns text language plpgsql security invoker set search_path = '' as $$
declare
 hoje date := (now() at time zone 'America/Sao_Paulo')::date;
begin
 perform pg_advisory_xact_lock(82124643);
 if (select coalesce(sum(leituras),0) from public.edital_uso where dia=hoje)>=p_teto then
   return 'cota';
 end if;
 insert into public.edital_uso as u values (hoje,p_aparelho,1)
 on conflict (dia,aparelho) do update set leituras=u.leituras+1 where u.leituras<3;
 if not found then return 'limite'; end if;
 return 'ok';
end;
$$;
revoke all on function public.reservar_leitura(uuid,integer) from public,anon,authenticated;
grant execute on function public.reservar_leitura(uuid,integer) to service_role;
