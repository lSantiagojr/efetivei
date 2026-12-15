import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/planner/domain/study_activity.dart';
import 'package:efetivei/features/study/domain/catalog.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'cartões e estudo livre mantêm seus sinais distintos após reabrir',
    () async {
      var now = DateTime(2026, 12, 1, 8);
      var stored = '{"cards":40,"remembered":15}';
      final registry = ActionRegistry();
      registry.register(
        AppAction<String, String>(
          name: 'study.select',
          validate: (_) => const [],
          execute: (value) async {
            stored = value;
            return ActionSuccess(value);
          },
        ),
      );
      Session open() =>
          Session(registry, () => now, Random(1), () => fail('Gravação falhou'))
            ..restore(null, stored, null);
      final s = open();
      expect(s.recentActivity, isEmpty);
      final deck = entries('FLASH');
      for (final card in deck) {
        s.card(false, subject: card['subject'], topic: card['topic']);
      }
      s.resumeFree();
      now = now.add(const Duration(minutes: 5));
      s.pauseFree();
      now = now.add(const Duration(hours: 1));
      s.resumeFree();
      now = now.add(const Duration(minutes: 3));
      s.finishFree();
      s.finishFree();
      await s.saved;
      final reopened = open();
      expect(reopened.count('remembered'), 15);
      expect(reopened.count('cards'), 40 + deck.length);
      final events = reopened.recentActivity;
      expect(events, hasLength(deck.length + 1));
      expect(events.first.topic, 'Crase');
      expect(events.first.attempted, 1);
      expect(events.first.successful, 0);
      expect(events.last.activity, StudyActivity.freeStudy);
      expect(events.last.durationSeconds, 480);
      expect(events.last.startedAt, DateTime(2026, 12, 1, 8));
      expect(events.last.attempted, 0);
      expect(stored, isNot(contains(deck.first['f'])));
      now = DateTime(2026, 12, 29);
      reopened.card(true, subject: 'pt', topic: 'Crase');
      await reopened.saved;
      expect(open().recentActivity.single.successful, 1);
    },
  );
}
