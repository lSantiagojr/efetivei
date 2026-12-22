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
  Session(
    this.registry,
    this.now,
    this.random,
    this.onFailure, {
    this.essayProfile = _localProfile,
  });
  static String _localProfile() => 'local';
  final String Function() essayProfile;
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

  int completedTrailSessions(DateTime day, String blockKey) {
    if (_data['trailDay'] != day.toIso8601String()) return 0;
    return (_data['trailProgress'] as Map<String, dynamic>?)?[blockKey]
            as int? ??
        0;
  }

  void recordTrailSession(DateTime day, String blockKey, int index) {
    if (completedTrailSessions(day, blockKey) != index) return;
    update({
      'trailDay': day.toIso8601String(),
      'trailProgress': {
        if (_data['trailDay'] == day.toIso8601String())
          ..._data['trailProgress'] as Map<String, dynamic>,
        blockKey: index + 1,
      },
    });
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
    final startOfDay = DateTime(today.year, today.month, today.day);
    final endOfDay = DateTime(today.year, today.month, today.day + 1);
    var seconds = 0;
    for (final activity in recentActivity) {
      if (activity.activity != StudyActivity.freeStudy) continue;
      final start = activity.startedAt;
      final end = start.add(Duration(seconds: activity.durationSeconds ?? 0));
      final from = start.isBefore(startOfDay) ? startOfDay : start;
      final until = end.isAfter(endOfDay) ? endOfDay : end;
      seconds += max(0, until.difference(from).inSeconds);
    }
    return seconds ~/ 60;
  }

  /// Tempo cronometrado desde o começo, por matéria.
  Map<String, int> get studyTotals => {
    for (final MapEntry(:key, :value) in _data.entries)
      if (key.startsWith('free.') && value is int && value > 0)
        key.substring(5): value,
  };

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
  Essay startEssay() =>
      solo ??= Essay(random.nextInt(entries('TEMAS').length), 60);
}

class Essay {
  Essay(this.topic, this.minutes);
  final int topic, minutes;
  DateTime? end, limit;
  Uint8List? image;
  bool saved = false;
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
  Room({required this.minutes, this.deadline, this.id = '', this.profile});
  final String id;
  final String? profile;
  final int minutes;
  final DateTime? deadline;
  Essay? essay;
}
