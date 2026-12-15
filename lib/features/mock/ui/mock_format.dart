import 'dart:convert';

import '../../questions/data/practice_store.dart';
import '../domain/mock_exam.dart';

/// Relógio de prova: `mm:ss`, ou `h:mm:ss` a partir de uma hora.
String formatClock(int seconds) {
  final n = seconds < 0 ? 0 : seconds;
  String two(int v) => v.toString().padLeft(2, '0');
  final h = n ~/ 3600;
  return '${h > 0 ? '$h:' : ''}${two(n ~/ 60 % 60)}:${two(n % 60)}';
}

/// "Prova real" só para a prova transcrita; as demais são montadas pelo app.
String originLabel(MockKind kind) =>
    kind == MockKind.real ? 'Prova real' : 'Simulado do app';

/// Conteúdo da questão no formato do banco. Nulo se ela saiu do aparelho.
Map<String, Object?>? questionDetails(MockEntry entry, PracticeSnapshot? bank) {
  final content = entry.item.content;
  if (content != null) return content;
  final row = bank?.byId[entry.item.questionId];
  if (row == null) return null;
  return jsonDecode(row.payload) as Map<String, Object?>;
}
