alter table public.rooms add column if not exists summary jsonb;

create or replace function private.valid_room_summary(
  summary jsonb, exam_minutes integer, seconds_per_question integer
)
returns boolean
language plpgsql immutable
set search_path = ''
as $$
begin
  if summary is null then
    return true;
  end if;
  if jsonb_typeof(summary) <> 'object' or octet_length(summary::text) > 65536 then
    return false;
  end if;
  if not summary ?& array['question_count', 'minutes', 'seconds', 'content']
    or summary - array['question_count', 'minutes', 'seconds', 'content'] <> '{}'::jsonb
    or jsonb_typeof(summary -> 'question_count') <> 'number'
    or (summary ->> 'question_count') !~ '^([1-9]|[1-5][0-9]|60)$'
    or summary -> 'minutes' is distinct from coalesce(to_jsonb(exam_minutes), 'null'::jsonb)
    or summary -> 'seconds' is distinct from coalesce(to_jsonb(seconds_per_question), 'null'::jsonb)
    or jsonb_typeof(summary -> 'content') <> 'array' then
    return false;
  end if;
  return jsonb_array_length(summary -> 'content') between 1 and (summary ->> 'question_count')::integer
    and not exists (
      select 1 from jsonb_array_elements(summary -> 'content') as content(pair)
      where case when jsonb_typeof(pair) = 'array' then
        jsonb_array_length(pair) <> 2
        or jsonb_typeof(pair -> 0) <> 'string' or jsonb_typeof(pair -> 1) <> 'string'
        or char_length(trim(pair ->> 0)) not between 1 and 80
        or char_length(pair ->> 0) > 80 or char_length(pair ->> 1) > 80
      else true end
    );
end;
$$;

revoke execute on function private.valid_room_summary(jsonb, integer, integer) from public, anon, authenticated;

alter table public.rooms drop constraint if exists rooms_summary_check;
alter table public.rooms add constraint rooms_summary_check
  check (private.valid_room_summary(summary, exam_minutes, seconds_per_question));

drop function if exists public.create_room(text, timestamptz, text, text, integer, integer, text, integer, timestamptz);

create or replace function public.create_room(
  name text, starts_at timestamptz, visibility text, pace text, seconds_per_question integer,
  exam_minutes integer, essay text, essay_minutes integer, essay_deadline timestamptz,
  summary jsonb default null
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
  if not private.valid_room_summary(summary, exam_minutes, seconds_per_question) then
    raise exception 'resumo_invalido';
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
      exam_minutes, essay, essay_minutes, essay_deadline, summary
    ) values (
      actor, actor, private.random_code(6), trim(name), starts_at, visibility, pace,
      seconds_per_question, exam_minutes, essay, essay_minutes, essay_deadline, summary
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

revoke execute on function public.create_room(text, timestamptz, text, text, integer, integer, text, integer, timestamptz, jsonb)
  from public, anon, authenticated;
grant execute on function public.create_room(text, timestamptz, text, text, integer, integer, text, integer, timestamptz, jsonb)
  to authenticated;

create or replace function public.room_state(room uuid)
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
    'summary', item.summary, 'phase', item.phase, 'version', item.version, 'server_now', instant, 'starts_at', item.starts_at,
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

create or replace function public.my_rooms()
returns jsonb
language plpgsql stable security definer
set search_path = ''
as $$
declare
  actor uuid := private.require_google();
begin
  return coalesce((select jsonb_agg(jsonb_build_object(
    'id', r.id, 'code', r.code, 'name', r.name, 'host', r.host,
    'summary', r.summary, 'pace', r.pace, 'visibility', r.visibility, 'phase', r.phase,
    'starts_at', r.starts_at, 'version', r.version, 'invited_by', i.invited_by
  ) order by coalesce(r.starts_at, r.created_at), r.id)
  from public.rooms r
  left join public.room_members m on m.room_id = r.id and m.user_id = actor and m.left_at is null
  left join public.room_invites i on i.room_id = r.id and i.user_id = actor and r.phase <> 'done'
  where (m.user_id is not null or i.user_id is not null) and private.room_is_current(r, statement_timestamp())
  ), '[]'::jsonb);
end;
$$;

create or replace function public.answer_question(room uuid, "position" integer, choice integer, guessed boolean)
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
    where item.pace in ('exam', 'host');
  if not found then
    raise exception 'questao_ja_respondida';
  end if;
  update public.room_members set last_seen_at = instant where room_id = item.id and user_id = actor;
  item := private.refresh_room(item, instant);
  return jsonb_build_object('version', private.bump_room(item.id));
end;
$$;
