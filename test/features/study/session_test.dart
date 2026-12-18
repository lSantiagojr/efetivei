import 'dart:convert';
import 'dart:math';

import 'package:efetivei/core/actions/actions.dart';
import 'package:efetivei/features/study/domain/catalog.dart';
import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/ui/screens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'estudo livre atravessando a meia-noite conta apenas os minutos de hoje',
    () {
      final session = Session(
        ActionRegistry(),
        () => DateTime(2026, 12, 18, 8),
        Random(1),
        () {},
      );
      addTearDown(session.dispose);
      session.restore(
        null,
        jsonEncode({
          'activityV1': [
            {
              'id': 'crossing',
              'kind': 'freeStudy',
              'at': '2026-12-17T23:50:00',
              'subject': 'pt',
              'seconds': 1800,
            },
            {
              'id': 'yesterday',
              'kind': 'freeStudy',
              'at': '2026-12-17T22:00:00',
              'subject': 'pt',
              'seconds': 600,
            },
            {
              'id': 'today',
              'kind': 'freeStudy',
              'at': '2026-12-18T07:00:00',
              'subject': 'pt',
              'seconds': 300,
            },
          ],
        }),
        null,
      );
      expect(session.minutesToday, 25);
    },
  );

  test('sala recria redação ao mudar de tema e conserva o mesmo tema', () {
    final start = DateTime(2026, 12, 18, 8);
    final room = Room(
      minutes: 30,
      deadline: start.add(const Duration(hours: 1)),
    );
    final topics = entries('TEMAS');
    expect(roomEssayView(room, topics[0]['t'], start), isNotNull);
    final initial = room.essay;
    expect(roomEssayView(room, topics[1]['t'], start), isNotNull);
    expect(room.essay, isNot(same(initial)));
    expect(room.essay!.topic, 1);
    expect(room.essay!.end, start.add(const Duration(minutes: 30)));
    final second = room.essay;
    roomEssayView(room, topics[1]['t'], start.add(const Duration(minutes: 1)));
    expect(room.essay, same(second));
  });
}
