import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../app/theme/appearance.dart';
import '../../../core/actions/actions.dart';
import '../../planner/domain/study_activity.dart';
import '../../planner/domain/plan_controller.dart';
import 'catalog.dart';

class Session extends ChangeNotifier {
  Session(this.registry, this.now, this.random, this.onFailure);
  final ActionRegistry registry;
  late final planner = PlanController(registry, notifyListeners);
  @override
  void dispose() {
    planner.dispose();
    super.dispose();
  }

  final DateTime Function() now;
  final Random random;
  final VoidCallback onFailure;
  Appearance appearance = const Appearance();
  Map<String, dynamic> _data = {};
  Uint8List? avatar;
  String get name => _data['name'] ?? 'Estudante';

  /// O usuário já escolheu um nome neste aparelho.
  bool get hasOwnName => _data['name'] != null;
  int count(String key) => _data[key] ?? 0;
  String text(String key) => _data[key] ?? '';
  void restore(String? theme, String? study, String? image) {
    appearance = Appearance.decode(theme);
    _data = study == null ? {} : jsonDecode(study);
    avatar = image == null || image == 'none' ? null : base64Decode(image);
  }

  Future<void> _queue = Future.value();
  void _write(String key, String data) {
    _queue = _queue.then((_) async {
      if (await registry.run('$key.select', data) is ActionFailure) onFailure();
    });
    notifyListeners();
  }

  Future<void> get saved => _queue;
  void update(Map<String, dynamic> patch) {
    _data.addAll(patch);
    _write('study', jsonEncode(_data));
  }

  void style(Appearance next) {
    appearance = next;
    _write('appearance', next.encode());
  }

  void profile(String value, Uint8List? image) {
    if (!identical(avatar, image)) {
      avatar = image;
      _write('avatar', image == null ? 'none' : base64Encode(image));
    }
    update({'name': value.trim().isEmpty ? name : value.trim()});
  }

  List<StudySession> get recentActivity => [
    for (final item in _data['activityV1'] ?? const [])
      StudySession(
        id: item['id'],
        activity: StudyActivity.values.byName(item['kind']),
        startedAt: DateTime.parse(item['at']),
        subjectKey: item['subject'],
        topic: item['topic'],
        durationSeconds: item['seconds'],
        attempted: item['hit'] == null ? 0 : 1,
        successful: item['hit'] == true ? 1 : 0,
      ),
  ];

  // Janela local para sugestões. Os totais históricos continuam separados.
  List<Object> _appendActivity(
    StudyActivity kind,
    DateTime at,
    String subject, {
    String? topic,
    bool? hit,
    int? seconds,
  }) {
    final local = now().toLocal();
    final cutoff = DateTime(
      local.year,
      local.month,
      local.day - 27,
    ).toIso8601String();
    final items = <Object>[
      for (final item in _data['activityV1'] ?? const [])
        if ((item['at'] as String).compareTo(cutoff) >= 0) item,
      {
        'id': const Uuid().v4(),
        'kind': kind.name,
        'at': at.toLocal().toIso8601String(),
        'subject': subject,
        'topic': ?topic,
        'hit': ?hit,
        'seconds': ?seconds,
      },
    ];
    return items.length <= 4000 ? items : items.sublist(items.length - 4000);
  }

  void card(
    bool remembered, {
    required String subject,
    required String topic,
  }) => update({
    'cards': count('cards') + 1,
    'remembered': count('remembered') + (remembered ? 1 : 0),
    'activityV1': _appendActivity(
      StudyActivity.flashcards,
      now(),
      subject,
      topic: topic,
      hit: remembered,
    ),
  });

  /// Minutos de estudo cronometrado hoje.
  int get minutesToday {
    final today = now().toLocal();
    return recentActivity
            .where(
              (a) =>
                  a.activity == StudyActivity.freeStudy &&
                  _sameDay(a.startedAt, today),
            )
            .fold<int>(0, (sum, a) => sum + (a.durationSeconds ?? 0)) ~/
        60;
  }

  /// Tempo cronometrado desde o começo, por matéria.
  Map<String, int> get studyTotals => {
    for (final MapEntry(:key, :value) in _data.entries)
      if (key.startsWith('free.') && value is int && value > 0)
        key.substring(5): value,
  };
  final rooms = <Room>[];
  void change(VoidCallback act) {
    act();
    notifyListeners();
  }

  DateTime? freeStart;
  DateTime? _firstStart;
  void resumeFree() {
    freeStart ??= now();
    if (freeSeconds == 0) _firstStart = freeStart;
  }

  int freeSeconds = 0;
  String freeSubject = 'pt';
  int get elapsed =>
      freeSeconds +
      (freeStart == null ? 0 : now().difference(freeStart!).inSeconds);
  void pauseFree() {
    freeSeconds = elapsed;
    freeStart = null;
  }

  void finishFree() {
    pauseFree();
    if (freeSeconds <= 0) return;
    update({
      'free.$freeSubject': count('free.$freeSubject') + freeSeconds,
      'activityV1': _appendActivity(
        StudyActivity.freeStudy,
        _firstStart ?? now(),
        freeSubject,
        seconds: freeSeconds,
      ),
    });
    _firstStart = null;
    freeSeconds = 0;
  }

  Essay? solo;
  Essay startEssay(Room? room) {
    if (room == null) {
      return solo ??= Essay(random.nextInt(entries('TEMAS').length), 60);
    }
    if (room.essay != null) return room.essay!;
    final e = Essay(random.nextInt(entries('TEMAS').length), room.minutes);
    e.start(now(), room.deadline);
    change(() {
      room.essay = e;
      room.active = true;
    });
    return e;
  }
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

class Essay {
  Essay(this.topic, this.minutes);
  final int topic, minutes;
  DateTime? end, limit;
  Uint8List? image;
  bool saved = false, shared = false;
  void start(DateTime now, [DateTime? deadline]) {
    if (end != null) return;
    DateTime cap(DateTime t) =>
        deadline != null && deadline.isBefore(t) ? deadline : t;
    end = cap(now.add(Duration(minutes: minutes)));
    limit = cap(end!.add(const Duration(minutes: 5)));
  }

  bool expired(DateTime now) => limit != null && !now.isBefore(limit!);
}

class Room {
  Room(
    this.name,
    this.start, {
    required this.code,
    this.mode = 0,
    this.minutes = 60,
    this.seconds = 0,
    this.anonymous = true,
    this.deadline,
    this.active = false,
    this.online = false,
  });
  final String name, code;
  final DateTime start;
  final DateTime? deadline;
  final int mode, minutes, seconds;
  final bool anonymous, online;
  bool active;
  Essay? essay;

  /// Rodada sorteada do banco na primeira entrada.
  List<Map<String, dynamic>> questions = const [];
  int index = 0, score = 0;
  String? selected;
  bool locked = false;
  DateTime? next;
  bool get done => questions.isNotEmpty && index >= questions.length;
  void begin(DateTime now) {
    active = true;
    next ??= now.add(Duration(seconds: seconds));
  }

  void confirm(DateTime now) {
    advanceClock(now);
    if (locked || selected == null || index >= questions.length) return;
    locked = true;
    if (selected == questions[index]['answer']) score++;
  }

  void advance() {
    if (index >= questions.length) return;
    index++;
    selected = null;
    locked = false;
    next = next?.add(Duration(seconds: seconds));
    if (done && mode == 0) active = false;
  }

  void advanceClock(DateTime now) {
    while (seconds > 0 &&
        index < questions.length &&
        next != null &&
        !now.isBefore(next!)) {
      advance();
    }
  }
}
