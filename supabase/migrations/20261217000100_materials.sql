create table public.materials (
  id uuid primary key,
  owner uuid not null references auth.users(id) on delete cascade,
  title text not null check (char_length(title) between 1 and 200),
  drive_file_id text not null check (drive_file_id ~ '^[A-Za-z0-9_-]{10,128}$'),
  bytes bigint not null check (bytes > 0),
  unique (owner, id)
);

create table public.material_shares (
  material_id uuid not null,
  owner uuid not null,
  friend_id uuid not null references auth.users(id) on delete cascade,
  user_low uuid generated always as (least(owner, friend_id)) stored,
  user_high uuid generated always as (greatest(owner, friend_id)) stored,
  primary key (material_id, friend_id),
  foreign key (owner, material_id) references public.materials(owner, id) on delete cascade,
  foreign key (user_low, user_high) references public.friendships(user_low, user_high) on delete cascade,
  check (owner <> friend_id)
);

create index material_shares_friend_idx on public.material_shares(friend_id);
create index material_shares_friendship_idx on public.material_shares(user_low, user_high);
create index material_shares_material_owner_idx on public.material_shares(owner, material_id);

alter table public.materials enable row level security;
alter table public.materials force row level security;
alter table public.material_shares enable row level security;
alter table public.material_shares force row level security;
revoke all on public.materials, public.material_shares from public, anon, authenticated;

create function public.share_material(id uuid, title text, drive_file_id text, bytes bigint, friends uuid[])
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  recipient uuid;
begin
  if id is null or title is null or char_length(trim(title)) not between 1 and 200
    or drive_file_id is null or drive_file_id !~ '^[A-Za-z0-9_-]{10,128}$'
    or bytes is null or bytes <= 0 or friends is null then
    raise exception 'material_invalido';
  end if;

  perform pg_advisory_xact_lock(hashtextextended('materials:' || actor::text, 0));
  if not exists (select 1 from public.materials m where m.owner = actor and m.id = share_material.id)
    and (select count(*) from public.materials m where m.owner = actor) >= 200 then
    raise exception 'limite_materiais';
  end if;

  for recipient in select distinct friend from unnest(friends) as friend order by friend loop
    perform 1 from public.friendships f
    where f.user_low = least(actor, recipient) and f.user_high = greatest(actor, recipient)
      and f.status = 'accepted' and recipient is not null
    for key share;
    if not found then
      raise exception 'amizade_necessaria';
    end if;
  end loop;

  insert into public.materials as m (id, owner, title, drive_file_id, bytes)
  values (id, actor, trim(title), drive_file_id, bytes)
  on conflict on constraint materials_pkey do update
    set title = excluded.title, drive_file_id = excluded.drive_file_id, bytes = excluded.bytes
    where m.owner = actor;
  if not found then
    raise exception 'material_indisponivel';
  end if;

  delete from public.material_shares s
  where s.material_id = share_material.id and s.owner = actor and not (s.friend_id = any(friends));
  insert into public.material_shares(material_id, owner, friend_id)
  select distinct share_material.id, actor, friend from unnest(friends) as friend
  on conflict do nothing;
  return jsonb_build_object('id', id);
end;
$$;

create function public.unshare_material(id uuid, friend uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  perform pg_advisory_xact_lock(hashtextextended('materials:' || actor::text, 0));
  delete from public.material_shares s where s.material_id = id and s.owner = actor and s.friend_id = friend;
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.delete_material(id uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  perform pg_advisory_xact_lock(hashtextextended('materials:' || actor::text, 0));
  delete from public.materials m where m.id = delete_material.id and m.owner = actor;
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.my_shared_materials()
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', m.id, 'title', m.title, 'drive_file_id', m.drive_file_id, 'bytes', m.bytes,
      'friends', coalesce((
        select jsonb_agg(s.friend_id order by s.friend_id) from public.material_shares s
        where s.owner = actor and s.material_id = m.id
      ), '[]'::jsonb)
    ) order by m.title, m.id)
    from public.materials m where m.owner = actor
  ), '[]'::jsonb);
end;
$$;

create function public.shared_with_me()
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', m.id, 'title', m.title, 'bytes', m.bytes,
      'owner', jsonb_build_object('id', p.id, 'name', p.display_name, 'photo', p.avatar_url),
      'link', 'https://drive.google.com/file/d/' || m.drive_file_id || '/view'
    ) order by m.title, m.id)
    from public.material_shares s
    join public.materials m on m.id = s.material_id and m.owner = s.owner
    join public.profiles p on p.id = m.owner and p.deleted_at is null
    where s.friend_id = actor and private.are_friends(actor, m.owner)
  ), '[]'::jsonb);
end;
$$;

revoke execute on function public.share_material(uuid, text, text, bigint, uuid[]),
  public.unshare_material(uuid, uuid), public.delete_material(uuid), public.my_shared_materials(),
  public.shared_with_me() from public, anon, authenticated;
grant execute on function public.share_material(uuid, text, text, bigint, uuid[]),
  public.unshare_material(uuid, uuid), public.delete_material(uuid), public.my_shared_materials(),
  public.shared_with_me() to authenticated;
