import { readFile } from 'node:fs/promises';
import { PGlite } from '@electric-sql/pglite';

export const owner = '00000000-0000-4000-8000-000000000001';
export const friend = '00000000-0000-4000-8000-000000000002';
export const stranger = '00000000-0000-4000-8000-000000000003';
export const anonymous = '00000000-0000-4000-8000-000000000004';
export const guest = null;

const migrations = [
  '20261212200000_profiles.sql',
  '20261217000000_friends.sql',
  '20261217000100_materials.sql',
  '20261217000200_rooms.sql',
  '20261217000300_account.sql',
  '20261217000400_room_summary_host_answers.sql',
];

export async function setup() {
  const db = new PGlite();
  await db.exec(`
    create role anon;
    create role authenticated;
    create schema auth;
    create schema realtime;
    grant usage on schema auth, realtime to anon, authenticated;
    create table auth.users (id uuid primary key, raw_user_meta_data jsonb);
    create function auth.jwt() returns jsonb language sql stable as
      $$ select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb $$;
    create function auth.uid() returns uuid language sql stable as
      $$ select (auth.jwt() ->> 'sub')::uuid $$;
    create function realtime.topic() returns text language sql stable as
      $$ select nullif(current_setting('realtime.topic', true), '') $$;
    create table realtime.messages (
      topic text not null, extension text not null, event text not null, payload jsonb not null, private boolean not null
    );
    alter table realtime.messages enable row level security;
    alter table realtime.messages force row level security;
    create function realtime.send(payload jsonb, event text, topic text, private boolean)
    returns void language sql as
      $$ insert into realtime.messages values (topic, 'broadcast', event, payload, private) $$;
    grant select, insert, update, delete on realtime.messages to anon, authenticated;
    create policy existing_read on realtime.messages for select to anon, authenticated using (true);
    create policy existing_write on realtime.messages for insert to anon, authenticated with check (true);
  `);
  const people = [[owner, 'Dono'], [friend, 'Amigo'], [stranger, 'Estranho'], [anonymous, 'Anônimo']];
  for (const [id, name] of people) {
    await db.query('insert into auth.users values ($1, $2)', [
      id, { full_name: name, avatar_url: 'https://example.com/user.png' },
    ]);
  }
  for (const migration of migrations) {
    const url = new URL(`../migrations/${migration}`, import.meta.url);
    await db.exec(await readFile(url, 'utf8'));
  }
  return db;
}

export async function asUser(db, actor, sql, args = [], { topic = '', provider = 'google' } = {}) {
  const jwt = actor ? { sub: actor, is_anonymous: actor === anonymous, app_metadata: { provider } } : {};
  await db.query(`select set_config('request.jwt.claims', $1, false), set_config('realtime.topic', $2, false)`, [
    JSON.stringify(jwt), topic,
  ]);
  await db.exec(actor ? 'set role authenticated' : 'set role anon');
  try {
    return await db.query(sql, args);
  } finally {
    await db.exec('reset role');
  }
}

export const rpcTypes = {
  my_friend_code: [],
  request_friend: ['text'],
  answer_friend: ['uuid', 'boolean'],
  remove_friend: ['uuid'],
  list_friends: [],
  share_material: ['uuid', 'text', 'text', 'bigint', 'uuid[]'],
  unshare_material: ['uuid', 'uuid'],
  delete_material: ['uuid'],
  my_shared_materials: [],
  shared_with_me: [],
  create_room: ['text', 'timestamptz', 'text', 'text', 'integer', 'integer', 'text', 'integer', 'timestamptz', 'jsonb'],
  join_room: ['text'],
  leave_room: ['uuid'],
  close_room: ['uuid'],
  invite_to_room: ['uuid', 'uuid[]'],
  start_room: ['uuid', 'jsonb'],
  add_questions: ['uuid', 'jsonb'],
  answer_question: ['uuid', 'integer', 'integer', 'boolean'],
  submit_exam: ['uuid'],
  advance_room: ['uuid', 'bigint'],
  end_room: ['uuid'],
  start_essay: ['uuid', 'text'],
  heartbeat: ['uuid'],
  room_state: ['uuid'],
  room_results: ['uuid'],
  my_rooms: [],
  delete_account: [],
};

export async function rpc(db, actor, name, ...args) {
  const parameters = rpcTypes[name].slice(0, args.length).map((type, index) => `$${index + 1}::${type}`).join(', ');
  const { rows } = await asUser(db, actor, `select public.${name}(${parameters}) as result`, args);
  return rows[0].result;
}

export function makeQuestions(count, offset = 0) {
  return Array.from({ length: count }, (_, i) => {
    const index = i + offset;
    return {
      id: `q${index + 1}`,
      subject_key: index < 2 ? 'math' : 'law',
      subject_name: index < 2 ? 'Matemática' : 'Direito',
      topic: 'Tópico',
      statement: `Enunciado ${index + 1}`,
      text: null,
      figure: null,
      options: ['A', 'B', 'C'],
      correct_choice: index % 3,
    };
  });
}

export function createRoom(db, actor = owner, options = {}) {
  const {
    name = 'Sala de estudos', visibility = 'open', pace = 'host',
    seconds = pace === 'timed' ? 30 : null, minutes = pace === 'exam' ? 20 : null,
    essay = 'none', essayMinutes = null, essayDeadline = null, summary = null,
  } = options;
  return rpc(db, actor, 'create_room', name, null, visibility, pace, seconds, minutes, essay, essayMinutes, essayDeadline, summary);
}
