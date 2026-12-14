// Banco de personas: nota do avaliador e regras duras em planos inteiros.
import 'dart:io';
import 'dart:math' show max;

import 'package:efetivei/features/planner/domain/plan_audit.dart';
import 'package:flutter_test/flutter_test.dart';

import 'personas.dart';

/// Notas do gerador v3 nas mesmas personas, medidas com este avaliador.
const _baseline = {
  'CETREDE (5 semanas)': 79.8,
  'CETREDE a 7 dias': 78.2,
  'CETREDE a 14 dias': 80.5,
  '3 meses, 1 h por dia': 72.0,
  '6 meses, 3 h por dia': 96.2,
  'sem data de prova': 86.2,
  '45 min por dia': 67.8,
  '6 h por dia': 71.8,
  'sem redação': 76.5,
  'forte em tudo': 75.4,
  'fraco em tudo, com mínimos': 78.6,
};

/// Limite para gerar uma semana.
const _weekMillis = 300;

void main() {
  test('cada persona gera o horizonte inteiro; a nota vai para build/', () {
    // Aquece o compilador para a medição de tempo valer.
    run(cetrede());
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
      // A mediana não oscila com a carga da máquina; a pior vai para o arquivo.
      final median = (result.millis.toList()
        ..sort())[result.millis.length ~/ 2];
      if (audit.violations.isNotEmpty) failures.add('${persona.name}: regra');
      if (audit.score <= _baseline[persona.name]!) {
        failures.add('${persona.name}: nota ${audit.score}');
      }
      if (median >= _weekMillis) failures.add('${persona.name}: $median ms');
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
