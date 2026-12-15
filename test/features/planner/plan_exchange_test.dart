import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:efetivei/features/goal/domain/goal.dart';
import 'package:efetivei/features/planner/domain/import_week.dart';
import 'package:efetivei/features/planner/domain/plan_edits.dart';
import 'package:efetivei/features/planner/domain/plan_exchange.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/planner/domain/study_calendar.dart';
import 'package:efetivei/features/planner/domain/study_profile.dart';

const _names = {'mat': 'Matemática', 'port': 'Língua Portuguesa'};

// Quarta-feira: começo da janela no meio da semana.
final _wed = DateTime.utc(2026, 12, 16);

SavedPlan _plan({
  List<StudyCalendarBlock> blocks = const [],
  List<int> dailyMinutes = const [60, 60, 60, 60, 60, 60, 60],
  Map<int, List<String>> fixedWeekdays = const {},
  StudyStrategy strategy = const StudyStrategy(),
}) => SavedPlan(
  goalId: 'goal-secret-id',
  routine: (
    profile: StudyProfile(dailyMinutes: dailyMinutes, strategy: strategy),
    fixedWeekdays: fixedWeekdays,
    reviewOnly: false,
  ),
  startDate: _wed,
  blocks: blocks,
  nextCursor: 4,
);

StudyCalendarBlock _block(
  DateTime date,
  int startMinute, {
  int minutes = 30,
  String subjectKey = 'mat',
  StudyActivity activity = StudyActivity.questions,
  String? topic,
  String? contentId,
  CalendarBlockState state = CalendarBlockState.planned,
}) => StudyCalendarBlock(
  date: date,
  startMinute: startMinute,
  minutes: minutes,
  subjectKey: subjectKey,
  activity: activity,
  topic: topic,
  contentId: contentId,
  state: state,
);

/// JSON válido de template. Cada teste altera uma cópia nova.
Map<String, Object?> _json({
  List<Object?>? blocks,
  Map<String, Object?>? fixed,
}) => {
  'version': 1,
  'schedule': 'cycle',
  'focus': 'adaptive',
  'interleave': false,
  'spacedReview': true,
  'dailyMinutes': [60, 60, 60, 60, 60, 60, 60],
  'fixedWeekdays': fixed ?? <String, Object?>{},
  'blocks': blocks ?? [_jb()],
};

Map<String, Object?> _jb({
  Object? day = 3,
  Object? startMinute = 0,
  Object? minutes = 30,
  Object? subject = 'Matemática',
  Object? activity = 'questions',
  Object? topic,
}) => {
  'day': day,
  'startMinute': startMinute,
  'minutes': minutes,
  'subject': subject,
  'activity': activity,
  'topic': topic,
};

void _expectRejects(String text) =>
    expect(() => decodeTemplate(text), throwsFormatException);

void main() {
  test('blocos da prova toda exportam como "Prova toda" e voltam', () {
    final text = encodeTemplate(
      _plan(
        blocks: [
          _block(
            _wed,
            0,
            subjectKey: wholeExamKey,
            activity: StudyActivity.review,
          ),
          _block(
            DateTime.utc(2026, 12, 18),
            0,
            minutes: 55,
            subjectKey: wholeExamKey,
            activity: StudyActivity.essay,
            topic: 'Tema',
          ),
        ],
      ),
      _names,
    );
    expect(text, contains(wholeExamLabel));
    final imported = importWeek(
      template: decodeTemplate(text),
      goal: const Goal(
        id: 'g',
        exam: 'Teste',
        essay: true,
        levels: {'mat': SubjectLevel.medium},
      ),
      names: const {'mat': 'Matemática'},
      inventory: {
        'mat': StudyInventory(
          topics: const {
            StudyActivity.essay: ['Tema'],
          },
        ),
      },
      now: _wed,
    );
    expect(imported.plan.blocks.map((b) => b.subjectKey), [
      wholeExamKey,
      wholeExamKey,
    ]);
  });

  group('encodeTemplate', () {
    test('round-trips a mid-week plan with accents and hides private data', () {
      final plan = _plan(
        blocks: [
          _block(
            _wed,
            0,
            subjectKey: 'port',
            activity: StudyActivity.theory,
            topic: 'Crase e acentuação',
            contentId: 'conteudo-secreto',
            state: CalendarBlockState.completed,
          ),
          _block(_wed, 30, topic: 'Funções afins'),
          _block(
            DateTime.utc(2026, 12, 18),
            10,
            minutes: 45,
            activity: StudyActivity.essay,
          ),
          _block(
            DateTime.utc(2026, 12, 22),
            0,
            minutes: 60,
            subjectKey: 'port',
            activity: StudyActivity.flashcards,
            topic: 'Ação e reação?',
          ),
        ],
      );

      final text = encodeTemplate(plan, _names);
      final decoded = decodeTemplate(text);

      expect(decoded.toJson(), equals(jsonDecode(text)));
      expect(decoded.blocks[1].subject, 'Língua Portuguesa');
      expect(decoded.blocks[2].topic, 'Funções afins');

      for (final forbidden in [
        'goal-secret-id',
        'conteudo-secreto',
        'completed',
        'contentId',
        'state',
        'startDate',
        'nextCursor',
        'reviewOnly',
        '2026',
      ]) {
        expect(text, isNot(contains(forbidden)), reason: forbidden);
      }
    });

    test('exact JSON with weekday numbers and subject labels only', () {
      final plan = _plan(
        blocks: [
          _block(_wed, 0, topic: 'Equações'),
          _block(DateTime.utc(2026, 12, 22), 30, subjectKey: 'port'),
        ],
      );

      final json = jsonDecode(encodeTemplate(plan, _names));

      expect(json, {
        'version': 1,
        'schedule': 'cycle',
        'focus': 'adaptive',
        'interleave': false,
        'spacedReview': true,
        'dailyMinutes': [60, 60, 60, 60, 60, 60, 60],
        'fixedWeekdays': <String, Object?>{},
        'blocks': [
          {
            'day': 2,
            'startMinute': 30,
            'minutes': 30,
            'subject': 'Língua Portuguesa',
            'activity': 'questions',
            'topic': null,
          },
          {
            'day': 3,
            'startMinute': 0,
            'minutes': 30,
            'subject': 'Matemática',
            'activity': 'questions',
            'topic': 'Equações',
          },
        ],
      });
    });

    test('maps strategy enums by name and fixed weekdays to string keys', () {
      final plan = _plan(
        strategy: const StudyStrategy(
          schedule: ScheduleMode.fixed,
          focus: StudyFocus.finalReview,
          interleave: true,
          spacedReview: false,
        ),
        fixedWeekdays: {
          1: ['mat'],
          7: ['port'],
        },
      );

      final json = jsonDecode(encodeTemplate(plan, _names)) as Map;

      expect(json['schedule'], 'fixed');
      expect(json['focus'], 'finalReview');
      expect(json['interleave'], true);
      expect(json['spacedReview'], false);
      expect(json['fixedWeekdays'], {
        '1': ['Matemática'],
        '7': ['Língua Portuguesa'],
      });
      expect(json.keys.toSet(), {
        'version',
        'schedule',
        'focus',
        'interleave',
        'spacedReview',
        'dailyMinutes',
        'fixedWeekdays',
        'blocks',
      });
    });

    test('block objects contain only the six template fields', () {
      final plan = _plan(
        blocks: [
          _block(
            _wed,
            0,
            contentId: 'id-privado',
            state: CalendarBlockState.fixed,
          ),
        ],
      );

      final blocks =
          (jsonDecode(encodeTemplate(plan, _names)) as Map)['blocks'] as List;

      expect((blocks.single as Map).keys.toSet(), {
        'day',
        'startMinute',
        'minutes',
        'subject',
        'activity',
        'topic',
      });
    });
  });

  group('decodeTemplate accepts', () {
    test('plain JSON', () {
      final template = decodeTemplate(jsonEncode(_json()));

      expect(template.toJson(), _json());
      expect(template.blocks.single.day, 3);
    });

    test('JSON inside one json Markdown fence', () {
      final text = '```json\n${jsonEncode(_json())}\n```\n';

      expect(decodeTemplate(text).toJson(), _json());
    });

    test('every StudyActivity name and every enum name', () {
      for (final activity in StudyActivity.values) {
        final text = jsonEncode(_json(blocks: [_jb(activity: activity.name)]));
        expect(decodeTemplate(text).blocks.single.activity, activity.name);
      }
      for (final schedule in ScheduleMode.values) {
        final json = _json()..['schedule'] = schedule.name;
        expect(decodeTemplate(jsonEncode(json)).schedule, schedule.name);
      }
      for (final focus in StudyFocus.values) {
        final json = _json()..['focus'] = focus.name;
        expect(decodeTemplate(jsonEncode(json)).focus, focus.name);
      }
    });

    test('daily minutes at both limits and blocks touching at boundaries', () {
      final json = _json()
        ..['dailyMinutes'] = [0, 1440, 0, 1440, 0, 1440, 0]
        ..['blocks'] = [
          _jb(day: 2, startMinute: 0, minutes: 720),
          _jb(day: 2, startMinute: 720, minutes: 720),
          _jb(day: 4, startMinute: 1439, minutes: 1),
        ];
      expect(decodeTemplate(jsonEncode(json)).blocks, hasLength(3));
    });

    test('exactly 500 blocks and exactly 256 KiB of UTF-8', () {
      final many = _json()
        ..['dailyMinutes'] = List.filled(7, 1440)
        ..['blocks'] = [
          for (var i = 0; i < 500; i++) _jb(startMinute: i, minutes: 1),
        ];
      expect(decodeTemplate(jsonEncode(many)).blocks, hasLength(500));

      final valid = jsonEncode(_json());
      final padded = valid + ' ' * (262144 - utf8.encode(valid).length);
      expect(utf8.encode(padded).length, 262144);
      expect(decodeTemplate(padded).blocks, hasLength(1));
    });

    test('labels of exactly 200 characters', () {
      final label = 'a' * 200;
      final json = _json(
        blocks: [_jb(subject: label, topic: label)],
        fixed: {
          '1': [label],
        },
      );
      final template = decodeTemplate(jsonEncode(json));
      expect(template.blocks.single.subject, label);
      expect(template.blocks.single.topic, label);
    });

    test('label content is kept as plain text and never executed', () {
      const label = r'"; drop table x; $(rm -rf /) ```json';
      final json = _json(blocks: [_jb(subject: label)]);
      expect(decodeTemplate(jsonEncode(json)).blocks.single.subject, label);
    });
  });

  group('decodeTemplate rejects', () {
    test('malformed text and non-object roots', () {
      _expectRejects('');
      _expectRejects('não é json');
      _expectRejects(jsonEncode([_json()]));
      _expectRejects(jsonEncode('texto'));
    });

    test('two fences or text fenced with the wrong tag', () {
      final one = jsonEncode(_json());
      _expectRejects('```json\n$one\n```\n```json\n$one\n```');
    });

    test('unknown, missing or non-integer versions', () {
      _expectRejects(jsonEncode(_json()..['version'] = 2));
      _expectRejects(jsonEncode(_json()..['version'] = 0));
      _expectRejects(jsonEncode(_json()..['version'] = '1'));
      _expectRejects(jsonEncode(_json()..['version'] = 1.0));
      _expectRejects(jsonEncode(_json()..remove('version')));
    });

    test('extra fields at root and in blocks', () {
      _expectRejects(jsonEncode(_json()..['goalId'] = 'goal-secret-id'));
      _expectRejects(jsonEncode(_json()..['nextCursor'] = 3));
      _expectRejects(jsonEncode(_json()..['reviewOnly'] = false));
      _expectRejects(jsonEncode(_json(blocks: [_jb()..['contentId'] = 'x'])));
      _expectRejects(
        jsonEncode(_json(blocks: [_jb()..['state'] = 'completed'])),
      );
      _expectRejects(
        jsonEncode(_json(blocks: [_jb()..['date'] = '2026-12-16'])),
      );
    });

    test('missing root or block fields', () {
      _expectRejects(jsonEncode(_json()..remove('interleave')));
      _expectRejects(jsonEncode(_json()..remove('blocks')));
      _expectRejects(jsonEncode(_json(blocks: [_jb()..remove('topic')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb()..remove('activity')])));
    });

    test('invalid start minutes, durations and days', () {
      _expectRejects(jsonEncode(_json(blocks: [_jb(startMinute: -1)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(startMinute: 1440)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(minutes: 0)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(minutes: 1441)])));
      _expectRejects(
        jsonEncode(_json(blocks: [_jb(startMinute: 1400, minutes: 41)])),
      );
      _expectRejects(jsonEncode(_json(blocks: [_jb(day: 0)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(day: 8)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(day: 3.0)])));
    });

    test('overlapping blocks on the same day', () {
      _expectRejects(
        jsonEncode(
          _json(
            blocks: [
              _jb(startMinute: 0, minutes: 30),
              _jb(startMinute: 20, minutes: 30),
            ],
          ),
        ),
      );
    });

    test('blocks above the daily budget', () {
      _expectRejects(
        jsonEncode(
          _json(
            blocks: [
              _jb(day: 1, startMinute: 0, minutes: 40),
              _jb(day: 1, startMinute: 40, minutes: 30),
            ],
          ),
        ),
      );
      _expectRejects(
        jsonEncode(
          _json(blocks: [_jb(day: 1)])
            ..['dailyMinutes'] = [0, 60, 60, 60, 60, 60, 60],
        ),
      );
    });

    test('daily minutes with wrong length, types or bounds', () {
      for (final value in [
        '60,60',
        [60, 60, 60, 60, 60, 60],
        [60, 60, 60, 60, 60, 60, 60, 60],
        [60, 60, 60, 60, 60, 60, 60.5],
        [-1, 60, 60, 60, 60, 60, 60],
        [1441, 60, 60, 60, 60, 60, 60],
        null,
      ]) {
        _expectRejects(jsonEncode(_json()..['dailyMinutes'] = value));
      }
    });

    test('fixed weekdays with invalid keys or labels', () {
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              '0': ['Matemática'],
            },
          ),
        ),
      );
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              '8': ['Matemática'],
            },
          ),
        ),
      );
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              'x': ['Matemática'],
            },
          ),
        ),
      );
      _expectRejects(jsonEncode(_json()..['fixedWeekdays'] = ['1']));
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              '1': [''],
            },
          ),
        ),
      );
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              '1': ['   '],
            },
          ),
        ),
      );
      _expectRejects(
        jsonEncode(
          _json(
            fixed: {
              '1': ['a' * 201],
            },
          ),
        ),
      );
    });

    test('unknown enum names', () {
      _expectRejects(jsonEncode(_json()..['schedule'] = 'Cycle'));
      _expectRejects(jsonEncode(_json()..['focus'] = 'final_review'));
      _expectRejects(jsonEncode(_json(blocks: [_jb(activity: 'Questions')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(activity: 'questionss')])));
    });

    test('wrong types', () {
      _expectRejects(jsonEncode(_json()..['interleave'] = 'true'));
      _expectRejects(jsonEncode(_json()..['spacedReview'] = null));
      _expectRejects(jsonEncode(_json()..['blocks'] = {'day': 3}));
      _expectRejects(jsonEncode(_json(blocks: [_jb(minutes: '30')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(startMinute: 10.5)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(subject: 1)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(topic: 2)])));
      _expectRejects(jsonEncode(_json(blocks: ['não é bloco'])));
    });

    test('empty or overlong labels', () {
      _expectRejects(jsonEncode(_json(blocks: [_jb(subject: '')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(subject: '   ')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(subject: 'a' * 201)])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(topic: '')])));
      _expectRejects(jsonEncode(_json(blocks: [_jb(topic: 'a' * 201)])));
    });

    test('more than 500 blocks', () {
      final tooMany = _json()
        ..['dailyMinutes'] = List.filled(7, 1440)
        ..['blocks'] = [
          for (var i = 0; i < 501; i++) _jb(startMinute: i, minutes: 1),
        ];
      _expectRejects(jsonEncode(tooMany));
    });

    test('more than 256 KiB of UTF-8', () {
      final valid = jsonEncode(_json());
      final padded = valid + ' ' * (262144 - utf8.encode(valid).length + 1);
      expect(utf8.encode(padded).length, 262145);
      _expectRejects(padded);
    });
  });
}
