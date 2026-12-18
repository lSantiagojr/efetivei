create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  created_by uuid references auth.users(id) on delete set null,
  host uuid references auth.users(id) on delete set null,
  ended_by uuid references auth.users(id) on delete set null,
  code text not null unique check (code ~ '^[2-9A-HJ-NP-Z]{6}$'),
  name text not null check (char_length(name) between 1 and 80),
  created_at timestamptz not null default clock_timestamp(),
  starts_at timestamptz,
  ended_at timestamptz,
  visibility text not null check (visibility in ('anonymous', 'open')),
  pace text not null check (pace in ('timed', 'host', 'exam')),
  phase text not null default 'lobby' check (phase in ('lobby', 'question', 'reveal', 'exam', 'done')),
  seconds_per_question integer check (seconds_per_question in (30, 60, 90)),
  exam_minutes integer check (exam_minutes > 0),
  essay text not null check (essay in ('none', 'live', 'early')),
  essay_minutes integer check (essay_minutes > 0),
  essay_deadline timestamptz,
  essay_theme text,
  essay_started_at timestamptz,
  essay_ends_at timestamptz,
  "position" integer,
  phase_started_at timestamptz,
  deadline timestamptz,
  version bigint not null default 1,
  check ((pace = 'timed') = (seconds_per_question is not null)),
  check ((pace = 'exam') = (exam_minutes is not null))
);

create index rooms_creator_idx on public.rooms(created_by);
create index rooms_host_idx on public.rooms(host);
create index rooms_ender_idx on public.rooms(ended_by);
create index rooms_retention_idx on public.rooms((coalesce(ended_at, starts_at, created_at)));

create table public.room_members (
  room_id uuid references public.rooms(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  joined_at timestamptz not null,
  last_seen_at timestamptz not null,
  left_at timestamptz,
  submitted_at timestamptz,
  participated boolean not null default false,
  primary key (room_id, user_id)
);

create index room_members_user_idx on public.room_members(user_id);

create table public.room_invites (
  room_id uuid references public.rooms(id) on delete cascade,
  user_id uuid references auth.users(id) on delete cascade,
  invited_by uuid not null references auth.users(id) on delete cascade,
  primary key (room_id, user_id)
);

create index room_invites_user_idx on public.room_invites(user_id);
create index room_invites_inviter_idx on public.room_invites(invited_by);

create table public.room_questions (
  room_id uuid references public.rooms(id) on delete cascade,
  "position" integer check ("position" between 1 and 200),
  content jsonb not null,
  primary key (room_id, "position")
);

create table private.room_keys (
  room_id uuid,
  "position" integer,
  correct_choice integer not null,
  primary key (room_id, "position"),
  foreign key (room_id, "position") references public.room_questions(room_id, "position") on delete cascade
);

create table public.room_answers (
  room_id uuid,
  "position" integer,
  user_id uuid,
  choice integer not null,
  guessed boolean not null,
  elapsed_ms bigint,
  primary key (room_id, "position", user_id),
  foreign key (room_id, "position") references public.room_questions(room_id, "position") on delete cascade,
  foreign key (room_id, user_id) references public.room_members(room_id, user_id) on delete cascade
);

create index room_answers_member_idx on public.room_answers(room_id, user_id);

alter table public.rooms enable row level security;
alter table public.rooms force row level security;
alter table public.room_members enable row level security;
alter table public.room_members force row level security;
alter table public.room_invites enable row level security;
alter table public.room_invites force row level security;
alter table public.room_questions enable row level security;
alter table public.room_questions force row level security;
alter table public.room_answers enable row level security;
alter table public.room_answers force row level security;
alter table private.room_keys enable row level security;
alter table private.room_keys force row level security;
revoke all on public.rooms, public.room_members, public.room_invites, public.room_questions,
  public.room_answers, private.room_keys from public, anon, authenticated;

create function private.room_is_current(item public.rooms, instant timestamptz)
returns boolean
language sql immutable
set search_path = ''
as $$
  select coalesce(item.ended_at, item.starts_at, item.created_at) > instant - interval '168 hours';
$$;

create function private.purge_old_rooms()
returns void
language sql security definer
set search_path = ''
as $$
  delete from public.rooms r
  where coalesce(r.ended_at, r.starts_at, r.created_at) <= statement_timestamp() - interval '168 hours';
$$;

do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    execute 'create extension if not exists pg_cron with schema pg_catalog';
    perform cron.schedule('efetivei-room-retention', '*/15 * * * *', 'select private.purge_old_rooms()');
  end if;
end;
$$;

create function private.room_for_member(target uuid, actor uuid)
returns public.rooms
language plpgsql
set search_path = ''
as $$
declare
  item public.rooms;
begin
  select r.* into item from public.rooms r where r.id = target for update;
  if not found or not private.room_is_current(item, clock_timestamp()) or not exists (
    select 1 from public.room_members m where m.room_id = target and m.user_id = actor and m.left_at is null
  ) then
    raise exception 'sala_indisponivel';
  end if;
  return item;
end;
$$;

create function private.bump_room(target uuid)
returns bigint
language sql
set search_path = ''
as $$
  update public.rooms set version = version + 1 where id = target returning version;
$$;

create function private.finish_room(target uuid, actor uuid, instant timestamptz)
returns public.rooms
language sql
set search_path = ''
as $$
  update public.rooms set phase = 'done', ended_at = instant, ended_by = actor,
    deadline = null, version = version + 1
  where id = target returning *;
$$;

create function private.transfer_host(item public.rooms, instant timestamptz)
returns public.rooms
language plpgsql
set search_path = ''
as $$
declare
  successor uuid;
begin
  if item.phase = 'done' or exists (
    select 1 from public.room_members m
    where m.room_id = item.id and m.user_id = item.host and m.left_at is null
      and m.last_seen_at > instant - interval '2 minutes'
  ) then
    return item;
  end if;

  -- Criações e transferências disputam a mesma cota de anfitrião.
  perform pg_advisory_xact_lock(hashtextextended('efetivei:room-host-capacity', 0));
  select m.user_id into successor from public.room_members m
  where m.room_id = item.id and m.left_at is null and m.last_seen_at > instant - interval '30 seconds'
    and (select count(*) from public.rooms r where r.host = m.user_id and r.id <> item.id
      and r.phase <> 'done' and private.room_is_current(r, instant)) < 5
  order by m.joined_at, m.user_id limit 1;

  -- Sem ninguém presente, o anfitrião continua o mesmo até alguém voltar.
  if successor is not null and item.host is distinct from successor then
    update public.rooms set host = successor, version = version + 1
    where id = item.id returning * into item;
  end if;
  return item;
end;
$$;

create function private.open_question(item public.rooms, next_position integer, instant timestamptz)
returns public.rooms
language sql
set search_path = ''
as $$
  update public.rooms set phase = 'question', "position" = next_position, phase_started_at = instant,
    deadline = case when item.seconds_per_question is not null
      then instant + make_interval(secs => item.seconds_per_question) end,
    version = version + 1
  where id = item.id returning *;
$$;

create function private.reveal_question(item public.rooms, instant timestamptz)
returns public.rooms
language sql
set search_path = ''
as $$
  update public.rooms set phase = 'reveal', phase_started_at = instant,
    deadline = case when item.pace = 'timed' then instant + interval '8 seconds' end, version = version + 1
  where id = item.id returning *;
$$;

create function private.elapsed_milliseconds(started timestamptz, finished timestamptz)
returns bigint
language sql immutable strict
set search_path = ''
as $$
  select greatest(0, floor(extract(epoch from (finished - started)) * 1000)::bigint);
$$;

create function private.refresh_room(item public.rooms, instant timestamptz)
returns public.rooms
language plpgsql
set search_path = ''
as $$
begin
  item := private.transfer_host(item, instant);
  if item.phase = 'exam' and (
    item.deadline <= instant or not exists (
      select 1 from public.room_members m
      where m.room_id = item.id and m.left_at is null and m.submitted_at is null
    )
  ) then
    return private.finish_room(item.id, null, least(instant, item.deadline));
  end if;

  if item.pace = 'timed' and item.phase = 'question' and (
    item.deadline <= instant or (
      exists (
        select 1 from public.room_members m
        where m.room_id = item.id and m.left_at is null and m.last_seen_at > instant - interval '30 seconds'
      ) and not exists (
        select 1 from public.room_members m
        where m.room_id = item.id and m.left_at is null and m.last_seen_at > instant - interval '30 seconds'
          and not exists (
            select 1 from public.room_answers a
            where a.room_id = item.id and a."position" = item."position" and a.user_id = m.user_id
          )
      )
    )
  ) then
    return private.reveal_question(item, instant);
  end if;

  if item.pace = 'timed' and item.phase = 'reveal' and item.deadline <= instant and exists (
    select 1 from public.room_questions q where q.room_id = item.id and q."position" = item."position" + 1
  ) then
    return private.open_question(item, item."position" + 1, instant);
  end if;
  return item;
end;
$$;

create function private.store_questions(target uuid, batch jsonb, minimum integer)
returns void
language plpgsql
set search_path = ''
as $$
declare
  next_position integer;
  question jsonb;
  correct integer;
begin
  if jsonb_typeof(batch) is distinct from 'array' or octet_length(batch::text) > 400000 then
    raise exception 'lote_invalido';
  end if;
  if jsonb_array_length(batch) not between minimum and 60 then
    raise exception 'lote_invalido';
  end if;
  select coalesce(max(q."position"), 0) + 1 into next_position
  from public.room_questions q where q.room_id = target;
  if next_position - 1 + jsonb_array_length(batch) > 200 then
    raise exception 'limite_questoes';
  end if;

  for question in select value from jsonb_array_elements(batch) loop
    if jsonb_typeof(question) is distinct from 'object'
      or exists (
        select 1 from unnest(array['id','subject_key','subject_name','topic','statement']) as field
        where jsonb_typeof(question -> field) is distinct from 'string'
          or trim(question ->> field) = ''
      )
      or coalesce(jsonb_typeof(question -> 'text'), 'null') not in ('string', 'null')
      or coalesce(jsonb_typeof(question -> 'figure'), 'null') not in ('string', 'null')
      or jsonb_typeof(question -> 'options') is distinct from 'array'
      or jsonb_typeof(question -> 'correct_choice') is distinct from 'number'
      or coalesce(question ->> 'correct_choice', '') !~ '^[0-9]{1,9}$' then
      raise exception 'questao_invalida';
    end if;
    correct := (question ->> 'correct_choice')::integer;
    if jsonb_array_length(question -> 'options') < 2
      or correct >= jsonb_array_length(question -> 'options')
      or exists (
        select 1 from jsonb_array_elements(question -> 'options') as option
        where jsonb_typeof(option) is distinct from 'string'
      ) then
      raise exception 'questao_invalida';
    end if;

    insert into public.room_questions(room_id, "position", content)
    values (target, next_position, jsonb_build_object(
      'id', question -> 'id', 'subject_key', question -> 'subject_key',
      'subject_name', question -> 'subject_name', 'topic', question -> 'topic',
      'statement', question -> 'statement', 'text', question -> 'text',
      'figure', question -> 'figure', 'options', question -> 'options'
    ));
    insert into private.room_keys(room_id, "position", correct_choice) values (target, next_position, correct);
    next_position := next_position + 1;
  end loop;
end;
$$;

create function public.create_room(
  name text, starts_at timestamptz, visibility text, pace text, seconds_per_question integer,
  exam_minutes integer, essay text, essay_minutes integer, essay_deadline timestamptz
)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  instant timestamptz := clock_timestamp();
  item public.rooms;
begin
  if name is null or char_length(trim(name)) not between 1 and 80
    or visibility is null or visibility not in ('anonymous', 'open')
    or pace is null or pace not in ('timed', 'host', 'exam')
    or (starts_at is not null and (not isfinite(starts_at)
      or starts_at not between instant - interval '168 hours' and instant + interval '1 year'))
    or (pace = 'exam' and (exam_minutes is null or exam_minutes <= 0))
    or (pace <> 'exam' and exam_minutes is not null)
    or (pace = 'timed' and (seconds_per_question is null or seconds_per_question not in (30, 60, 90)))
    or (pace <> 'timed' and seconds_per_question is not null)
    or essay is null or essay not in ('none', 'live', 'early')
    or (essay = 'none' and (essay_minutes is not null or essay_deadline is not null))
    or (essay <> 'none' and (essay_minutes is null or essay_minutes <= 0))
    or (essay = 'live' and essay_deadline is not null)
    or (essay = 'early' and (essay_deadline is null or not isfinite(essay_deadline) or essay_deadline <= instant)) then
    raise exception 'sala_invalida';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('efetivei:room-host-capacity', 0));
  instant := clock_timestamp();
  if (select count(*) from public.rooms r
      where r.host = actor and r.phase <> 'done' and private.room_is_current(r, instant)) >= 5 then
    raise exception 'limite_salas';
  end if;
  loop
    insert into public.rooms (
      created_by, host, code, name, starts_at, visibility, pace, seconds_per_question,
      exam_minutes, essay, essay_minutes, essay_deadline
    ) values (
      actor, actor, private.random_code(6), trim(name), starts_at, visibility, pace,
      seconds_per_question, exam_minutes, essay, essay_minutes, essay_deadline
    )
    on conflict on constraint rooms_code_key do nothing
    returning * into item;
    exit when found;
  end loop;
  insert into public.room_members(room_id, user_id, joined_at, last_seen_at)
  values (item.id, actor, instant, instant);
  return jsonb_build_object('id', item.id, 'code', item.code, 'version', item.version);
end;
$$;

create function public.join_room(code text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  instant timestamptz;
  item public.rooms;
  active boolean;
begin
  if not private.consume_attempt(actor, 'room_code', interval '1 hour') then
    return jsonb_build_object('message', 'limite_tentativas');
  end if;
  select r.* into item from public.rooms r where r.code = upper(trim(join_room.code)) for update;
  instant := clock_timestamp();
  if not found or not private.room_is_current(item, instant) then
    return jsonb_build_object('message', 'sala_indisponivel');
  end if;
  item := private.refresh_room(item, instant);
  select m.left_at is null into active from public.room_members m
  where m.room_id = item.id and m.user_id = actor;
  if active then
    return jsonb_build_object('id', item.id, 'version', item.version);
  end if;
  if item.phase = 'done' then
    return jsonb_build_object('message', 'sala_indisponivel');
  end if;
  if not exists (
    select 1 from public.room_members m where m.room_id = item.id and m.user_id = actor and m.participated
  ) and (select count(*) from public.room_members m
    where m.room_id = item.id and (m.left_at is null or m.participated)) >= 10 then
    return jsonb_build_object('message', 'sala_cheia');
  end if;
  if (select count(*) from public.room_members m where m.room_id = item.id and m.left_at is null) >= 10 then
    return jsonb_build_object('message', 'sala_cheia');
  end if;
  insert into public.room_members as m (room_id, user_id, joined_at, last_seen_at, participated)
  values (item.id, actor, instant, instant, item.phase <> 'lobby')
  on conflict (room_id, user_id) do update set
    joined_at = excluded.joined_at, last_seen_at = excluded.last_seen_at, left_at = null,
    participated = m.participated or excluded.participated;
  delete from public.room_invites i where i.room_id = item.id and i.user_id = actor;
  item := private.transfer_host(item, instant);
  return jsonb_build_object('id', item.id, 'version', private.bump_room(item.id));
end;
$$;

create function public.leave_room(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
begin
  if item.phase = 'lobby' then
    delete from public.room_members where room_id = item.id and user_id = actor;
  else
    update public.room_members set left_at = instant where room_id = item.id and user_id = actor;
  end if;
  if item.phase <> 'done' and not exists (
    select 1 from public.room_members m where m.room_id = item.id and m.left_at is null
  ) then
    item := private.finish_room(item.id, actor, instant);
    return jsonb_build_object('version', item.version);
  end if;
  item := private.refresh_room(item, instant);
  return jsonb_build_object('version', private.bump_room(item.id));
end;
$$;

create function public.close_room(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
begin
  item := private.transfer_host(item, instant);
  if item.host is distinct from actor then
    raise exception 'somente_anfitriao';
  end if;
  if item.phase <> 'lobby' then
    raise exception 'fase_invalida';
  end if;
  item := private.finish_room(item.id, actor, instant);
  return jsonb_build_object('version', item.version);
end;
$$;

create function public.invite_to_room(room uuid, friends uuid[])
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  recipient uuid;
begin
  if item.phase = 'done' or (item.phase = 'exam' and item.deadline <= clock_timestamp()) then
    raise exception 'fase_invalida';
  end if;
  if friends is null then
    raise exception 'convite_invalido';
  end if;
  for recipient in select distinct friend from unnest(friends) as friend order by friend loop
    if recipient is null or not private.are_friends(actor, recipient) then
      raise exception 'amizade_necessaria';
    end if;
    insert into public.room_invites(room_id, user_id, invited_by)
    select item.id, recipient, actor
    where not exists (
      select 1 from public.room_members m where m.room_id = item.id and m.user_id = recipient and m.left_at is null
    )
    on conflict do nothing;
  end loop;
  return '{"ok":true}'::jsonb;
end;
$$;

create function public.start_room(room uuid, questions jsonb)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz;
begin
  item := private.transfer_host(item, clock_timestamp());
  if item.host is distinct from actor then
    raise exception 'somente_anfitriao';
  end if;
  if item.phase <> 'lobby' then
    raise exception 'fase_invalida';
  end if;
  perform private.store_questions(item.id, questions, case when item.pace = 'exam' then 5 else 1 end);
  instant := clock_timestamp();
  update public.room_members set participated = true where room_id = item.id and left_at is null;
  update public.room_members set last_seen_at = instant where room_id = item.id and user_id = actor;
  if item.pace = 'exam' then
    update public.rooms set phase = 'exam', phase_started_at = instant,
      deadline = instant + make_interval(mins => item.exam_minutes), version = version + 1
    where id = item.id returning * into item;
  else
    item := private.open_question(item, 1, instant);
  end if;
  return jsonb_build_object('version', item.version);
end;
$$;

create function public.add_questions(room uuid, questions jsonb)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
begin
  item := private.transfer_host(item, clock_timestamp());
  if item.host is distinct from actor then
    raise exception 'somente_anfitriao';
  end if;
  if item.pace = 'exam' or item.phase not in ('question', 'reveal') then
    raise exception 'fase_invalida';
  end if;
  perform private.store_questions(item.id, questions, 1);
  return jsonb_build_object('version', private.bump_room(item.id));
end;
$$;

create function public.answer_question(room uuid, "position" integer, choice integer, guessed boolean)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
  question jsonb;
  elapsed bigint;
begin
  if item.phase not in ('question', 'exam') then
    raise exception 'fase_invalida';
  end if;
  if item.deadline <= instant then
    raise exception 'prazo_encerrado';
  end if;
  if item.phase = 'question' and item."position" is distinct from "position" then
    raise exception 'questao_indisponivel';
  end if;
  if exists (select 1 from public.room_members m
    where m.room_id = item.id and m.user_id = actor and m.submitted_at is not null) then
    raise exception 'prova_entregue';
  end if;
  select q.content into question from public.room_questions q
  where q.room_id = item.id and q."position" = answer_question."position";
  if not found then
    raise exception 'questao_indisponivel';
  end if;
  if choice is null or choice < 0 or choice >= jsonb_array_length(question -> 'options') or guessed is null then
    raise exception 'resposta_invalida';
  end if;

  if item.pace <> 'exam' then
    elapsed := private.elapsed_milliseconds(item.phase_started_at, instant);
  end if;
  item := private.transfer_host(item, instant);
  insert into public.room_answers as a (room_id, "position", user_id, choice, guessed, elapsed_ms)
  values (item.id, "position", actor, choice, guessed, elapsed)
  on conflict on constraint room_answers_pkey do update
    set choice = excluded.choice, guessed = excluded.guessed, elapsed_ms = excluded.elapsed_ms
    where item.pace = 'exam';
  if not found then
    raise exception 'questao_ja_respondida';
  end if;
  update public.room_members set last_seen_at = instant where room_id = item.id and user_id = actor;
  item := private.refresh_room(item, instant);
  return jsonb_build_object('version', private.bump_room(item.id));
end;
$$;

create function public.submit_exam(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
begin
  if item.phase <> 'exam' then
    raise exception 'fase_invalida';
  end if;
  if item.deadline <= instant then
    raise exception 'prazo_encerrado';
  end if;
  update public.room_members set submitted_at = instant, last_seen_at = instant
  where room_id = item.id and user_id = actor and submitted_at is null;
  if not found then
    return jsonb_build_object('version', item.version);
  end if;
  item := private.refresh_room(item, instant);
  return jsonb_build_object('version', private.bump_room(item.id));
end;
$$;

create function public.advance_room(room uuid, expected_version bigint)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
begin
  if expected_version is distinct from item.version then
    return jsonb_build_object('version', item.version);
  end if;
  item := private.transfer_host(item, instant);
  if item.phase not in ('question', 'reveal', 'exam') then
    raise exception 'fase_invalida';
  end if;
  if item.deadline <= instant then
    item := private.refresh_room(item, instant);
  elsif item.host is distinct from actor then
    raise exception 'somente_anfitriao';
  elsif item.pace = 'host' and item.phase = 'question' then
    item := private.reveal_question(item, instant);
  elsif item.pace = 'host' and item.phase = 'reveal' and exists (
    select 1 from public.room_questions q where q.room_id = item.id and q."position" = item."position" + 1
  ) then
    item := private.open_question(item, item."position" + 1, instant);
  elsif item.phase = 'exam' then
    raise exception 'fase_invalida';
  end if;
  return jsonb_build_object('version', item.version);
end;
$$;

create function public.end_room(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
begin
  item := private.transfer_host(item, instant);
  if item.phase not in ('question', 'reveal', 'exam') then
    raise exception 'fase_invalida';
  end if;
  if item.phase = 'exam' then
    if item.deadline <= instant then
      item := private.refresh_room(item, instant);
      return jsonb_build_object('version', item.version);
    end if;
    if item.host is distinct from actor then
      raise exception 'somente_anfitriao';
    end if;
  end if;
  item := private.finish_room(item.id, actor, instant);
  return jsonb_build_object('version', item.version);
end;
$$;

create function public.start_essay(room uuid, theme text)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
  finish timestamptz;
begin
  item := private.transfer_host(item, instant);
  if item.host is distinct from actor then
    raise exception 'somente_anfitriao';
  end if;
  if theme is null or char_length(trim(theme)) not between 1 and 2000 then
    raise exception 'tema_invalido';
  end if;
  if item.essay_theme is not null or item.essay = 'none'
    or (item.essay = 'early' and item.phase <> 'lobby')
    or (item.essay = 'live' and (item.phase = 'done'
      or (item.phase = 'exam' and item.deadline <= instant))) then
    raise exception 'fase_invalida';
  end if;
  finish := instant + make_interval(mins => item.essay_minutes);
  if item.essay = 'early' and finish > item.essay_deadline then
    raise exception 'prazo_encerrado';
  end if;
  update public.rooms set essay_theme = trim(theme), essay_started_at = instant, essay_ends_at = finish,
    version = version + 1 where id = item.id returning * into item;
  return jsonb_build_object('version', item.version);
end;
$$;

create function public.heartbeat(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
  revived boolean;
begin
  select m.last_seen_at <= instant - interval '30 seconds' into revived
  from public.room_members m where m.room_id = item.id and m.user_id = actor;
  item := private.transfer_host(item, instant);
  update public.room_members set last_seen_at = instant where room_id = item.id and user_id = actor;
  item := private.refresh_room(item, instant);
  if revived then
    item.version := private.bump_room(item.id);
  end if;
  return jsonb_build_object('version', item.version);
end;
$$;

create function private.question_limit(item public.rooms)
returns integer
language sql immutable
set search_path = ''
as $$
  select case
    when item.phase = 'lobby' then 0
    when item.pace = 'exam' then 60
    else coalesce(item."position", 0)
  end;
$$;

create function private.answer_value("position" integer, choice integer, guessed boolean, elapsed_ms bigint)
returns jsonb
language sql immutable
set search_path = ''
as $$
  select jsonb_build_object('position', "position", 'choice', choice, 'guessed', guessed, 'elapsed_ms', elapsed_ms);
$$;

create function public.room_state(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  instant timestamptz := clock_timestamp();
  questions jsonb;
  members jsonb;
  own_answers jsonb;
  revealed_answers jsonb;
begin
  item := private.refresh_room(item, instant);
  select coalesce(jsonb_agg(q.content || jsonb_build_object('position', q."position")
    || case when item.phase in ('done', 'reveal')
      then jsonb_build_object('correct_choice', k.correct_choice) else '{}'::jsonb end
    || case when item.visibility = 'anonymous' and item.phase in ('done', 'reveal')
      then jsonb_build_object('unanswered_count', (
        select count(*) from public.room_members m
        where m.room_id = item.id and m.participated and not exists (
          select 1 from public.room_answers a
          where a.room_id = item.id and a."position" = q."position" and a.user_id = m.user_id
        )
      )) else '{}'::jsonb end
    order by q."position"), '[]'::jsonb)
  into questions
  from public.room_questions q
  join private.room_keys k using (room_id, "position")
  where q.room_id = item.id and q."position" <= private.question_limit(item)
    and (item.pace = 'exam' or item.phase = 'done' or q."position" = item."position");

  select coalesce(jsonb_agg(jsonb_build_object(
    'id', m.user_id, 'name', p.display_name, 'photo', p.avatar_url,
    'present', m.last_seen_at > instant - interval '30 seconds',
    'submitted', m.submitted_at is not null
  ) || case
    when item.phase = 'question' then jsonb_build_object('answered', exists (
      select 1 from public.room_answers a
      where a.room_id = item.id and a.user_id = m.user_id and a."position" = item."position"
    ))
    when item.phase = 'exam' then jsonb_build_object('answered_count', (
      select count(*) from public.room_answers a where a.room_id = item.id and a.user_id = m.user_id
    ))
    else '{}'::jsonb end order by m.joined_at, m.user_id), '[]'::jsonb)
  into members
  from public.room_members m left join public.profiles p on p.id = m.user_id and p.deleted_at is null
  where m.room_id = item.id and m.left_at is null;

  select coalesce(jsonb_agg(private.answer_value(a."position", a.choice, a.guessed, a.elapsed_ms)
    order by a."position"), '[]'::jsonb)
  into own_answers from public.room_answers a where a.room_id = item.id and a.user_id = actor;

  if item.visibility = 'open' and item.phase in ('reveal', 'done') then
    select coalesce(jsonb_agg(jsonb_build_object(
      'user_id', m.user_id, 'name', p.display_name, 'position', q."position", 'choice', a.choice
    ) order by q."position", m.user_id), '[]'::jsonb)
    into revealed_answers
    from public.room_questions q
    join public.room_members m on m.room_id = q.room_id and m.participated
    left join public.profiles p on p.id = m.user_id and p.deleted_at is null
    left join public.room_answers a on a.room_id = q.room_id and a."position" = q."position" and a.user_id = m.user_id
    where q.room_id = item.id and q."position" <= private.question_limit(item)
      and (item.phase = 'done' or q."position" = item."position");
  end if;

  return jsonb_build_object(
    'id', item.id, 'name', item.name, 'code', item.code, 'host', item.host,
    'ended_by', item.ended_by, 'pace', item.pace, 'visibility', item.visibility,
    'phase', item.phase, 'version', item.version, 'server_now', instant, 'starts_at', item.starts_at,
    'position', item."position", 'phase_started_at', item.phase_started_at, 'deadline', item.deadline,
    'queued_questions', case when item.pace <> 'exam' then (
      select count(*) from public.room_questions q where q.room_id = item.id and q."position" > coalesce(item."position", 0)
    ) end,
    'essay', jsonb_build_object('mode', item.essay, 'minutes', item.essay_minutes,
      'deadline', item.essay_deadline, 'theme', item.essay_theme,
      'started_at', item.essay_started_at, 'ends_at', item.essay_ends_at),
    'members', members, 'questions', questions, 'my_answers', own_answers
  ) || case when revealed_answers is null then '{}'::jsonb
    else jsonb_build_object('revealed_answers', revealed_answers) end;
end;
$$;

create function public.room_results(room uuid)
returns jsonb
language plpgsql security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
  item public.rooms := private.room_for_member(room, actor);
  result jsonb;
begin
  item := private.refresh_room(item, clock_timestamp());
  if item.phase <> 'done' then
    raise exception 'resultado_indisponivel';
  end if;

  with questions as (
    select q."position", q.content, k.correct_choice, q.content ->> 'subject_key' as subject_key,
      q.content ->> 'subject_name' as subject_name
    from public.room_questions q join private.room_keys k using (room_id, "position")
    where q.room_id = item.id and q."position" <= private.question_limit(item)
  ), participants as (
    select m.user_id, p.display_name, p.avatar_url,
      case when item.pace = 'exam' then private.elapsed_milliseconds(
        item.phase_started_at, least(m.submitted_at, item.ended_at)
      ) end as finish_ms
    from public.room_members m left join public.profiles p on p.id = m.user_id and p.deleted_at is null
    where m.room_id = item.id and m.participated
  ), work as (
    select p.user_id, q.*, a.choice, a.guessed, a.elapsed_ms, coalesce(a.choice = q.correct_choice, false) as correct
    from participants p cross join questions q
    left join public.room_answers a on a.room_id = item.id and a."position" = q."position" and a.user_id = p.user_id
  ), personal as (
    select p.user_id, p.display_name, p.avatar_url, count(*) filter (where w.correct) as correct,
      count(w.choice) as answered, avg(w.elapsed_ms) as average_ms, p.finish_ms,
      count(*) filter (where w.guessed) as guesses,
      count(*) filter (where w.guessed and w.correct) as correct_guesses
    from participants p left join work w using (user_id)
    group by p.user_id, p.display_name, p.avatar_url, p.finish_ms
  ), ranked as (
    select *, rank() over (order by correct desc, coalesce(finish_ms, average_ms) nulls last) as rank from personal
  ), personal_subjects as (
    select user_id, subject_key, min(subject_name) as subject_name, count(choice) as answered,
      count(*) filter (where correct) as correct,
      count(*) filter (where correct)::numeric / count(choice) as rate
    from work group by user_id, subject_key having count(choice) > 0
  ), runs as (
    select user_id, correct,
      count(*) filter (where not correct) over (partition by user_id order by "position") as run
    from work
  ), streaks as (
    select user_id, max(length) as longest from (
      select user_id, run, count(*) as length from runs where correct group by user_id, run
    ) lengths group by user_id
  ), question_stats as (
    select "position", round(100 * count(*) filter (where correct)::numeric / count(*), 2) as accuracy_pct,
      count(*) filter (where choice is null) as unanswered_count
    from work group by "position"
  ), subject_stats as (
    select subject_key, min(subject_name) as subject_name,
      round(100 * count(*) filter (where correct)::numeric / count(*), 2) as accuracy_pct
    from work group by subject_key
  ), profiles as (
    select r.user_id, r.rank, jsonb_build_object(
      'id', r.user_id, 'name', r.display_name, 'photo', r.avatar_url,
      'correct', r.correct, 'answered', r.answered, 'rank', r.rank
    ) as summary, jsonb_build_object(
      'average_ms', round(r.average_ms, 2), 'guesses', r.guesses, 'correct_guesses', r.correct_guesses,
      'longest_streak', coalesce(s.longest, 0),
      'best_subject', (select to_jsonb(ps) - 'user_id' - 'rate' from personal_subjects ps
        where ps.user_id = r.user_id and ps.answered >= 2 order by ps.rate desc, ps.subject_key limit 1),
      'weakest_subject', (select to_jsonb(ps) - 'user_id' - 'rate' from personal_subjects ps
        where ps.user_id = r.user_id and ps.answered >= 2 order by ps.rate, ps.subject_key limit 1),
      'answers', coalesce((select jsonb_agg(
        private.answer_value(w."position", w.choice, w.guessed, w.elapsed_ms)
        || jsonb_build_object('correct', w.correct, 'correct_choice', w.correct_choice) order by w."position"
      ) from work w where w.user_id = r.user_id), '[]'::jsonb)
    ) || case when item.pace = 'exam' then jsonb_build_object('finish_ms', r.finish_ms)
      else '{}'::jsonb end as details
    from ranked r left join streaks s using (user_id)
  )
  select jsonb_build_object(
    'id', item.id, 'version', item.version, 'ended_by', item.ended_by,
    'ranking', coalesce((select jsonb_agg(summary ||
      case when item.visibility = 'open' then details else '{}'::jsonb end order by rank, user_id)
      from profiles), '[]'::jsonb),
    'me', (select summary || details || jsonb_build_object('subjects', coalesce((
      select jsonb_agg(to_jsonb(ps) - 'user_id' - 'rate' order by ps.subject_key)
      from personal_subjects ps where ps.user_id = actor
    ), '[]'::jsonb)) from profiles where user_id = actor),
    'questions', coalesce((select jsonb_agg(q.content || jsonb_build_object(
      'position', q."position", 'correct_choice', q.correct_choice, 'accuracy_pct', s.accuracy_pct
    ) || case when item.visibility = 'anonymous' then jsonb_build_object('unanswered_count', s.unanswered_count)
      else '{}'::jsonb end order by q."position")
      from questions q left join question_stats s using ("position")), '[]'::jsonb),
    'subjects', coalesce((select jsonb_agg(to_jsonb(s) order by s.accuracy_pct desc, s.subject_key)
      from subject_stats s), '[]'::jsonb),
    'easiest_subject', (select to_jsonb(s) from subject_stats s order by s.accuracy_pct desc, s.subject_key limit 1),
    'hardest_subject', (select to_jsonb(s) from subject_stats s order by s.accuracy_pct, s.subject_key limit 1)
  ) into result;
  return result;
end;
$$;

create function public.my_rooms()
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', r.id, 'code', r.code, 'name', r.name, 'host', r.host,
    'pace', r.pace, 'visibility', r.visibility, 'phase', r.phase,
    'starts_at', r.starts_at, 'version', r.version, 'invited_by', i.invited_by
  ) order by coalesce(r.starts_at, r.created_at), r.id)
  from public.rooms r
  left join public.room_members m on m.room_id = r.id and m.user_id = actor and m.left_at is null
  left join public.room_invites i on i.room_id = r.id and i.user_id = actor and r.phase <> 'done'
  where (m.user_id is not null or i.user_id is not null) and private.room_is_current(r, statement_timestamp())
  ), '[]'::jsonb);
end;
$$;

create function private.can_receive_room(topic text)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select case when topic ~ '^room:[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$' and private.google_session()
    then exists (
      select 1 from public.rooms r join public.room_members m on m.room_id = r.id
      where r.id = substring(topic from 6)::uuid and m.user_id = auth.uid() and m.left_at is null
        and private.room_is_current(r, statement_timestamp())
    ) else false end;
$$;

create policy "salas: receber broadcast" on realtime.messages for select to authenticated
  using (extension = 'broadcast' and topic = (select realtime.topic())
    and private.can_receive_room((select realtime.topic())));
create policy "salas: restringir leitura do canal" on realtime.messages as restrictive
  for select to authenticated
  using (case when topic like 'room:%' or (select realtime.topic()) like 'room:%'
    then extension = 'broadcast' and topic = (select realtime.topic())
      and private.can_receive_room((select realtime.topic())) else true end);
create policy "salas: impedir leitura sem sessão" on realtime.messages as restrictive
  for select to anon
  using (coalesce(topic not like 'room:%', true) and coalesce((select realtime.topic()) not like 'room:%', true));
create policy "salas: impedir insert pelo cliente" on realtime.messages as restrictive
  for insert to anon, authenticated
  with check (coalesce(topic not like 'room:%', true) and coalesce((select realtime.topic()) not like 'room:%', true));
create policy "salas: impedir update pelo cliente" on realtime.messages as restrictive
  for update to anon, authenticated
  using (topic not like 'room:%')
  with check (topic not like 'room:%');
create policy "salas: impedir delete pelo cliente" on realtime.messages as restrictive
  for delete to anon, authenticated using (topic not like 'room:%');

create function private.broadcast_room()
returns trigger
language plpgsql security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' or new.version is distinct from old.version then
    perform realtime.send(jsonb_build_object('version', new.version), 'room_changed', 'room:' || new.id, true);
  end if;
  return new;
end;
$$;

create trigger rooms_broadcast after insert or update on public.rooms
for each row execute function private.broadcast_room();

revoke execute on function private.room_is_current(public.rooms, timestamptz), private.purge_old_rooms(),
  private.room_for_member(uuid, uuid), private.bump_room(uuid), private.finish_room(uuid, uuid, timestamptz),
  private.transfer_host(public.rooms, timestamptz), private.open_question(public.rooms, integer, timestamptz),
  private.reveal_question(public.rooms, timestamptz), private.refresh_room(public.rooms, timestamptz),
  private.elapsed_milliseconds(timestamptz, timestamptz),
  private.store_questions(uuid, jsonb, integer), private.question_limit(public.rooms),
  private.answer_value(integer, integer, boolean, bigint), private.can_receive_room(text),
  private.broadcast_room() from public, anon, authenticated;
grant execute on function private.can_receive_room(text) to authenticated;

revoke execute on function public.create_room(text, timestamptz, text, text, integer, integer, text, integer, timestamptz),
  public.join_room(text), public.leave_room(uuid), public.close_room(uuid), public.invite_to_room(uuid, uuid[]),
  public.start_room(uuid, jsonb), public.add_questions(uuid, jsonb), public.answer_question(uuid, integer, integer, boolean),
  public.submit_exam(uuid), public.advance_room(uuid, bigint), public.end_room(uuid), public.start_essay(uuid, text),
  public.heartbeat(uuid), public.room_state(uuid), public.room_results(uuid), public.my_rooms()
  from public, anon, authenticated;
grant execute on function public.create_room(text, timestamptz, text, text, integer, integer, text, integer, timestamptz),
  public.join_room(text), public.leave_room(uuid), public.close_room(uuid), public.invite_to_room(uuid, uuid[]),
  public.start_room(uuid, jsonb), public.add_questions(uuid, jsonb), public.answer_question(uuid, integer, integer, boolean),
  public.submit_exam(uuid), public.advance_room(uuid, bigint), public.end_room(uuid), public.start_essay(uuid, text),
  public.heartbeat(uuid), public.room_state(uuid), public.room_results(uuid), public.my_rooms()
  to authenticated;
