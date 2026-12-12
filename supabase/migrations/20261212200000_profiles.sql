-- Perfil público mínimo: só o que amigos e salas precisam ver.
-- Sem e-mail, sem dados de estudo (esses ficam no aparelho).
create schema if not exists private;
revoke all on schema private from public, anon, authenticated;

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  display_name text check (char_length(display_name) between 1 and 60),
  avatar_url text check (avatar_url is null or (avatar_url like 'https://%' and char_length(avatar_url) <= 500)),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  deleted_at timestamptz
);

alter table public.profiles enable row level security;
alter table public.profiles force row level security;

-- Por enquanto cada um só vê e edita o próprio perfil.
-- Leitura entre amigos entra na fase de amigos/salas.
create policy "perfil: ler o próprio" on public.profiles
  for select to authenticated
  using ((select auth.uid()) = id);

create policy "perfil: editar o próprio" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Cliente só pode mexer em nome e foto. Insert/delete só pelo servidor.
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (display_name, avatar_url) on public.profiles to authenticated;

create function private.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

create trigger profiles_touch before update on public.profiles
  for each row execute function private.touch_updated_at();

-- Cria o perfil no primeiro login copiando nome e foto do Google.
create function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, display_name, avatar_url)
  values (
    new.id,
    nullif(left(trim(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name')), 60), ''),
    case
      when coalesce(new.raw_user_meta_data ->> 'avatar_url', '') like 'https://%'
        and char_length(new.raw_user_meta_data ->> 'avatar_url') <= 500
      then new.raw_user_meta_data ->> 'avatar_url'
    end
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

revoke execute on function private.handle_new_user() from public, anon, authenticated;
revoke execute on function private.touch_updated_at() from public, anon, authenticated;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Usuários que já existiam antes desta migração.
insert into public.profiles (id, display_name, avatar_url)
select u.id,
  nullif(left(trim(coalesce(u.raw_user_meta_data ->> 'full_name', u.raw_user_meta_data ->> 'name')), 60), ''),
  case when coalesce(u.raw_user_meta_data ->> 'avatar_url', '') like 'https://%'
    and char_length(u.raw_user_meta_data ->> 'avatar_url') <= 500
    then u.raw_user_meta_data ->> 'avatar_url' end
from auth.users u
on conflict (id) do nothing;
