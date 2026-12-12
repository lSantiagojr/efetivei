import 'package:efetivei/features/study/domain/session.dart';
import 'package:efetivei/features/study/domain/catalog.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final t = DateTime(2026, 12, 12, 9);
  test('limite da oficina prevalece sobre a tolerância de foto', () {
    final essay = Essay(0, 60)..start(t, t.add(const Duration(minutes: 62)));
    essay.start(t.add(const Duration(minutes: 10)));
    expect(essay.end, t.add(const Duration(hours: 1)));
    expect(essay.expired(t.add(const Duration(minutes: 61))), isFalse);
    expect(essay.expired(t.add(const Duration(minutes: 62))), isTrue);
  });
  test('retomar sala após pausa descarta respostas vencidas', () {
    final room = Room('Sala', t, code: 'ABC', seconds: 30)
      ..begin(t)
      ..selected = entries('QUESTIONS').first['ok'];
    room.confirm(t.add(const Duration(seconds: 60)));
    expect(room.index, 2);
    expect(room.score, 0);
    expect(room.selected, isNull);
    room.advanceClock(t.add(const Duration(hours: 1)));
    expect(room.done, isTrue);
    expect(room.active, isFalse);
  });
  test('modo manual só pontua uma vez por questão', () {
    final room = Room('Sala', t, code: 'ABC')
      ..begin(t)
      ..selected = entries('QUESTIONS').first['ok'];
    room.confirm(t);
    room.confirm(t.add(const Duration(minutes: 5)));
    expect(room.score, 1);
    expect(room.index, 0);
  });
}
