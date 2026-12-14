import 'dart:convert';

import 'plan_edits.dart';
import 'study_activity.dart';
import 'study_calendar.dart' show wholeExamKey;
import 'study_profile.dart';

/// Nome, no modelo, dos blocos que são da prova toda.
const wholeExamLabel = 'Prova toda';

const _version = 1;
const _maxBytes = 256 * 1024;
const _maxBlocks = 500;
const _maxLabelLength = 200;

/// Semana compartilhável: somente estratégia, disponibilidade e blocos
/// planejados. Não carrega identificadores, datas, estado nem resultados.
final class PlanTemplate {
  /// Lança [FormatException] quando algum valor viola o contrato.
  PlanTemplate({
    required this.schedule,
    required this.focus,
    required this.interleave,
    required this.spacedReview,
    required List<int> dailyMinutes,
    required Map<int, List<String>> fixedWeekdays,
    required List<TemplateBlock> blocks,
  }) : dailyMinutes = List.unmodifiable(dailyMinutes),
       fixedWeekdays = Map.unmodifiable({
         for (final day in fixedWeekdays.keys.toList()..sort())
           day: List<String>.unmodifiable(fixedWeekdays[day]!),
       }),
       blocks = List.unmodifiable(blocks) {
    if (!ScheduleMode.values.any((value) => value.name == schedule)) {
      throw const FormatException('Tipo de agenda desconhecido.');
    }
    if (!StudyFocus.values.any((value) => value.name == focus)) {
      throw const FormatException('Foco de estudo desconhecido.');
    }
    if (this.dailyMinutes.length != 7 ||
        this.dailyMinutes.any((minutes) => minutes < 0 || minutes > 1440)) {
      throw const FormatException(
        'Informe sete tempos diários, cada um entre 0 e 1440 minutos.',
      );
    }
    for (final MapEntry(key: day, value: subjects)
        in this.fixedWeekdays.entries) {
      _checkDay(day);
      for (final subject in subjects) {
        _checkLabel(subject, 'matéria');
      }
    }
    _checkSchedule(this.blocks, this.dailyMinutes);
  }

  final String schedule, focus;
  final bool interleave, spacedReview;

  /// Minutos disponíveis de segunda a domingo.
  final List<int> dailyMinutes;

  /// Rótulos das matérias por dia da semana, de 1 (segunda) a 7 (domingo).
  final Map<int, List<String>> fixedWeekdays;
  final List<TemplateBlock> blocks;

  Map<String, Object> toJson() => {
    'version': _version,
    'schedule': schedule,
    'focus': focus,
    'interleave': interleave,
    'spacedReview': spacedReview,
    'dailyMinutes': dailyMinutes.toList(),
    'fixedWeekdays': {
      for (final MapEntry(key: day, value: subjects) in fixedWeekdays.entries)
        '$day': subjects.toList(),
    },
    'blocks': [for (final block in blocks) block._toJson()],
  };
}

/// Bloco de um dia da semana. [startMinute] conta desde o início da janela de
/// estudo do dia.
final class TemplateBlock {
  /// Lança [FormatException] quando algum valor viola o contrato.
  TemplateBlock({
    required this.day,
    required this.startMinute,
    required this.minutes,
    required this.subject,
    required this.activity,
    this.topic,
  }) {
    _checkDay(day);
    if (startMinute < 0 || startMinute > 1439) {
      throw const FormatException('Início do bloco fora do dia.');
    }
    if (minutes < 1 || minutes > 1440) {
      throw const FormatException('Duração do bloco fora dos limites.');
    }
    _checkLabel(subject, 'matéria');
    if (!StudyActivity.values.any((value) => value.name == activity)) {
      throw const FormatException('Atividade desconhecida.');
    }
    if (topic case final topic?) _checkLabel(topic, 'tópico');
  }

  final int day, startMinute, minutes;
  final String subject, activity;
  final String? topic;

  Map<String, Object?> _toJson() => {
    'day': day,
    'startMinute': startMinute,
    'minutes': minutes,
    'subject': subject,
    'activity': activity,
    'topic': topic,
  };
}

/// Exporta todos os blocos da semana, inclusive os concluídos, sem o estado.
/// [subjectNames] associa a chave local de cada matéria ao rótulo exportado.
/// Lança [FormatException] se o plano não puder ser compartilhado.
String encodeTemplate(SavedPlan plan, Map<String, String> subjectNames) {
  final keyByLabel = <String, String>{};
  String label(String key) {
    final name = key == wholeExamKey ? wholeExamLabel : subjectNames[key];
    if (name == null) {
      throw const FormatException('Há uma matéria do plano sem nome.');
    }
    if (keyByLabel.putIfAbsent(name, () => key) != key) {
      throw const FormatException(
        'Matérias diferentes não podem ter o mesmo nome.',
      );
    }
    return name;
  }

  final strategy = plan.routine.profile.strategy;
  final blocks = [
    for (final block in plan.blocks)
      TemplateBlock(
        day: block.date.weekday,
        startMinute: block.startMinute,
        minutes: block.minutes,
        subject: label(block.subjectKey),
        activity: block.activity.name,
        topic: block.topic,
      ),
  ];
  // A ordem por dia da semana não revela em que data a janela começou.
  blocks.sort((a, b) {
    final day = a.day.compareTo(b.day);
    return day == 0 ? a.startMinute.compareTo(b.startMinute) : day;
  });
  final template = PlanTemplate(
    schedule: strategy.schedule.name,
    focus: strategy.focus.name,
    interleave: strategy.interleave,
    spacedReview: strategy.spacedReview,
    dailyMinutes: plan.routine.profile.dailyMinutes,
    fixedWeekdays: {
      for (final entry in plan.routine.fixedWeekdays.entries)
        entry.key: entry.value.map(label).toList(),
    },
    blocks: blocks,
  );
  final text = jsonEncode(template.toJson());
  _checkSize(text);
  return text;
}

/// Valida um modelo em JSON puro ou em uma única cerca Markdown `json`.
/// O conteúdo é tratado somente como dados. Lança [FormatException].
PlanTemplate decodeTemplate(String text) {
  _checkSize(text);
  var source = text.trim();
  final fenced = RegExp(r'^```json[ \t]*\r?\n([\s\S]*)\r?\n```$')
      .firstMatch(source);
  if (fenced != null) source = fenced.group(1)!;

  final Object? input;
  try {
    input = jsonDecode(source);
  } on FormatException {
    throw const FormatException(
      'Esse código não parece um cronograma. Confira se copiou tudo.',
    );
  }
  if (input
      case {
        'version': int version,
        'schedule': String schedule,
        'focus': String focus,
        'interleave': bool interleave,
        'spacedReview': bool spacedReview,
        'dailyMinutes': List<Object?> dailyMinutes,
        'fixedWeekdays': Map<Object?, Object?> fixedWeekdays,
        'blocks': List<Object?> blocks,
      }
      when input.length == 8) {
    if (version != _version) {
      throw const FormatException('Versão do modelo incompatível.');
    }
    if (dailyMinutes.any((minutes) => minutes is! int)) {
      throw const FormatException('Os tempos diários devem ser inteiros.');
    }
    if (blocks.length > _maxBlocks) {
      throw const FormatException('O modelo passa de $_maxBlocks blocos.');
    }
    return PlanTemplate(
      schedule: schedule,
      focus: focus,
      interleave: interleave,
      spacedReview: spacedReview,
      dailyMinutes: dailyMinutes.cast<int>(),
      fixedWeekdays: _weekdaysFromJson(fixedWeekdays),
      blocks: blocks.map(_blockFromJson).toList(),
    );
  }
  throw const FormatException(
    'Modelo com campos ausentes, extras ou de tipo inválido.',
  );
}

Map<int, List<String>> _weekdaysFromJson(Map<Object?, Object?> input) {
  final result = <int, List<String>>{};
  for (final entry in input.entries) {
    if (entry case MapEntry(key: String key, value: List<Object?> subjects)
        when key.length == 1 &&
            subjects.every((subject) => subject is String)) {
      final day = int.tryParse(key);
      if (day != null) {
        result[day] = subjects.cast<String>().toList();
        continue;
      }
    }
    throw const FormatException('Dia ou matérias da agenda fixa inválidos.');
  }
  return result;
}

TemplateBlock _blockFromJson(Object? input) {
  if (input
      case {
        'day': int day,
        'startMinute': int startMinute,
        'minutes': int minutes,
        'subject': String subject,
        'activity': String activity,
        'topic': String? topic,
      }
      when input.length == 6) {
    return TemplateBlock(
      day: day,
      startMinute: startMinute,
      minutes: minutes,
      subject: subject,
      activity: activity,
      topic: topic,
    );
  }
  throw const FormatException(
    'Bloco com campos ausentes, extras ou de tipo inválido.',
  );
}

void _checkSize(String text) {
  // Cada unidade UTF-16 ocupa ao menos um byte, o que evita codificar excessos.
  if (text.length > _maxBytes || utf8.encode(text).length > _maxBytes) {
    throw const FormatException('O modelo passa de 256 KiB.');
  }
}

void _checkDay(int day) {
  if (day < DateTime.monday || day > DateTime.sunday) {
    throw const FormatException('Dia da semana inválido.');
  }
}

void _checkLabel(String label, String field) {
  if (label.trim().isEmpty || label.runes.length > _maxLabelLength) {
    throw FormatException(
      'Nome de $field vazio ou com mais de $_maxLabelLength caracteres.',
    );
  }
}

void _checkSchedule(List<TemplateBlock> blocks, List<int> dailyMinutes) {
  if (blocks.length > _maxBlocks) {
    throw const FormatException('O modelo passa de $_maxBlocks blocos.');
  }
  final endByDay = <int, int>{};
  final sorted = [...blocks]
    ..sort((a, b) => a.startMinute.compareTo(b.startMinute));
  for (final block in sorted) {
    if (block.startMinute < (endByDay[block.day] ?? 0)) {
      throw const FormatException('Há blocos sobrepostos no mesmo dia.');
    }
    final end = block.startMinute + block.minutes;
    if (end > dailyMinutes[block.day - 1]) {
      throw const FormatException('Há um bloco que passa do tempo do dia.');
    }
    endByDay[block.day] = end;
  }
}
