import 'package:efetivei/features/study/domain/session.dart';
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
  test('redação online respeita o prazo da sala', () {
    final room = Room(
      minutes: 60,
      deadline: t.add(const Duration(minutes: 30)),
    );
    final essay = Essay(1, room.minutes)..start(t, room.deadline);
    expect(essay.end, room.deadline);
    expect(essay.expired(room.deadline!), isTrue);
  });
}
