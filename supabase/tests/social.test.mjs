import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import { captureContractExamples } from './contract-examples.mjs';
import {
  anonymous, asUser, createRoom, friend, guest, makeQuestions, owner, rpc, rpcTypes, setup, stranger,
} from './harness.mjs';

const contractPath = new URL('./contrato.json', import.meta.url);
const contract = JSON.parse(await readFile(contractPath, 'utf8'));
const material = '01000000-0000-4000-8000-000000000001';
let db;

before(async () => { db = await setup(); });
after(async () => { await db?.close(); });

function deny(actor, name, error, ...args) {
  return assert.rejects(rpc(db, actor, name, ...args), { message: error });
}

async function acceptFriendship() {
  const { code } = await rpc(db, friend, 'my_friend_code');
  await rpc(db, owner, 'request_friend', code);
  await rpc(db, friend, 'answer_friend', owner, true);
}

async function join(room, actor = friend) {
  assert.equal((await rpc(db, actor, 'join_room', room.code)).id, room.id);
}

async function state(room, actor = owner) {
  return rpc(db, actor, 'room_state', room.id);
}

async function expired(room) {
  await db.query("update public.rooms set deadline = clock_timestamp() - interval '1 second' where id = $1", [room.id]);
}

function assertNoKey(value) {
  assert.doesNotMatch(JSON.stringify(value), /"correct_choice"|"correct_guesses"/);
}

function assertAnonymousRanking(ranking) {
  for (const entry of ranking) {
    assert.deepEqual(Object.keys(entry).sort(), ['answered', 'correct', 'id', 'name', 'photo', 'rank']);
  }
}

test('contrato.json coincide com chamadas reais das 27 RPCs', async () => {
  const examples = await captureContractExamples();
  if (process.env.UPDATE_SOCIAL_CONTRACT === '1') {
    contract.rpcs = examples;
    await writeFile(contractPath, `${JSON.stringify(contract, null, 2)}\n`, 'utf8');
  }
  assert.deepEqual(contract.rpcs, examples);
  assert.deepEqual(Object.keys(contract.rpcs).sort(), Object.keys(rpcTypes).sort());
  for (const [name, example] of Object.entries(contract.rpcs)) {
    assert.equal(Object.keys(example.request).length, rpcTypes[name].length, name);
    assert.equal(typeof example.response, 'object', name);
  }
});

test('ACL das tabelas e RPCs, inclusive sessão anônima com papel authenticated', async () => {
  const protectedTables = [
    'public.friend_codes', 'public.friendships', 'private.social_limits', 'public.materials',
    'public.material_shares', 'public.rooms', 'public.room_members', 'public.room_invites',
    'public.room_questions', 'public.room_answers', 'private.room_keys',
  ];
  for (const table of protectedTables) {
    const { rows: [acl] } = await db.query(`
      select relrowsecurity, relforcerowsecurity,
        has_table_privilege('authenticated', $1, 'SELECT,INSERT,UPDATE,DELETE') as auth_acl,
        has_table_privilege('anon', $1, 'SELECT,INSERT,UPDATE,DELETE') as anon_acl
      from pg_class where oid = $1::regclass
    `, [table]);
    assert.deepEqual(acl, { relrowsecurity: true, relforcerowsecurity: true, auth_acl: false, anon_acl: false });
    for (const actor of [owner, friend, stranger, anonymous, guest]) {
      await assert.rejects(asUser(db, actor, `select * from ${table}`), { code: '42501' });
      await assert.rejects(asUser(db, actor, `delete from ${table} where false`), { code: '42501' });
      await assert.rejects(asUser(db, actor, `insert into ${table} default values`), { code: '42501' });
    }
  }
  for (const [name, types] of Object.entries(rpcTypes)) {
    const args = types.map(() => null);
    await deny(guest, name, `permission denied for function ${name}`, ...args);
    await deny(anonymous, name, 'sessao_invalida', ...args);
    const { rows: [access] } = await db.query(`
      select prosecdef, proconfig, coalesce(proargnames, '{}'::text[]) as arg_names,
        has_function_privilege('authenticated', oid, 'EXECUTE') as authenticated,
        has_function_privilege('anon', oid, 'EXECUTE') as anon
      from pg_proc where oid = $1::regprocedure
    `, [`public.${name}(${types.join(',')})`]);
    assert.deepEqual(access, {
      prosecdef: true,
      proconfig: ['search_path=""'],
      arg_names: Object.keys(contract.rpcs[name].request),
      authenticated: true,
      anon: false,
    });
  }
  for (const actor of [owner, friend, stranger]) {
    const { rows } = await asUser(db, actor, 'select id from public.profiles');
    assert.deepEqual(rows, [{ id: actor }]);
  }
  assert.deepEqual((await asUser(db, anonymous, 'select id from public.profiles')).rows, []);
  await assert.rejects(asUser(db, guest, 'select id from public.profiles'), { code: '42501' });
  assert.deepEqual((await asUser(db, stranger,
    "update public.profiles set display_name = 'Outro' where id = $1 returning id", [owner])).rows, []);
  await assert.rejects(asUser(db, owner, 'select public.my_friend_code()', [], { provider: 'email' }), {
    message: 'sessao_invalida',
  });
});

test('amizade, limites e retirada imediata de material nos dois sentidos', async () => {
  for (const actor of [owner, friend, stranger]) {
    const { code } = await rpc(db, actor, 'my_friend_code');
    assert.match(code, /^[2-9A-HJ-NP-Z]{8}$/);
    assert.deepEqual(await rpc(db, actor, 'list_friends'), []);
  }
  const { code } = await rpc(db, friend, 'my_friend_code');
  assert.deepEqual(await rpc(db, owner, 'request_friend', ''), await rpc(db, owner, 'request_friend', code));
  assert.deepEqual(await rpc(db, owner, 'list_friends'), []);
  assert.equal((await rpc(db, friend, 'list_friends'))[0].direction, 'incoming');
  assert.deepEqual(await rpc(db, stranger, 'list_friends'), []);
  await deny(owner, 'answer_friend', 'pedido_inexistente', friend, true);
  await deny(stranger, 'answer_friend', 'pedido_inexistente', owner, true);
  await deny(owner, 'share_material', 'amizade_necessaria', material, 'PDF', '1234567890', 321, [friend]);
  await rpc(db, friend, 'answer_friend', owner, false);
  assert.deepEqual(await rpc(db, owner, 'list_friends'), []);
  await acceptFriendship();
  assert.equal((await rpc(db, friend, 'list_friends'))[0].status, 'accepted');

  await deny(owner, 'share_material', 'material_invalido', material, 'PDF', 'https://bad', 321, [friend]);
  await deny(owner, 'share_material', 'amizade_necessaria', material, 'PDF', '1234567890', 321, [stranger]);
  await rpc(db, owner, 'share_material', material, 'PDF', '1234567890', 321, [friend, friend]);
  await rpc(db, stranger, 'share_material', material, 'Outro', '1234567890', 1, []);
  assert.equal((await rpc(db, owner, 'my_shared_materials'))[0].title, 'PDF');
  await rpc(db, stranger, 'delete_material', material);
  assert.equal((await rpc(db, owner, 'my_shared_materials')).length, 1);
  const reverse = '01000000-0000-4000-8000-000000000002';
  await rpc(db, friend, 'share_material', reverse, 'Volta', '1234567890', 321, [owner]);
  assert.deepEqual((await rpc(db, owner, 'my_shared_materials'))[0].friends, [friend]);
  assert.deepEqual(await rpc(db, stranger, 'my_shared_materials'), []);
  assert.deepEqual(await rpc(db, stranger, 'shared_with_me'), []);
  assert.equal((await rpc(db, friend, 'shared_with_me'))[0].link, 'https://drive.google.com/file/d/1234567890/view');
  assert.deepEqual(await rpc(db, stranger, 'unshare_material', material, friend), { ok: true });
  assert.deepEqual(await rpc(db, friend, 'delete_material', material), { ok: true });
  assert.equal((await rpc(db, friend, 'shared_with_me')).length, 1);
  await rpc(db, stranger, 'remove_friend', owner);
  assert.equal((await rpc(db, friend, 'shared_with_me')).length, 1);
  await rpc(db, owner, 'unshare_material', material, friend);
  assert.deepEqual(await rpc(db, friend, 'shared_with_me'), []);
  await rpc(db, owner, 'share_material', material, 'PDF', '1234567890', 321, [friend]);
  await rpc(db, friend, 'remove_friend', owner);
  assert.deepEqual(await rpc(db, friend, 'shared_with_me'), []);
  assert.deepEqual(await rpc(db, owner, 'shared_with_me'), []);
  assert.deepEqual((await rpc(db, owner, 'my_shared_materials'))[0].friends, []);
  await rpc(db, owner, 'delete_material', material);
  assert.deepEqual(await rpc(db, owner, 'my_shared_materials'), []);
  await rpc(db, friend, 'delete_material', reverse);

  for (let i = 0; i < 20; i += 1) {
    assert.deepEqual(await rpc(db, stranger, 'request_friend', ''), { ok: true });
  }
  assert.deepEqual(await rpc(db, stranger, 'request_friend', code), { message: 'limite_tentativas' });
  await db.query(`
    insert into public.materials (id, owner, title, drive_file_id, bytes)
    select gen_random_uuid(), $1, 'PDF', '1234567890', 321 from generate_series(1, 200)
  `, [stranger]);
  await deny(stranger, 'share_material', 'limite_materiais', material, 'PDF', '1234567890', 321, []);
});

test('lobby, convite, canal privado, permissões de membro e fechamento', async () => {
  await acceptFriendship();
  const room = await createRoom(db);
  const topic = `room:${room.id}`;
  assert.match(room.code, /^[2-9A-HJ-NP-Z]{6}$/);
  assert.deepEqual(await rpc(db, stranger, 'my_rooms'), []);
  await deny(stranger, 'invite_to_room', 'sala_indisponivel', room.id, [owner]);
  await deny(owner, 'invite_to_room', 'amizade_necessaria', room.id, [stranger]);
  await rpc(db, owner, 'invite_to_room', room.id, [friend]);
  assert.equal((await rpc(db, friend, 'my_rooms'))[0].invited_by, owner);
  const selectMessages = 'select payload, private from realtime.messages where topic = $1';
  assert.deepEqual((await asUser(db, friend, selectMessages, [topic], { topic })).rows, []);
  const outsiderCalls = {
    leave_room: [], close_room: [], start_room: [makeQuestions(1)], add_questions: [makeQuestions(1)],
    answer_question: [1, 0, false], submit_exam: [], advance_room: [1],
    end_room: [], start_essay: ['Tema'], heartbeat: [], room_state: [], room_results: [],
  };
  for (const [name, args] of Object.entries(outsiderCalls)) {
    await deny(stranger, name, 'sala_indisponivel', room.id, ...args);
  }
  await join(room);
  await rpc(db, friend, 'invite_to_room', room.id, [owner]);
  assert.equal((await rpc(db, friend, 'my_rooms'))[0].invited_by, null);
  assert.equal((await state(room, friend)).members.find(({ id }) => id === owner).name, 'Dono');
  for (const viewer of [owner, friend]) {
    const { rows } = await asUser(db, viewer, selectMessages, [topic], { topic });
    assert.ok(rows.length);
    assert.ok(rows.every(({ payload, private: privateChannel }) => privateChannel &&
      Object.keys(payload).join() === 'version' && Number.isInteger(payload.version)));
    await assert.rejects(asUser(db, viewer, `
      insert into realtime.messages values ($1, 'broadcast', 'room_changed', '{"version":99}', true)
    `, [topic], { topic }), { code: '42501' });
  }
  for (const viewer of [stranger, anonymous, guest]) {
    assert.deepEqual((await asUser(db, viewer, selectMessages, [topic], { topic })).rows, []);
  }
  assert.deepEqual((await asUser(db, friend, selectMessages, [topic], { topic: 'room:' + material })).rows, []);
  await deny(friend, 'close_room', 'somente_anfitriao', room.id);
  await deny(friend, 'start_room', 'somente_anfitriao', room.id, makeQuestions(1));
  await deny(friend, 'add_questions', 'somente_anfitriao', room.id, makeQuestions(1));
  await deny(friend, 'start_essay', 'somente_anfitriao', room.id, 'Tema');
  await rpc(db, owner, 'close_room', room.id);
  assert.equal((await state(room, friend)).phase, 'done');
  assert.deepEqual(await rpc(db, stranger, 'join_room', room.code), { message: 'sala_indisponivel' });
});

test('sair sozinho encerra a sala e não abre brecha na cota', async () => {
  const room = await createRoom(db);
  await rpc(db, owner, 'leave_room', room.id);
  assert.equal((await db.query('select phase from public.rooms where id = $1', [room.id])).rows[0].phase, 'done');
});

test('anfitrião que volta sozinho depois de horas continua anfitrião', async () => {
  const room = await createRoom(db, owner, { pace: 'host' });
  await db.query("update public.room_members set last_seen_at = last_seen_at - interval '1 day' where room_id = $1", [room.id]);
  await rpc(db, owner, 'start_room', room.id, makeQuestions(1));
  assert.equal((await state(room)).host, owner);
  await rpc(db, owner, 'end_room', room.id);
});

test('sala não aceita data sem limite', async () => {
  await deny(owner, 'create_room', 'sala_invalida', 'Longe', '9999-01-01T00:00:00Z', 'open', 'host', null, null, 'none', null, null);
});

test('foto do perfil não pode ser trocada pelo cliente e o Google vinculado depois vale', async () => {
  await assert.rejects(asUser(db, owner, "update public.profiles set avatar_url = 'https://x.example/a.png' where id = $1", [owner]),
    /permission denied/);
  await db.query(`select set_config('request.jwt.claims', $1, false)`, [JSON.stringify({
    sub: owner, is_anonymous: false, app_metadata: { provider: 'email', providers: ['email', 'google'] },
  })]);
  assert.equal((await db.query('select private.google_session() as ok')).rows[0].ok, true);
});

test('pedido cruzado vira amizade e desfazer apaga os convites', async () => {
  const mine = (await rpc(db, owner, 'my_friend_code')).code;
  const theirs = (await rpc(db, friend, 'my_friend_code')).code;
  await rpc(db, owner, 'remove_friend', friend);
  await rpc(db, owner, 'request_friend', theirs);
  await rpc(db, friend, 'request_friend', mine);
  assert.equal((await rpc(db, owner, 'list_friends'))[0].status, 'accepted');
  const room = await createRoom(db);
  await rpc(db, owner, 'invite_to_room', room.id, [friend]);
  const listed = async () => (await rpc(db, friend, 'my_rooms')).some(({ id }) => id === room.id);
  assert.equal(await listed(), true);
  await rpc(db, owner, 'remove_friend', friend);
  assert.equal(await listed(), false);
  await rpc(db, owner, 'leave_room', room.id);
  await acceptFriendship();
});

test('transferência respeita a cota e mantém o canal inacessível para quem saiu', async () => {
  const occupied = [];
  for (let i = 0; i < 5; i += 1) occupied.push(await createRoom(db, friend));
  const room = await createRoom(db);
  await join(room);
  await join(room, stranger);
  await db.query(
    "update public.room_members set joined_at = joined_at - interval '1 second' where room_id = $1 and user_id = $2",
    [room.id, friend],
  );
  await rpc(db, owner, 'leave_room', room.id);
  assert.equal((await state(room, friend)).host, stranger);
  const topic = `room:${room.id}`;
  assert.deepEqual((await asUser(db, owner, 'select payload from realtime.messages where topic = $1',
    [topic], { topic })).rows, []);
  await rpc(db, stranger, 'close_room', room.id);
  for (const item of occupied) await rpc(db, friend, 'close_room', item.id);
});

test('timed aberto: resposta única, prazo, avanço repetido e encerramento por membro', async () => {
  const room = await createRoom(db, owner, { pace: 'timed', seconds: 30 });
  await join(room);
  await rpc(db, owner, 'start_room', room.id, makeQuestions(2));
  await rpc(db, owner, 'add_questions', room.id, makeQuestions(1, 2));
  await deny(owner, 'submit_exam', 'fase_invalida', room.id);
  await deny(owner, 'close_room', 'fase_invalida', room.id);
  await rpc(db, owner, 'answer_question', room.id, 1, 0, true);
  await deny(owner, 'answer_question', 'questao_ja_respondida', room.id, 1, 1, false);
  const open = await state(room, friend);
  assert.equal(open.queued_questions, 2);
  assert.equal(open.members.find(({ id }) => id === owner).answered, true);
  assert.deepEqual(open.my_answers, []);
  assert.equal(open.revealed_answers, undefined);
  assertNoKey(open);
  assert.ok(Number.isInteger((await state(room)).my_answers[0].elapsed_ms));
  assert.deepEqual(await rpc(db, owner, 'advance_room', room.id, open.version), { version: open.version });
  assert.equal((await state(room)).phase, 'question');
  await deny(friend, 'room_results', 'resultado_indisponivel', room.id);
  await deny(friend, 'advance_room', 'somente_anfitriao', room.id, open.version);
  await expired(room);
  await deny(friend, 'answer_question', 'prazo_encerrado', room.id, 1, 1, false);
  const advanced = await rpc(db, friend, 'advance_room', room.id, open.version);
  assert.deepEqual(await rpc(db, friend, 'advance_room', room.id, open.version), advanced);
  const reveal = await state(room, friend);
  assert.equal(reveal.phase, 'reveal');
  assert.equal(Date.parse(reveal.deadline) - Date.parse(reveal.phase_started_at), 8000);
  assert.equal(reveal.questions[0].correct_choice, 0);
  assert.deepEqual(reveal.revealed_answers, [
    { user_id: owner, name: 'Dono', position: 1, choice: 0 },
    { user_id: friend, name: 'Amigo', position: 1, choice: null },
  ]);
  await expired(room);
  await rpc(db, friend, 'advance_room', room.id, reveal.version);
  const next = await state(room);
  assert.equal(next.position, 2);
  assertNoKey(next);
  await rpc(db, owner, 'answer_question', room.id, 2, 1, false);
  await rpc(db, friend, 'answer_question', room.id, 2, 0, false);
  assert.equal((await state(room)).phase, 'reveal');
  await rpc(db, friend, 'end_room', room.id);
  const result = await rpc(db, owner, 'room_results', room.id);
  assert.equal(result.ended_by, friend);
  assert.equal(result.questions.length, 2);
  assert.equal(result.ranking[0].answers[0].choice, 0);
});

test('resumo validado aparece para convidados e membros, mantendo salas antigas', async () => {
  const legacy = await rpc(db, owner, 'create_room', 'Antiga', null, 'open', 'host', null, null, 'none', null, null);
  const summary = { question_count: 5, minutes: 20, seconds: null, content: [['Matemática', 'Frações']] };
  const room = await createRoom(db, owner, { name: 'Revisão', pace: 'exam', summary });
  await rpc(db, owner, 'invite_to_room', room.id, [friend]);
  await deny(friend, 'room_state', 'sala_indisponivel', room.id);
  const invite = (await rpc(db, friend, 'my_rooms')).find(({ id }) => id === room.id);
  assert.equal(invite.name, 'Revisão');
  assert.deepEqual(invite.summary, summary);
  assert.ok(!(await rpc(db, stranger, 'my_rooms')).some(({ id }) => id === room.id));
  await join(room);
  await join(legacy);
  const lobby = await state(room, friend);
  assert.equal(lobby.name, 'Revisão');
  assert.equal(lobby.phase, 'lobby');
  assert.deepEqual(lobby.questions, []);
  assert.deepEqual(lobby.summary, summary);
  assertNoKey(lobby);
  assert.equal((await state(legacy, friend)).summary, null);
  assert.equal((await rpc(db, friend, 'my_rooms')).find(({ id }) => id === legacy.id).summary, null);

  for (const bad of [
    { ...summary, correct_choice: 0 },
    { ...summary, question_count: '5' },
    { ...summary, minutes: 30 },
    { ...summary, content: ['Matemática'] },
    { ...summary, content: [['Matemática', { correct_choice: 0 }]] },
    { ...summary, content: [['Matemática', 'x'.repeat(65536)]] },
  ]) {
    await assert.rejects(createRoom(db, owner, { pace: 'exam', summary: bad }), { message: 'resumo_invalido' });
  }
  await assert.rejects(
    db.query('update public.rooms set summary = \'{}\'::jsonb where id = $1', [room.id]),
    { constraint: 'rooms_summary_check' },
  );
  const migration = new URL('../migrations/20261217000400_room_summary_host_answers.sql', import.meta.url);
  await db.exec(await readFile(migration, 'utf8'));
  assert.deepEqual((await state(room, friend)).summary, summary);
  await rpc(db, owner, 'close_room', room.id);
  await rpc(db, owner, 'close_room', legacy.id);
});

test('host aberto: só o anfitrião fecha e avança, inclusive depois da transferência', async () => {
  const room = await createRoom(db);
  await join(room);
  await rpc(db, owner, 'start_room', room.id, makeQuestions(2));
  await db.query("update public.rooms set phase_started_at = clock_timestamp() - interval '2 seconds' where id = $1", [room.id]);
  await rpc(db, owner, 'answer_question', room.id, 1, 0, false);
  await rpc(db, friend, 'answer_question', room.id, 1, 0, true);
  const allAnswered = await state(room);
  assert.equal(allAnswered.phase, 'question');
  assert.equal(allAnswered.deadline, null);
  assert.ok(allAnswered.members.every(({ answered }) => answered));
  assert.ok(allAnswered.my_answers[0].elapsed_ms >= 2000);
  await rpc(db, friend, 'answer_question', room.id, 1, 1, false);
  const changed = await state(room, friend);
  assert.equal(changed.phase, 'question');
  assert.deepEqual(changed.my_answers.map(({ choice, guessed }) => [choice, guessed]), [[1, false]]);
  const other = await state(room);
  assert.equal(other.revealed_answers, undefined);
  assertNoKey(other);
  await deny(friend, 'advance_room', 'somente_anfitriao', room.id, changed.version);
  await rpc(db, owner, 'leave_room', room.id);
  const transferred = await state(room, friend);
  assert.equal(transferred.host, friend);
  assert.equal(transferred.phase, 'question');
  const closed = await rpc(db, friend, 'advance_room', room.id, transferred.version);
  assert.deepEqual(await rpc(db, friend, 'advance_room', room.id, transferred.version), closed);
  const reveal = await state(room, friend);
  assert.equal(reveal.phase, 'reveal');
  assert.equal(reveal.deadline, null);
  assert.equal(reveal.revealed_answers.find(({ user_id }) => user_id === friend).choice, 1);
  await deny(friend, 'answer_question', 'fase_invalida', room.id, 1, 0, true);
  await rpc(db, friend, 'heartbeat', room.id);
  assert.equal((await state(room, friend)).phase, 'reveal');
  await rpc(db, friend, 'advance_room', room.id, reveal.version);
  await deny(friend, 'answer_question', 'questao_indisponivel', room.id, 1, 0, true);
  await join(room, owner);
  await rpc(db, friend, 'answer_question', room.id, 2, 1, false);
  const next = await state(room, friend);
  await rpc(db, friend, 'advance_room', room.id, next.version);
  const corrected = await state(room, owner);
  assert.deepEqual(corrected.revealed_answers, [
    { user_id: owner, name: 'Dono', position: 2, choice: null },
    { user_id: friend, name: 'Amigo', position: 2, choice: 1 },
  ]);
  await deny(owner, 'answer_question', 'fase_invalida', room.id, 2, 1, false);
  await rpc(db, owner, 'end_room', room.id);
  assert.deepEqual((await state(room, friend)).revealed_answers.slice(2), corrected.revealed_answers);
  const result = await rpc(db, friend, 'room_results', room.id);
  assert.equal(result.ranking.find(({ id }) => id === owner).answers[1].choice, null);
});

test('host anônimo: correção só informa o total sem resposta sobre as omissões', async () => {
  const room = await createRoom(db, owner, { visibility: 'anonymous' });
  await join(room);
  await rpc(db, owner, 'start_room', room.id, makeQuestions(2));
  await rpc(db, owner, 'answer_question', room.id, 1, 0, true);
  await rpc(db, owner, 'advance_room', room.id, (await state(room)).version);
  const reveal = await state(room, friend);
  assert.equal(reveal.phase, 'reveal');
  assert.equal(reveal.revealed_answers, undefined);
  assert.equal(reveal.questions[0].unanswered_count, 1);
  assert.deepEqual(reveal.my_answers, []);
  assert.doesNotMatch(JSON.stringify(reveal), /"elapsed_ms"|"guessed"|"choice"|"finish_ms"/);
  await assert.rejects(asUser(db, friend, 'select * from public.room_answers'), { code: '42501' });
  await assert.rejects(asUser(db, owner, 'select * from private.room_keys'), { code: '42501' });
  await rpc(db, friend, 'end_room', room.id);
  const results = await rpc(db, friend, 'room_results', room.id);
  assertAnonymousRanking(results.ranking);
  assert.equal(results.me.id, friend);
  assert.equal(results.me.answers[0].choice, null);
  assert.equal(results.questions[0].unanswered_count, 1);
  assert.equal(results.questions[0].accuracy_pct, 50);
  const done = await state(room, friend);
  assert.equal(done.revealed_answers, undefined);
  assert.equal(done.questions[0].unanswered_count, 1);
});

test('exam anônimo: troca de resposta e resultado calculado à mão', async () => {
  const room = await createRoom(db, owner, { pace: 'exam', visibility: 'anonymous' });
  await join(room);
  await deny(owner, 'start_room', 'lote_invalido', room.id, makeQuestions(4));
  await deny(owner, 'start_room', 'lote_invalido', room.id, makeQuestions(61));
  await rpc(db, owner, 'start_room', room.id, makeQuestions(5));
  await deny(owner, 'add_questions', 'fase_invalida', room.id, makeQuestions(1));
  await rpc(db, owner, 'answer_question', room.id, 1, 1, false);
  await rpc(db, owner, 'answer_question', room.id, 1, 0, true);
  for (const [actor, answers] of [[owner, [[2, 1, false], [3, 0, true], [4, 0, false]]],
    [friend, [[1, 0, false], [2, 0, true], [3, 2, false], [4, 0, true], [5, 0, false]]]]) {
    for (const [position, choice, guessed] of answers) {
      await rpc(db, actor, 'answer_question', room.id, position, choice, guessed);
    }
  }
  const beforeResult = await state(room, friend);
  assertNoKey(beforeResult);
  assert.equal(beforeResult.questions.length, 5);
  assert.ok(beforeResult.my_answers.every(({ elapsed_ms }) => elapsed_ms === null));
  assert.deepEqual(beforeResult.members.map(({ id, answered_count }) => [id, answered_count]), [[owner, 4], [friend, 5]]);
  assert.ok(beforeResult.members.every((member) =>
    Object.keys(member).sort().join(',') === 'answered_count,id,name,photo,present,submitted'));
  assert.equal(beforeResult.revealed_answers, undefined);
  await deny(friend, 'end_room', 'somente_anfitriao', room.id);
  await deny(friend, 'room_results', 'resultado_indisponivel', room.id);
  await assert.rejects(asUser(db, friend, 'select * from public.room_questions'), { code: '42501' });
  await assert.rejects(asUser(db, friend, 'select * from public.room_answers'), { code: '42501' });
  await assert.rejects(asUser(db, friend, 'select * from private.room_keys'), { code: '42501' });
  await db.query("update public.rooms set phase_started_at = clock_timestamp() - interval '2 minutes' where id = $1", [room.id]);
  await rpc(db, friend, 'submit_exam', room.id);
  await deny(friend, 'answer_question', 'prova_entregue', room.id, 5, 1, false);
  await db.query(`
    update public.room_members m set submitted_at = r.phase_started_at + interval '45 seconds'
    from public.rooms r where r.id = m.room_id and r.id = $1 and m.user_id = $2
  `, [room.id, friend]);
  await rpc(db, owner, 'submit_exam', room.id);
  const result = await rpc(db, owner, 'room_results', room.id);
  assertAnonymousRanking(result.ranking);
  assert.deepEqual(result.ranking.map(({ id, correct, answered, rank }) => [id, correct, answered, rank]), [
    [friend, 3, 5, 1], [owner, 3, 4, 2],
  ]);
  assert.deepEqual(result.questions.map(({ accuracy_pct }) => accuracy_pct), [100, 50, 50, 100, 0]);
  assert.equal(result.easiest_subject.subject_key, 'math');
  assert.equal(result.easiest_subject.accuracy_pct, 75);
  assert.equal(result.hardest_subject.subject_key, 'law');
  assert.equal(result.hardest_subject.accuracy_pct, 50);
  assert.equal(result.me.average_ms, null);
  assert.ok(result.me.finish_ms >= 120000);
  assert.equal((await rpc(db, friend, 'room_results', room.id)).me.finish_ms, 45000);
  assert.equal(result.me.guesses, 2);
  assert.equal(result.me.correct_guesses, 1);
  assert.equal(result.me.longest_streak, 2);
  assert.equal(result.me.best_subject.subject_key, 'math');
  assert.equal(result.me.weakest_subject.subject_key, 'law');
  assert.equal(result.me.answers[0].choice, 0);
  assert.equal(result.me.answers[4].choice, null);
  const done = await state(room, friend);
  assert.equal(done.phase, 'done');
  assert.equal(done.revealed_answers, undefined);
  assert.equal(done.questions[0].correct_choice, 0);
  assert.equal(done.questions[4].unanswered_count, 1);
  assert.equal(result.questions[4].unanswered_count, 1);
});

test('exam aberto: anfitrião encerra cedo e membro avança após o prazo', async () => {
  const early = await createRoom(db, owner, { pace: 'exam', essay: 'live', essayMinutes: 12 });
  await join(early);
  await rpc(db, owner, 'start_essay', early.id, 'Tema comum');
  const essay = (await state(early, friend)).essay;
  assert.equal(essay.theme, 'Tema comum');
  assert.equal(Date.parse(essay.ends_at) - Date.parse(essay.started_at), 12 * 60 * 1000);
  await rpc(db, owner, 'start_room', early.id, makeQuestions(5));
  await rpc(db, friend, 'answer_question', early.id, 1, 2, true);
  assertNoKey(await state(early));
  await deny(friend, 'end_room', 'somente_anfitriao', early.id);
  await rpc(db, owner, 'end_room', early.id);
  const results = await rpc(db, friend, 'room_results', early.id);
  assert.equal(results.ended_by, owner);
  assert.ok(results.ranking.every(({ finish_ms, average_ms }) => Number.isInteger(finish_ms) && average_ms === null));
  assert.equal(results.ranking[0].finish_ms, results.ranking[1].finish_ms);
  assert.deepEqual((await state(early)).revealed_answers.filter(({ position }) => position === 1), [
    { user_id: owner, name: 'Dono', position: 1, choice: null },
    { user_id: friend, name: 'Amigo', position: 1, choice: 2 },
  ]);

  const timed = await createRoom(db, owner, { pace: 'exam' });
  await join(timed);
  await rpc(db, owner, 'start_room', timed.id, makeQuestions(5));
  const { version } = await state(timed);
  await expired(timed);
  await deny(friend, 'answer_question', 'prazo_encerrado', timed.id, 1, 0, false);
  await deny(friend, 'submit_exam', 'prazo_encerrado', timed.id);
  const result = await rpc(db, friend, 'advance_room', timed.id, version);
  assert.deepEqual(await rpc(db, friend, 'advance_room', timed.id, version), result);
  assert.equal((await state(timed)).phase, 'done');
});

test('saída e ausência transferem para o presente mais antigo nos três ritmos', async () => {
  for (const pace of ['timed', 'host', 'exam']) {
    const leaving = await createRoom(db, owner, { pace });
    await join(leaving);
    await join(leaving, stranger);
    await rpc(db, owner, 'start_room', leaving.id, makeQuestions(5));
    await db.query(
      "update public.room_members set joined_at = joined_at - interval '1 second' where room_id = $1 and user_id = $2",
      [leaving.id, friend],
    );
    await rpc(db, owner, 'leave_room', leaving.id);
    assert.equal((await state(leaving, stranger)).host, friend);
    await deny(owner, 'room_state', 'sala_indisponivel', leaving.id);
    await rpc(db, friend, 'end_room', leaving.id);

    const absent = await createRoom(db, owner, { pace });
    await join(absent);
    await join(absent, stranger);
    await rpc(db, owner, 'start_room', absent.id, makeQuestions(5));
    await db.query(`
      update public.room_members set last_seen_at = clock_timestamp() -
        case when user_id = $2 then interval '121 seconds' else interval '31 seconds' end
      where room_id = $1 and user_id in ($2, $3)
    `, [absent.id, owner, friend]);
    await rpc(db, stranger, 'heartbeat', absent.id);
    const current = await state(absent, stranger);
    assert.equal(current.host, stranger);
    assert.equal(current.members.find(({ id }) => id === friend).present, false);
    await rpc(db, stranger, 'end_room', absent.id);
  }
});

test('limites de salas, membros, entradas, lote e retenção', async () => {
  for (const options of [
    { pace: 'timed', seconds: null }, { pace: 'timed', seconds: 45 },
    { pace: 'host', seconds: 30 }, { pace: 'exam', seconds: 30 }, { pace: 'host', minutes: 10 },
  ]) {
    await assert.rejects(createRoom(db, owner, options), { message: 'sala_invalida' });
  }
  const rooms = [];
  for (let i = 0; i < 5; i += 1) rooms.push(await createRoom(db));
  await assert.rejects(createRoom(db), { message: 'limite_salas' });
  const [full, batch] = rooms;
  await join(full);
  await db.query(`
    with inserted as (
      insert into auth.users select gen_random_uuid(), '{}'::jsonb from generate_series(1, 8) returning id
    )
    insert into public.room_members(room_id, user_id, joined_at, last_seen_at)
    select $1, id, now(), now() from inserted
  `, [full.id]);
  assert.deepEqual(await rpc(db, stranger, 'join_room', full.code), { message: 'sala_cheia' });
  await rpc(db, friend, 'leave_room', full.id);
  await join(full, stranger);
  await db.query("delete from private.social_limits where user_id = $1 and action = 'room_code'", [stranger]);
  for (let i = 0; i < 20; i += 1) {
    assert.deepEqual(await rpc(db, stranger, 'join_room', ''), { message: 'sala_indisponivel' });
  }
  assert.deepEqual(await rpc(db, stranger, 'join_room', full.code), { message: 'limite_tentativas' });
  await deny(owner, 'start_room', 'lote_invalido', batch.id, [{ ...makeQuestions(1)[0], text: 'x'.repeat(400000) }]);
  await deny(owner, 'start_room', 'questao_invalida', batch.id, [{ ...makeQuestions(1)[0], correct_choice: 100 }]);
  await rpc(db, owner, 'start_room', batch.id, makeQuestions(60));
  for (const offset of [60, 120]) await rpc(db, owner, 'add_questions', batch.id, makeQuestions(60, offset));
  await rpc(db, owner, 'add_questions', batch.id, makeQuestions(20, 180));
  await deny(owner, 'add_questions', 'limite_questoes', batch.id, makeQuestions(1, 200));
  const manual = await state(batch);
  await rpc(db, owner, 'advance_room', batch.id, manual.version);
  const reveal = await state(batch);
  assert.equal(reveal.phase, 'reveal');
  assert.equal(reveal.deadline, null);
  await rpc(db, owner, 'advance_room', batch.id, reveal.version);
  assert.equal((await state(batch)).position, 2);
  await rpc(db, owner, 'end_room', batch.id);
  for (const room of rooms.filter((item) => item !== batch)) await rpc(db, owner, 'close_room', room.id);
  await db.query("update public.rooms set ended_at = now() - interval '8 days' where id = $1", [batch.id]);
  await deny(owner, 'room_state', 'sala_indisponivel', batch.id);
  await deny(owner, 'room_results', 'sala_indisponivel', batch.id);
  assert.ok(!(await rpc(db, owner, 'my_rooms')).some(({ id }) => id === batch.id));
  await db.exec('select private.purge_old_rooms()');
  for (const table of ['public.rooms', 'public.room_questions', 'private.room_keys']) {
    const column = table === 'public.rooms' ? 'id' : 'room_id';
    assert.equal((await db.query(`select * from ${table} where ${column} = $1`, [batch.id])).rows.length, 0);
  }
});

test('redação antecipada e exclusão da própria conta em cascata', async () => {
  const room = await createRoom(db, owner, {
    essay: 'early', essayMinutes: 10, essayDeadline: new Date(Date.now() + 60 * 60 * 1000).toISOString(),
  });
  await join(room);
  await rpc(db, owner, 'start_essay', room.id, 'Política pública');
  assert.equal((await state(room, friend)).essay.theme, 'Política pública');
  await rpc(db, owner, 'share_material', material, 'PDF', '1234567890', 321, [friend]);
  await rpc(db, owner, 'start_room', room.id, makeQuestions(2));
  await rpc(db, friend, 'answer_question', room.id, 1, 1, false);
  assert.deepEqual(await rpc(db, owner, 'delete_account'), { ok: true });
  await deny(owner, 'my_friend_code', 'sessao_invalida');
  for (const [table, column, id] of [
    ['auth.users', 'id', owner], ['public.profiles', 'id', owner], ['public.friend_codes', 'user_id', owner],
    ['public.materials', 'id', material], ['public.material_shares', 'material_id', material],
    ['public.rooms', 'created_by', owner], ['public.rooms', 'host', owner],
    ['public.room_members', 'user_id', owner], ['public.room_answers', 'user_id', owner],
    ['private.social_limits', 'user_id', owner],
  ]) {
    assert.deepEqual((await db.query(`select 1 from ${table} where ${column} = $1`, [id])).rows, []);
  }
  assert.deepEqual(await rpc(db, friend, 'list_friends'), []);
  assert.deepEqual(await rpc(db, friend, 'shared_with_me'), []);
  // A sala segue para quem ficou, com outro anfitrião.
  assert.equal((await state(room, friend)).host, friend);
  assert.deepEqual((await state(room, friend)).my_answers.map(({ choice }) => choice), [1]);
  assert.match((await rpc(db, friend, 'my_friend_code')).code, /^[2-9A-HJ-NP-Z]{8}$/);
});
