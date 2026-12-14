import 'dart:math' show max;

import 'plan_routine.dart';
import 'study_activity.dart';
import 'study_calendar.dart';
import 'study_profile.dart';

typedef PlanBlockKey = ({DateTime date, int startMinute});

enum PlanEditConflict {
  invalidBlockKey,
  blockNotFound,
  ambiguousBlock,
  invalidBlocks,
  completedBlock,
  invalidRoutine,
  invalidDestination,
  ineligibleDestination,
  insufficientSpace,
}

typedef PlanEditResult = ({
  List<StudyCalendarBlock> blocks,
  PlanEditConflict? conflict,
});

PlanEditResult completePlanBlock(
  List<StudyCalendarBlock> blocks,
  PlanBlockKey key,
) => _setState(blocks, key, CalendarBlockState.completed);

PlanEditResult setPlanBlockFixed(
  List<StudyCalendarBlock> blocks,
  PlanBlockKey key, {
  required bool fixed,
}) => _setState(
  blocks,
  key,
  fixed ? CalendarBlockState.fixed : CalendarBlockState.planned,
);

/// [startDate] é o primeiro dia da janela de sete dias. [today] é injetado.
/// O bloco escolhido pode estar fixado e mantém o estado ao mudar de data.
/// Em conflito, a lista devolvida contém os blocos originais na mesma ordem.
PlanEditResult previewPostponePlanBlock(
  List<StudyCalendarBlock> blocks,
  PlanBlockKey key, {
  required DateTime destination,
  required DateTime startDate,
  required DateTime today,
  required PlanRoutine routine,
  DateTime? examDate,
  bool allowSwap = false,
}) {
  final (index, conflict) = _findBlock(blocks, key);
  if (conflict != null) return _result(blocks, conflict);
  final target = blocks[index];
  if (target.state == CalendarBlockState.completed) {
    return _result(blocks, PlanEditConflict.completedBlock);
  }
  if (!_validFixedWeekdays(routine.fixedWeekdays)) {
    return _result(blocks, PlanEditConflict.invalidRoutine);
  }

  final date = _civil(destination);
  final first = _civil(startDate);
  if (!_validYear(first)) {
    return _result(blocks, PlanEditConflict.invalidDestination);
  }
  final last = first.add(const Duration(days: 6));
  if (!_validYear(last) ||
      !date.isAfter(target.date) ||
      date.isBefore(first) ||
      date.isBefore(_civil(today)) ||
      date.isAfter(last)) {
    return _result(blocks, PlanEditConflict.invalidDestination);
  }

  int capacity(DateTime day, StudyCalendarBlock block) {
    if (routine.profile.strategy.schedule == ScheduleMode.fixed &&
        !(block.subjectKey == wholeExamKey
            ? routine.fixedWeekdays[day.weekday]?.isNotEmpty ?? false
            : routine.fixedWeekdays[day.weekday]?.contains(block.subjectKey) ??
                  false)) {
      return 0;
    }
    return routine.profile.availableOn(day, examDate: examDate);
  }

  final available = capacity(date, target);
  if (available == 0) {
    return _result(blocks, PlanEditConflict.ineligibleDestination);
  }
  final lastStart = available - target.minutes;
  if (lastStart < 0) return _result(blocks, PlanEditConflict.insufficientSpace);

  final byDate = <DateTime, List<StudyCalendarBlock>>{};
  for (final block in blocks) {
    if (identical(block, target)) continue;
    byDate.putIfAbsent(block.date, () => []).add(block);
  }
  for (final day in byDate.values) {
    day.sort(_compareBlocks);
  }
  final daily = byDate[date] ?? const <StudyCalendarBlock>[];
  final preferred = target.startMinute;
  final freeStart =
      preferred <= lastStart &&
          !daily.any((block) => _intersects(block, preferred, target.minutes))
      ? preferred
      : _firstGap(daily, available, target.minutes);
  if (freeStart != null) {
    return _replaceBlocks(blocks, {target: _copy(target, date, freeStart)});
  }

  // Entre estas fronteiras, o conjunto desalojado é o mesmo e o início
  // mais cedo deixa mais espaço para recolocá-lo depois do bloco adiado.
  final starts = <int>{
    0,
    for (final block in daily) ...[
      block.endMinute,
      block.startMinute - target.minutes + 1,
    ],
  }.where((minute) => minute >= 0 && minute <= lastStart).toList()..sort();

  for (final start in starts) {
    final displaced = daily
        .where((block) => _intersects(block, start, target.minutes))
        .toSet();
    if (displaced.any((block) => block.state != CalendarBlockState.planned)) {
      continue;
    }

    final movedTarget = _copy(target, date, start);
    final replacements = {target: movedTarget};
    final occupancy = <DateTime, List<StudyCalendarBlock>>{
      date: (daily.where((block) => !displaced.contains(block)).toList()
        ..add(movedTarget)
        ..sort(_compareBlocks)),
    };
    for (final block in displaced) {
      for (
        var day = date;
        !day.isAfter(last);
        day = day.add(const Duration(days: 1))
      ) {
        final scheduled =
            occupancy[day] ?? byDate[day] ?? const <StudyCalendarBlock>[];
        final slot = _firstGap(
          scheduled,
          capacity(day, block),
          block.minutes,
          from: day == date ? movedTarget.endMinute : 0,
        );
        if (slot == null) continue;
        final moved = _copy(block, day, slot);
        replacements[block] = moved;
        occupancy[day] = [...scheduled, moved]..sort(_compareBlocks);
        break;
      }
      if (!replacements.containsKey(block)) break;
    }
    if (replacements.length == displaced.length + 1) {
      return _replaceBlocks(blocks, replacements);
    }
  }
  // Em uma semana cheia, uma troca pode ser oferecida em prévia separada.
  if (allowSwap && !target.date.isBefore(_civil(today))) {
    for (final other in daily) {
      if (other.state != CalendarBlockState.planned ||
          other.minutes != target.minutes ||
          other.endMinute > available ||
          target.endMinute > capacity(target.date, other) ||
          (other.subjectKey == target.subjectKey &&
              other.activity == target.activity &&
              other.topic == target.topic)) {
        continue;
      }
      return _replaceBlocks(blocks, {
        target: _copy(target, date, other.startMinute),
        other: _copy(other, target.date, target.startMinute),
      });
    }
  }
  return _result(blocks, PlanEditConflict.insufficientSpace);
}

final class SavedPlan {
  SavedPlan({
    required this.goalId,
    required PlanRoutine routine,
    required DateTime startDate,
    required List<StudyCalendarBlock> blocks,
    required this.nextCursor,
  }) : startDate = _civil(startDate),
       blocks = List.unmodifiable(blocks),
       routine = (
         profile: routine.profile,
         fixedWeekdays: Map.unmodifiable({
           for (final entry in routine.fixedWeekdays.entries)
             entry.key: List<String>.unmodifiable(entry.value),
         }),
         reviewOnly: routine.reviewOnly,
       ) {
    if (goalId.trim().isEmpty ||
        !_validYear(this.startDate) ||
        this.blocks.any(
          (block) =>
              block.date.isBefore(this.startDate) ||
              block.date.difference(this.startDate).inDays >= 7,
        ) ||
        nextCursor < 0 ||
        !_validFixedWeekdays(this.routine.fixedWeekdays) ||
        !_validBlocks(this.blocks)) {
      throw ArgumentError('Plano inválido.');
    }
  }

  final String goalId;
  final PlanRoutine routine;
  final DateTime startDate;
  final List<StudyCalendarBlock> blocks;
  final int nextCursor;

  static const _version = 1;

  Map<String, Object> toJson() => {
    'version': _version,
    'goalId': goalId,
    'routine': {
      'dailyMinutes': routine.profile.dailyMinutes.toList(),
      'strategy': routine.profile.strategy.toJson(),
      'fixedWeekdays': {
        for (final entry in routine.fixedWeekdays.entries)
          entry.key.toString(): entry.value.toList(),
      },
      'reviewOnly': routine.reviewOnly,
    },
    'startDate': _dateString(startDate),
    'blocks': [for (final block in blocks) _blockToJson(block)],
    'nextCursor': nextCursor,
  };

  factory SavedPlan.fromJson(Object? input) {
    if (input
        case {
          'version': int version,
          'goalId': String goalId,
          'routine': Map<Object?, Object?> routine,
          'startDate': String startDate,
          'blocks': List<Object?> blocks,
          'nextCursor': int nextCursor,
        }
        when version == _version && input.length == 6) {
      try {
        return SavedPlan(
          goalId: goalId,
          routine: _routineFromJson(routine),
          startDate: _parseDate(startDate),
          blocks: blocks.map(_blockFromJson).toList(),
          nextCursor: nextCursor,
        );
      } on ArgumentError {
        throw const FormatException('Valores do plano inválidos.');
      }
    }
    throw const FormatException('Plano inválido ou versão incompatível.');
  }
}

PlanRoutine _routineFromJson(Map<Object?, Object?> input) {
  if (input
      case {
        'dailyMinutes': List<Object?> minutes,
        'strategy': final strategy,
        'fixedWeekdays': Map<Object?, Object?> weekdays,
        'reviewOnly': bool reviewOnly,
      }
      when input.length == 4 && minutes.every((value) => value is int)) {
    final fixed = <int, List<String>>{};
    for (final entry in weekdays.entries) {
      if (entry case MapEntry(key: String day, value: List<Object?> subjects)
          when day.length == 1 &&
              subjects.every((subject) => subject is String)) {
        final weekday = int.tryParse(day);
        if (weekday != null && weekday >= 1 && weekday <= 7) {
          fixed[weekday] = subjects.cast<String>().toList();
          continue;
        }
      }
      throw const FormatException('Dia ou matérias da agenda fixa inválidos.');
    }
    return (
      profile: StudyProfile(
        dailyMinutes: minutes.cast<int>().toList(),
        strategy: StudyStrategy.fromJson(strategy),
      ),
      fixedWeekdays: fixed,
      reviewOnly: reviewOnly,
    );
  }
  throw const FormatException('Rotina do plano inválida.');
}

Map<String, Object?> _blockToJson(StudyCalendarBlock block) => {
  'date': _dateString(block.date),
  'startMinute': block.startMinute,
  'minutes': block.minutes,
  'subjectKey': block.subjectKey,
  'activity': block.activity.name,
  'topic': block.topic,
  'contentId': block.contentId,
  'state': block.state.name,
  'reason': ?block.reason,
};

StudyCalendarBlock _blockFromJson(Object? input) {
  if (input
      case {
        'date': String date,
        'startMinute': int startMinute,
        'minutes': int minutes,
        'subjectKey': String subjectKey,
        'activity': String activity,
        'topic': String? topic,
        'contentId': String? contentId,
        'state': String state,
      }
      // Planos antigos não têm o motivo.
      when input.length == 8 ||
          input.length == 9 && input['reason'] is String) {
    return StudyCalendarBlock(
      date: _parseDate(date),
      startMinute: startMinute,
      minutes: minutes,
      subjectKey: subjectKey,
      activity: _enumByName(StudyActivity.values, activity),
      topic: topic,
      contentId: contentId,
      state: _enumByName(CalendarBlockState.values, state),
      reason: input['reason'] as String?,
    );
  }
  throw const FormatException('Bloco do plano inválido.');
}

T _enumByName<T extends Enum>(List<T> values, String name) =>
    values.where((value) => value.name == name).firstOrNull ??
    (throw FormatException('Valor inválido: $name.'));

final _datePattern = RegExp(r'^[0-9]{4}-[0-9]{2}-[0-9]{2}$');

DateTime _parseDate(String value) {
  final date = value.length == 10 && _datePattern.hasMatch(value)
      ? DateTime.tryParse('${value}T00:00:00Z')
      : null;
  if (date == null || !_validYear(date) || _dateString(date) != value) {
    throw const FormatException('Data civil inválida.');
  }
  return date;
}

String _dateString(DateTime date) => date.toIso8601String().substring(0, 10);

DateTime _civil(DateTime date) => DateTime.utc(date.year, date.month, date.day);

bool _validYear(DateTime date) => date.year >= 1 && date.year <= 9999;

bool _validFixedWeekdays(Map<int, List<String>> days) => days.entries.every(
  (entry) =>
      entry.key >= DateTime.monday &&
      entry.key <= DateTime.sunday &&
      entry.value.every((subject) => subject.trim().isNotEmpty),
);

int _compareBlocks(StudyCalendarBlock a, StudyCalendarBlock b) {
  final date = a.date.compareTo(b.date);
  return date == 0 ? a.startMinute.compareTo(b.startMinute) : date;
}

bool _validBlocks(List<StudyCalendarBlock> blocks) {
  final sorted = [...blocks]..sort(_compareBlocks);
  StudyCalendarBlock? previous;
  for (final block in sorted) {
    if (!_validYear(block.date) ||
        block.endMinute > 1440 ||
        (previous != null &&
            previous.date == block.date &&
            previous.endMinute > block.startMinute)) {
      return false;
    }
    previous = block;
  }
  return true;
}

(int, PlanEditConflict?) _findBlock(
  List<StudyCalendarBlock> blocks,
  PlanBlockKey key,
) {
  final date = _civil(key.date);
  if (!_validYear(date) || key.startMinute < 0 || key.startMinute >= 1440) {
    return (-1, PlanEditConflict.invalidBlockKey);
  }
  var index = -1;
  for (final (position, block) in blocks.indexed) {
    if (date != block.date || key.startMinute != block.startMinute) continue;
    if (index != -1) return (-1, PlanEditConflict.ambiguousBlock);
    index = position;
  }
  if (index == -1) return (-1, PlanEditConflict.blockNotFound);
  if (!_validBlocks(blocks)) return (-1, PlanEditConflict.invalidBlocks);
  return (index, null);
}

PlanEditResult _setState(
  List<StudyCalendarBlock> blocks,
  PlanBlockKey key,
  CalendarBlockState state,
) {
  final (index, conflict) = _findBlock(blocks, key);
  if (conflict != null) return _result(blocks, conflict);
  final block = blocks[index];
  if (block.state == state) return _result(blocks);
  if (block.state == CalendarBlockState.completed) {
    return _result(blocks, PlanEditConflict.completedBlock);
  }
  final edited = [...blocks];
  edited[index] = _copy(block, block.date, block.startMinute, state: state);
  return _result(edited);
}

StudyCalendarBlock _copy(
  StudyCalendarBlock block,
  DateTime date,
  int startMinute, {
  CalendarBlockState? state,
}) => StudyCalendarBlock(
  date: date,
  startMinute: startMinute,
  minutes: block.minutes,
  subjectKey: block.subjectKey,
  activity: block.activity,
  topic: block.topic,
  contentId: block.contentId,
  state: state ?? block.state,
  reason: block.reason,
);

bool _intersects(StudyCalendarBlock block, int start, int minutes) =>
    block.startMinute < start + minutes && block.endMinute > start;

int? _firstGap(
  List<StudyCalendarBlock> sorted,
  int available,
  int minutes, {
  int from = 0,
}) {
  final lastStart = available - minutes;
  var start = from;
  for (final block in sorted) {
    if (start > lastStart) return null;
    if (start + minutes <= block.startMinute) return start;
    start = max(start, block.endMinute);
  }
  return start <= lastStart ? start : null;
}

PlanEditResult _replaceBlocks(
  List<StudyCalendarBlock> blocks,
  Map<StudyCalendarBlock, StudyCalendarBlock> replacements,
) => _result(
  [for (final block in blocks) replacements[block] ?? block]
    ..sort(_compareBlocks),
);

PlanEditResult _result(
  List<StudyCalendarBlock> blocks, [
  PlanEditConflict? conflict,
]) => (blocks: List.unmodifiable(blocks), conflict: conflict);
