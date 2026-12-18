// Banco de personas: nota do avaliador e regras duras em planos inteiros.
import 'dart:io';
import 'dart:math' show max;

import 'package:efetivei/features/planner/domain/plan_audit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'personas.dart';

/// Notas do gerador v4 nas mesmas personas, medidas com este avaliador (os
/// planos dele passados pela régua atual, que é mais exigente que a anterior).
const _baseline = {
  'CETREDE (5 semanas)': 87.9,
  'CETREDE a 7 dias': 77.3,
  'CETREDE a 14 dias': 84.6,
  '3 meses, 1 h por dia': 80.1,
  '6 meses, 3 h por dia': 80.0,
  'sem data de prova': 96.3,
  '45 min por dia': 70.4,
  '6 h por dia': 82.8,
  'sem redação': 82.3,
  'forte em tudo': 85.9,
  'fraco em tudo, com mínimos': 81.8,
};

/// Limite para gerar uma semana.
const _weekMillis = 300;

void main() {
  test('cada persona gera o horizonte inteiro; a nota vai para build/', () {
    final out = StringBuffer('# Personas\n\n| Persona | Nota |')
      ..writeln(
        ' ${AuditPart.values.map((p) => p.name).join(' | ')} '
        '| violações | pior semana (ms) |',
      )
      ..writeln('|${'---|' * (AuditPart.values.length + 4)}');
    final notes = StringBuffer();
    var total = 0.0;
    final failures = <String>[];
    final all = personas();
    for (final persona in all) {
      final result = run(persona);
      final audit = auditRun(result);
      total += audit.score;
      final worst = result.millis.reduce(max);
      final dates = [
        for (final week in result.weeks)
          for (final day in week.days) day.date,
      ];
      expect(
        dates,
        List.generate(
          7 * persona.weeks,
          (day) => persona.start.add(Duration(days: day)),
        ),
        reason: persona.name,
      );
      if (audit.violations.isNotEmpty) failures.add('${persona.name}: regra');
      if (audit.score <= _baseline[persona.name]!) {
        failures.add('${persona.name}: nota ${audit.score}');
      }
      out.writeln(
        '| ${persona.name} | ${audit.score.toStringAsFixed(1)} | '
        '${AuditPart.values.map((p) => audit.parts[p]?.round() ?? '-').join(' | ')} '
        '| ${audit.violations.length} | $worst |',
      );
      for (final violation in audit.violations.take(8)) {
        notes.writeln(
          '- ${persona.name}: ${violation.rule.name} '
          '${dayLabel(violation.date)} ${violation.detail}',
        );
      }
    }
    out
      ..writeln('\nMédia: ${(total / all.length).toStringAsFixed(1)}')
      ..writeln('\n$notes');
    Directory('build').createSync(recursive: true);
    File('build/personas.md').writeAsStringSync(out.toString());
    expect(failures, isEmpty);
    expect(total / all.length, greaterThanOrEqualTo(85));
  });

  if (Platform.environment['PERSONA_BENCHMARK'] == '1') {
    test('cada persona gera uma semana em menos de 300 ms na mediana', () {
      run(cetrede());
      final slow = <String>[];
      for (final persona in personas()) {
        final timings = run(persona).millis..sort();
        final median = timings[timings.length ~/ 2];
        if (median >= _weekMillis) slow.add('${persona.name}: $median ms');
      }
      expect(slow, isEmpty);
    });
  }

  test('300 alunos aleatórios: nenhuma regra dura quebrada', () {
    final failures = <String>[];
    for (final persona in randomPersonas(300)) {
      try {
        for (final violation in auditRun(run(persona)).violations.take(2)) {
          failures.add(
            '${persona.name}: ${violation.rule.name} '
            '${dayLabel(violation.date)} ${violation.detail}',
          );
        }
      } catch (error, stack) {
        failures.add(
          '${persona.name}: $error\n'
          '${stack.toString().split('\n').take(6).join('\n')}',
        );
      }
    }
    expect(failures, isEmpty, reason: failures.take(15).join('\n'));
  });
}
