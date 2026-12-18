import 'dart:convert';
import 'dart:io';

import 'package:efetivei/features/rooms/domain/report.dart';
import 'package:efetivei/features/friends/domain/social.dart';

void check(bool condition, String message) {
  if (!condition) throw StateError(message);
}

Json fixture(String rpc, [String? variant]) {
  final all = jsonDecode(
    File('supabase/tests/contrato.json').readAsStringSync(),
  )['rpcs'][rpc];
  return variant == null ? all : all['variants'][variant];
}

void main() {
  final anonymous = RoomReport(fixture('room_results')['response'], false);
  check(anonymous.highlights.isEmpty, 'Privacidade');
  check(anonymous.review.isEmpty, 'Acerto');
  final exam = RoomReport(
    fixture('room_results', 'open_exam')['response'],
    true,
  );
  check(exam.review.length == 5 && exam.mistakes.isEmpty, 'Questões em branco');
  check(
    exam.comparison(rows(exam.data['subjects']).first).contains('0 de 2'),
    'Média',
  );
  check(exam.highlights.length == 4, 'Destaques');
  check(letter(null) == 'não marcou' && letter(0) == 'A', 'Alternativas');
}
