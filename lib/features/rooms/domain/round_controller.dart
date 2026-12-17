import 'dart:async';
import 'dart:math';

import '../../friends/domain/social.dart';

abstract interface class RoundBank {
  String get id;
  Json get plan;
  void remember(Json values);
  Future<int> record(List<Json> questions, List<Json> answers);
  Future<List<Json>> batch(int size);
  Future<void> reserve(List<Json> batch);
  Future<void> release(List<Json> batch);
}

class RoundController {
  void Function()? onChanged;
  void notifyListeners() => onChanged?.call();
  RoundController(this.api, this.bank, this.clock);
  final Social api;
  final RoundBank bank;
  final DateTime Function() clock;
  Json? state, result;
  String? error, warning;
  bool busy = false,
      offline = false,
      closed = false,
      _reading = false,
      _again = false;
  int? _saved;
  int _ticks = 0;
  DateTime? _at, _server;
  Timer? _timer;
  StreamSubscription<int>? _subscription;
  String get id => bank.id;
  bool get host => state?['host'] == api.user;
  bool get hostPaced => state?['pace'] == 'host';
  bool get exam => state?['pace'] == 'exam';
  bool get fixed => bank.plan['draw'] is List;
  final pending = <int, Json>{};
  bool _sending = false, _restored = false;
  void _rememberDuration(Json data) {
    if (bank.plan['minutes'] != null) return;
    final start = DateTime.tryParse(data['phase_started_at'] ?? '');
    final end = DateTime.tryParse(data['deadline'] ?? '');
    if (start != null && end != null && end.isAfter(start)) {
      bank.remember({'minutes': end.difference(start).inMinutes});
    }
  }

  void persist() => bank.remember({'pending': pending.values.toList()});
  void queue(int position, int choice, bool guessed) {
    if (closed ||
        !exam ||
        submitted ||
        state?['phase'] != 'exam' ||
        left == 0 ||
        busy) {
      return;
    }
    pending[position] = {
      'position': position,
      'choice': choice,
      'guessed': guessed,
    };
    persist();
    notifyListeners();
    unawaited(flush());
  }

  // Uma escrita por vez. Uma troca mais nova prevalece mesmo se a anterior falhar.
  Future<void> flush() async {
    if (_sending ||
        closed ||
        pending.isEmpty ||
        offline ||
        submitted ||
        state?['phase'] != 'exam') {
      return;
    }
    _sending = true;
    try {
      while (!closed &&
          pending.isNotEmpty &&
          !submitted &&
          state?['phase'] == 'exam' &&
          left != 0) {
        final item = pending.entries.first;
        await rpc('answer_question', item.value);
        if (closed) return;
        await refresh();
        if (closed) return;
        if (offline || _reading) return;
        if (pending[item.key] == item.value) {
          if (!answers.any(
            (a) =>
                a['position'] == item.key &&
                a['choice'] == item.value['choice'] &&
                a['guessed'] == item.value['guessed'],
          )) {
            return;
          }
          pending.remove(item.key);
          persist();
        }
      }
    } on SocialError catch (e) {
      fail(e);
    } finally {
      _sending = false;
      if (!closed) notifyListeners();
    }
  }

  bool get needsPlan {
    if (!host ||
        state?['phase'] == 'done' ||
        exam && state?['phase'] != 'lobby') {
      return false;
    }
    final plan = bank.plan;
    return plan['subjects'] is! List ||
        exam && plan['count'] is! int ||
        _exhausted;
  }

  Future<void> configure(List<String> subjects, {int? count}) async {
    if (closed ||
        !needsPlan ||
        exam && (count == null || count < 5 || count > 60)) {
      return;
    }
    bank.remember({
      'subjects': subjects,
      'draw': null,
      'selection': null,
      'distribution': null,
      if (exam) 'count': count,
      'used': {
        ...?bank.plan['used'] as List?,
        for (final q in questions) q['id'],
      }.toList(),
    });
    _exhausted = false;
    error = null;
    notifyListeners();
    await refresh();
  }

  bool get open => state?['visibility'] == 'open';
  List<Json> get people => rows(state?['members']);
  List<Json> get answers => rows(state?['my_answers']);
  List<Json> get questions => rows(state?['questions']);
  bool get submitted =>
      people.any((p) => p['id'] == api.user && p['submitted'] == true);
  DateTime get now =>
      _server == null ? clock() : _server!.add(clock().difference(_at!));
  int? get left {
    if (state?['phase'] == 'reveal' && state?['queued_questions'] == 0) {
      return null;
    }
    final deadline = state?['deadline'];
    if (deadline == null) return null;
    return max(
      0,
      (DateTime.parse(deadline).difference(now).inMilliseconds / 1000).ceil(),
    );
  }

  void start() {
    _subscription = api.server.watch(id).listen((version) {
      if (version > (state?['version'] ?? -1)) unawaited(refresh());
    }, onError: (Object _) => unawaited(refresh()));
    _timer = Timer.periodic(
      const Duration(seconds: 1),
      (_) => unawaited(tick()),
    );
    unawaited(refresh(heartbeat: true));
  }

  Future<void> tick() async {
    if (closed || result != null) return;
    _ticks++;
    if (_ticks % 5 == 0 || (!offline && left == 0)) {
      await refresh(heartbeat: _ticks % 15 == 0);
    } else if (left != null) {
      notifyListeners();
    }
  }

  void dispose() {
    closed = true;
    _timer?.cancel();
    _subscription?.cancel();
    onChanged = null;
  }

  Future<Json> rpc(String name, [Json args = const {}]) =>
      api.send(name, {'room': id, ...args});
  void fail(SocialError e) {
    offline = e.message == Social.offline;
    error = e.message;
  }

  Future<bool> act(String name, [Json args = const {}]) async {
    if (closed ||
        busy ||
        offline ||
        pending.isNotEmpty &&
            ['end_room', 'submit_exam', 'leave_room'].contains(name)) {
      return false;
    }
    busy = true;
    error = null;
    notifyListeners();
    try {
      await rpc(name, args);
      if (name != 'leave_room' && name != 'close_room') await refresh();
      return true;
    } on SocialError catch (e) {
      fail(e);
      return false;
    } finally {
      busy = false;
      if (!closed) notifyListeners();
    }
  }

  Future<void> refresh({bool heartbeat = false}) async {
    if (closed || result != null) return;
    if (_reading) {
      _again = true;
      return;
    }
    _reading = true;
    try {
      final data = await rpc('room_state');
      if (closed) return;
      if (offline || state == null) error = null;
      offline = false;
      state = data;
      _at = clock();
      _server = DateTime.parse(data['server_now']);
      final phase = data['phase'];
      if (exam && phase == 'exam' && !_restored) _rememberDuration(data);
      if (exam && phase != 'lobby' && !_restored) {
        _restored = true;
        for (final item in rows(bank.plan['pending'])) {
          pending[item['position']] = item;
        }
      }
      if (exam && !_sending && pending.isNotEmpty) {
        final before = pending.length;
        for (final a in answers) {
          final item = pending[a['position']];
          if (item != null &&
              a['choice'] == item['choice'] &&
              a['guessed'] == item['guessed']) {
            pending.remove(a['position']);
          }
        }
        if (before != pending.length) persist();
      }
      if ((phase == 'done' || submitted) && pending.isNotEmpty) {
        pending.clear();
        persist();
      }
      if (phase == 'done') {
        final report = await rpc('room_results');
        if (closed) return;
        result = report;
        _timer?.cancel();
        if (report['me'] case final Json me) {
          await save(rows(report['questions']), rows(me['answers']));
        }
        return;
      }
      notifyListeners();
      if (heartbeat) await rpc('heartbeat');
      if (!closed && exam && pending.isNotEmpty && !_sending && left != 0) {
        // A leitura em curso precisa terminar antes de verificar o envio.
        scheduleMicrotask(flush);
      }
      if (closed) return;
      if (!exam &&
          (!hostPaced || phase == 'reveal') &&
          _saved != data['position'] &&
          answers.any((a) => a['position'] == data['position'])) {
        await save(questions, answers);
        _saved = data['position'];
      }
      if (closed || busy || phase == 'lobby') return;
      final remaining = data['queued_questions'] as int? ?? 0;
      final total = (data['position'] as int? ?? 0) + remaining;
      if (host &&
          !exam &&
          !fixed &&
          !needsPlan &&
          remaining <= 3 &&
          total < 200) {
        await supply(min(12, 200 - total), total: total);
        if (_again) return;
      }
      if (left == 0 && data['pace'] != 'host' && !closed) {
        final response = await rpc('advance_room', {
          'expected_version': data['version'],
        });
        if (response['version'] != data['version']) _again = true;
      }
    } on SocialError catch (e) {
      fail(e);
    } finally {
      _reading = false;
      if (!closed) {
        notifyListeners();
        if (_again) {
          _again = false;
          await refresh();
        }
      }
    }
  }

  bool _exhausted = false;
  Future<void> supply(int size, {int? total}) async {
    if (busy || closed || offline || !host || needsPlan) return;
    busy = true;
    notifyListeners();
    List<Json>? reserved;
    try {
      final list = await bank.batch(size);
      if (closed) return;
      if (list.isEmpty || (exam || fixed) && list.length < size) {
        _exhausted = true;
        throw SocialError(
          'Há ${list.length} questões disponíveis. Selecione mais matérias ou reduza a quantidade.',
        );
      }
      await bank.reserve(list);
      if (closed) {
        await bank.release(list);
        return;
      }
      reserved = list;
      await rpc(total == null ? 'start_room' : 'add_questions', {
        'questions': list,
      });
      error = null;
      unawaited(refresh());
    } on SocialError catch (e) {
      if (e.rejected && reserved != null) await bank.release(reserved);
      fail(e);
    } finally {
      busy = false;
      if (!closed) notifyListeners();
    }
  }

  Future<void> save(List<Json> questions, List<Json> answers) async {
    try {
      final count = await bank.record(questions, answers);
      warning = count == 0
          ? null
          : '$count respostas não puderam ser registradas neste aparelho.';
    } on SocialError catch (e) {
      warning = e.message;
    }
  }

  Future<bool> answer(int position, int choice, bool guessed) => act(
    'answer_question',
    {'position': position, 'choice': choice, 'guessed': guessed},
  );
  Future<bool> advance(int version) =>
      act('advance_room', {'expected_version': version});
}
