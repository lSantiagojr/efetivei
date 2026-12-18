create function private.google_session()
returns boolean
language sql stable
set search_path = ''
as $$
  select auth.uid() is not null
    -- providers lista todos os vínculos; provider traz só o primeiro.
    and (coalesce(auth.jwt() -> 'app_metadata' -> 'providers' ? 'google', false)
      or coalesce(auth.jwt() -> 'app_metadata' ->> 'provider' = 'google', false))
    and coalesce(auth.jwt() ->> 'is_anonymous', 'false') = 'false';
$$;

create function private.require_google()
returns uuid
language plpgsql stable
set search_path = ''
as $$
begin
  if not private.google_session() or not exists (
    select 1 from auth.users u where u.id = auth.uid()
  ) then
    raise exception 'sessao_invalida';
  end if;
  return auth.uid();
end;
$$;

create function private.random_code(length integer)
returns text
language plpgsql volatile
set search_path = ''
as $$
declare
  alphabet constant text := '23456789ABCDEFGHJKLMNPQRSTUVWXYZ';
  bytes bytea := uuid_send(gen_random_uuid());
  code text := '';
  i integer;
  offset_index integer;
begin
  for i in 0..length - 1 loop
    offset_index := case when i >= 6 then i + 1 else i end;
    code := code || substr(alphabet, 1 + get_byte(bytes, offset_index) % 32, 1);
  end loop;
  return code;
end;
$$;

create table public.friend_codes (
  user_id uuid primary key references auth.users(id) on delete cascade,
  code text not null unique check (code ~ '^[2-9A-HJ-NP-Z]{8}$')
);

create table public.friendships (
  user_low uuid references auth.users(id) on delete cascade,
  user_high uuid references auth.users(id) on delete cascade,
  requested_by uuid not null references auth.users(id) on delete cascade,
  status text not null check (status in ('pending', 'accepted')),
  primary key (user_low, user_high),
  check (user_low < user_high and requested_by in (user_low, user_high))
);

create index friendships_high_idx on public.friendships(user_high);
create index friendships_requester_idx on public.friendships(requested_by);

create table private.social_limits (
  user_id uuid references auth.users(id) on delete cascade,
  action text not null,
  attempted_at timestamptz[] not null,
  primary key (user_id, action)
);

alter table public.friend_codes enable row level security;
alter table public.friend_codes force row level security;
alter table public.friendships enable row level security;
alter table public.friendships force row level security;
alter table private.social_limits enable row level security;
alter table private.social_limits force row level security;
revoke all on public.friend_codes, public.friendships, private.social_limits
  from public, anon, authenticated;
revoke all on public.profiles from public, anon;
-- A foto vem do Google. Um endereço escolhido pela pessoa revelaria o IP de quem a vê.
revoke update (avatar_url) on public.profiles from authenticated;

create policy "perfil: sessão Google" on public.profiles as restrictive
  for all to authenticated
  using ((select private.google_session()))
  with check ((select private.google_session()));

create function private.consume_attempt(actor uuid, operation text, period interval)
returns boolean
language plpgsql
set search_path = ''
as $$
declare
  instant timestamptz := clock_timestamp();
begin
  insert into private.social_limits as limits (user_id, action, attempted_at)
  values (actor, operation, array[instant])
  on conflict (user_id, action) do update
  set attempted_at = array_append(
    array(select t from unnest(limits.attempted_at) as t where t > instant - period),
    instant
  )
  where cardinality(array(
    select t from unnest(limits.attempted_at) as t where t > instant - period
  )) < 20;
  return found;
end;
$$;

create function private.are_friends(first_user uuid, second_user uuid)
returns boolean
language sql stable
set search_path = ''
as $$
  select exists (
    select 1 from public.friendships f
    where f.user_low = least(first_user, second_user)
      and f.user_high = greatest(first_user, second_user)
      and f.status = 'accepted'
  );
$$;

create function public.my_friend_code()
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  result text;
begin
  loop
    select f.code into result from public.friend_codes f where f.user_id = actor;
    if found then
      return jsonb_build_object('code', result);
    end if;
    insert into public.friend_codes(user_id, code)
    values (actor, private.random_code(8))
    on conflict do nothing
    returning code into result;
    if found then
      return jsonb_build_object('code', result);
    end if;
  end loop;
end;
$$;

create function public.request_friend(code text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  target uuid;
begin
  if not private.consume_attempt(actor, 'friend_code', interval '1 day') then
    return jsonb_build_object('message', 'limite_tentativas');
  end if;
  select f.user_id into target from public.friend_codes f
    where f.code = upper(trim(request_friend.code));
  if target is not null and target <> actor then
    insert into public.friendships(user_low, user_high, requested_by, status)
    values (least(actor, target), greatest(actor, target), actor, 'pending')
    -- Pedido cruzado: os dois se adicionaram, então já são amigos.
    on conflict (user_low, user_high) do update set status = 'accepted'
      where friendships.status = 'pending' and friendships.requested_by = target;
  end if;
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.answer_friend("user" uuid, accept boolean)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  if accept is null then
    raise exception 'resposta_invalida';
  end if;
  if accept then
    update public.friendships f set status = 'accepted'
    where f.user_low = least(actor, "user") and f.user_high = greatest(actor, "user")
      and f.requested_by = "user" and f.status = 'pending';
  else
    delete from public.friendships f
    where f.user_low = least(actor, "user") and f.user_high = greatest(actor, "user")
      and f.requested_by = "user" and f.status = 'pending';
  end if;
  if not found then
    raise exception 'pedido_inexistente';
  end if;
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.remove_friend("user" uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  delete from public.friendships f
  where f.user_low = least(actor, "user") and f.user_high = greatest(actor, "user");
  delete from public.room_invites i
  where (i.user_id = actor and i.invited_by = "user") or (i.user_id = "user" and i.invited_by = actor);
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.list_friends()
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', p.id, 'name', p.display_name, 'photo', p.avatar_url,
      'status', f.status, 'direction', case when f.requested_by = actor then 'outgoing' else 'incoming' end
    ) order by p.display_name, p.id)
    from public.friendships f
    join public.profiles p on p.id = case when f.user_low = actor then f.user_high else f.user_low end
    where actor in (f.user_low, f.user_high) and p.deleted_at is null
      -- Sem aceite, mostrar o perfil confirmaria que o código existe.
      and (f.status = 'accepted' or f.requested_by <> actor)
  ), '[]'::jsonb);
end;
$$;

revoke execute on function private.google_session(), private.require_google(),
  private.random_code(integer), private.consume_attempt(uuid, text, interval),
  private.are_friends(uuid, uuid) from public, anon, authenticated;
grant execute on function private.google_session() to authenticated;

revoke execute on function public.my_friend_code(), public.request_friend(text),
  public.answer_friend(uuid, boolean), public.remove_friend(uuid), public.list_friends()
  from public, anon, authenticated;
grant execute on function public.my_friend_code(), public.request_friend(text),
  public.answer_friend(uuid, boolean), public.remove_friend(uuid), public.list_friends()
  to authenticated;
