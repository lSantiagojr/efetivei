import assert from 'node:assert/strict';
import { asUser, friend, makeQuestions, owner, rpcTypes, setup, stranger } from './harness.mjs';

const material = '01000000-0000-4000-8000-000000000001';
const exampleTimes = {
  server_now: '2026-12-17T15:00:06+00:00',
  phase_started_at: '2026-12-17T15:00:00+00:00',
  started_at: '2026-12-17T14:59:00+00:00',
  ends_at: '2026-12-17T15:09:00+00:00',
  deadline: '2026-12-17T15:20:00+00:00',
};

export async function captureContractExamples() {
  const db = await setup();
  const replacements = new Map();
  const examples = {};
  let roomCount = 0;

  function normalize(value, key) {
    if (Array.isArray(value)) return value.map((entry) => normalize(entry));
    if (value && typeof value === 'object') {
      return Object.fromEntries(Object.entries(value).map(([field, entry]) => [field, normalize(entry, field)]));
    }
    if (typeof value === 'string' && Object.hasOwn(exampleTimes, key)) {
      assert.ok(Number.isFinite(Date.parse(value)), key);
      return exampleTimes[key];
    }
    return replacements.get(value) ?? value;
  }

  async function call(actor, name, request = {}, variant = null) {
    const args = Object.entries(request);
    const params = args.map(([key], index) => `"${key}" => $${index + 1}::${rpcTypes[name][index]}`);
    const { rows: [{ response }] } = await asUser(db, actor,
      `select public.${name}(${params.join(', ')}) as response`, args.map(([, value]) => value));
    if (name === 'my_friend_code') replacements.set(response.code, 'Q7A4BC89');
    if (name === 'create_room') {
      roomCount += 1;
      replacements.set(response.id, `02000000-0000-4000-8000-${String(roomCount).padStart(12, '0')}`);
      replacements.set(response.code, `7B8H2${roomCount + 2}`);
    }
    const example = { request: normalize(request), response: normalize(response) };
    if (variant) {
      examples[name].variants ??= {};
      examples[name].variants[variant] = example;
    } else {
      examples[name] = example;
    }
    return response;
  }

  function roomArgs(pace, visibility, essay = 'none') {
    return {
      name: 'Sala de estudos', starts_at: null, visibility, pace, seconds_per_question: pace === 'timed' ? 30 : null,
      exam_minutes: pace === 'exam' ? 20 : null, essay, essay_minutes: essay === 'live' ? 10 : null,
      essay_deadline: null, summary: null,
    };
  }

  try {
    const { code } = await call(friend, 'my_friend_code');
    await call(owner, 'request_friend', { code });
    await call(friend, 'answer_friend', { user: owner, accept: true });
    await call(owner, 'list_friends');
    await call(owner, 'share_material', {
      id: material, title: 'Resumo', drive_file_id: '01AbCdEfGhIj', bytes: 48000, friends: [friend],
    });
    await call(owner, 'my_shared_materials');
    await call(friend, 'shared_with_me');
    await call(owner, 'unshare_material', { id: material, friend });
    await call(owner, 'delete_material', { id: material });

    const host = await call(owner, 'create_room', {
      ...roomArgs('host', 'anonymous', 'live'),
      summary: { question_count: 1, minutes: null, seconds: null, content: [['Matemática', 'Tópico']] },
    });
    await call(owner, 'invite_to_room', { room: host.id, friends: [friend] });
    await call(friend, 'my_rooms');
    await call(friend, 'join_room', { code: host.code });
    await call(owner, 'start_essay', { room: host.id, theme: 'O acesso à educação' });
    await call(owner, 'start_room', { room: host.id, questions: makeQuestions(1) });
    await call(owner, 'add_questions', { room: host.id, questions: makeQuestions(1, 1) });
    await call(owner, 'answer_question', { room: host.id, position: 1, choice: 0, guessed: false });
    await db.query('update public.room_answers set elapsed_ms = 6200 where room_id = $1', [host.id]);
    await call(owner, 'heartbeat', { room: host.id });
    const active = await call(owner, 'room_state', { room: host.id });
    await call(owner, 'advance_room', { room: host.id, expected_version: active.version });
    await call(friend, 'room_state', { room: host.id }, 'anonymous_reveal');
    await call(friend, 'end_room', { room: host.id });
    await call(owner, 'room_results', { room: host.id });
    await call(friend, 'leave_room', { room: host.id });

    const exam = await call(owner, 'create_room', roomArgs('exam', 'open'), 'exam');
    await call(friend, 'join_room', { code: exam.code }, 'exam');
    await call(owner, 'start_room', { room: exam.id, questions: makeQuestions(5) }, 'exam');
    await call(owner, 'answer_question', { room: exam.id, position: 1, choice: 0, guessed: true }, 'exam');
    await call(friend, 'room_state', { room: exam.id }, 'exam_in_progress');
    await call(owner, 'submit_exam', { room: exam.id });
    await call(friend, 'submit_exam', { room: exam.id }, 'last_participant');
    await db.query(`
      update public.rooms set phase_started_at = statement_timestamp() - interval '4 minutes',
        ended_at = statement_timestamp() where id = $1
    `, [exam.id]);
    await db.query(`
      update public.room_members m set submitted_at = r.phase_started_at
        + case when m.user_id = $2 then interval '2 minutes' else interval '4 minutes' end
      from public.rooms r where r.id = $1 and m.room_id = r.id
    `, [exam.id, owner]);
    await call(friend, 'room_results', { room: exam.id }, 'open_exam');
    await call(owner, 'create_room', roomArgs('timed', 'open'), 'timed');

    const open = await call(owner, 'create_room', roomArgs('host', 'open'), 'open_host');
    await call(friend, 'join_room', { code: open.code }, 'open_host');
    await call(owner, 'start_room', { room: open.id, questions: makeQuestions(1) }, 'open_host');
    const hostState = await call(owner, 'room_state', { room: open.id }, 'open_question');
    await call(owner, 'advance_room', { room: open.id, expected_version: hostState.version }, 'open_host');
    await call(friend, 'room_state', { room: open.id }, 'open_reveal');

    const lobby = await call(owner, 'create_room', roomArgs('host', 'open'), 'lobby');
    await call(owner, 'close_room', { room: lobby.id });
    await call(stranger, 'join_room', { code: lobby.code }, 'unavailable');
    await db.query(`
      with inserted as (
        insert into auth.users select gen_random_uuid(), '{}'::jsonb from generate_series(1, 8) returning id
      )
      insert into public.room_members(room_id, user_id, joined_at, last_seen_at)
      select $1, id, now(), now() from inserted
    `, [open.id]);
    await call(stranger, 'join_room', { code: open.code }, 'full');
    await db.query(`
      insert into private.social_limits(user_id, action, attempted_at)
      values ($1, 'friend_code', array_fill(clock_timestamp(), array[20]))
      on conflict (user_id, action) do update set attempted_at = excluded.attempted_at
    `, [stranger]);
    await db.query(`
      update private.social_limits set attempted_at = array_fill(clock_timestamp(), array[20])
      where user_id = $1 and action = 'room_code'
    `, [stranger]);
    await call(stranger, 'request_friend', { code }, 'rate_limit');
    await call(stranger, 'join_room', { code: host.code }, 'rate_limit');
    await call(owner, 'remove_friend', { user: friend });
    await call(owner, 'delete_account');
    return examples;
  } finally {
    await db.close();
  }
}
