import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../../app/theme/appearance.dart';
import '../../../core/actions/actions.dart';
import 'catalog.dart';

class Session extends ChangeNotifier {
  Session(this.registry, this.now, this.random, this.onFailure);
  final ActionRegistry registry;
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
  List<int> ids(String key) => List<int>.from(
    _data[key] ??
        (key == 'errors'
            ? [3]
            : key == 'favorites'
            ? [2]
            : []),
  );
  void restore(String? theme, String? study, String? image) {
    appearance = Appearance.decode(theme);
    if (study != null) _data = jsonDecode(study);
    if (image != null && image != 'none') avatar = base64Decode(image);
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

  void favorite(int id) {
    final list = ids('favorites');
    if (!list.remove(id)) list.add(id);
    update({'favorites': list});
  }

  void answer(int id, bool right, {int? step}) {
    final errors = ids('errors');
    if (right) {
      errors.remove(id);
    } else if (!errors.contains(id)) {
      errors.add(id);
    }
    update({
      'errors': errors,
      'answers': count('answers') + 1,
      'correct': count('correct') + (right ? 1 : 0),
      'step': ?step,
      if (step == 10) 'trainingDone': 1,
    });
  }

  void card(bool remembered) => update({
    'cards': count('cards') + 1,
    'remembered': count('remembered') + (remembered ? 1 : 0),
  });
  int get studied =>
      10 +
      (count('trainingDone') == 1 ? 20 : max<int>(5, count('step') * 2)) +
      (count('cards') >= entries('FLASH').length ? 15 : 0);
  final rooms = <Room>[];
  final materials = <MaterialFile>[
    MaterialFile('Crase sem decoreba', cloud: true),
    MaterialFile('Direitos fundamentais'),
  ];
  final friends = entries('FRIENDS').map((e) => e['n'] as String).toList();
  final invited = <String>{};
  void change(VoidCallback act) {
    act();
    notifyListeners();
  }

  void seed() {
    rooms.addAll([
      Room(
        'Turma do TJ',
        now(),
        code: 'TURMA6',
        active: true,
        anonymous: false,
      ),
      Room(
        'Constitucional de sábado',
        now().add(const Duration(hours: 2)),
        code: 'TJSP26',
        mode: 1,
      ),
    ]);
  }

  Room workshop() {
    if (!rooms.any((r) => r.code == 'OFIC10')) {
      change(
        () => rooms.add(
          Room(
            'Oficina da turma',
            now().add(const Duration(hours: 3)),
            mode: 2,
            code: 'OFIC10',
            deadline: now().add(const Duration(hours: 2)),
          ),
        ),
      );
    }
    return rooms.firstWhere((r) => r.code == 'OFIC10');
  }

  DateTime? freeStart;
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
    update({'free.$freeSubject': count('free.$freeSubject') + freeSeconds});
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

class MaterialFile {
  MaterialFile(this.title, {this.cloud = false, this.path});
  final String title;
  final String? path;
  bool cloud;
  final readers = <String>{};
}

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
    this.members = const ['Lucas Prado', 'Bia Fontes'],
  });
  final String name, code;
  final DateTime start;
  final DateTime? deadline;
  final int mode, minutes, seconds;
  final bool anonymous;
  final List<String> members;
  bool active;
  Essay? essay;
  int index = 0, score = 0;
  int? selected;
  bool locked = false;
  DateTime? next;
  bool get done => index >= entries('QUESTIONS').length;
  void begin(DateTime now) {
    active = true;
    next ??= now.add(Duration(seconds: seconds));
  }

  void confirm(DateTime now) {
    advanceClock(now);
    if (locked || selected == null || done) return;
    locked = true;
    if (selected == entries('QUESTIONS')[index]['ok']) score++;
  }

  void advance() {
    if (done) return;
    index++;
    selected = null;
    locked = false;
    next = next?.add(Duration(seconds: seconds));
    if (done && mode == 0) active = false;
  }

  void advanceClock(DateTime now) {
    while (seconds > 0 && !done && next != null && !now.isBefore(next!)) {
      advance();
    }
  }
}
