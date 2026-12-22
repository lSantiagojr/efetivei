import 'package:material_ui/material_ui.dart';

import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';

import '../domain/availability.dart';
import '../domain/plan_routine.dart';
import '../domain/study_profile.dart';

import 'widgets/study_availability_editor.dart';

export 'plan_preview_screen.dart';

const _scheduleOptions = {
  ScheduleMode.cycle: (
    'Ciclo',
    'As matérias seguem uma ordem. O próximo dia retoma o ciclo.',
  ),
  ScheduleMode.fixed: (
    'Agenda fixa',
    'Você escolhe as matérias que se repetem em cada dia da semana.',
  ),
};

const _focusOptions = {
  StudyFocus.adaptive: (
    'Adaptativo',
    'A mistura de teoria, questões e revisão muda com seu nível e a data da prova.',
  ),
  StudyFocus.questions: ('Questões', 'Dedique mais tempo a resolver questões.'),
  StudyFocus.finalReview: (
    'Reta final',
    'Priorize questões e revisões perto da prova.',
  ),
};

class PlanSetupScreen extends StatefulWidget {
  const PlanSetupScreen({
    super.key,
    required this.subjects,
    this.initial,
    this.initialMinutes,
  });

  final Map<String, String> subjects;
  final PlanRoutine? initial;
  final List<int>? initialMinutes;

  @override
  State<PlanSetupScreen> createState() => _PlanSetupScreenState();
}

class _PlanSetupScreenState extends State<PlanSetupScreen> {
  final _availabilityHeading = GlobalKey();
  final _scheduleHeading = GlobalKey();
  final _fixedWeekdays = <int, Set<String>>{};
  late List<int?> _dailyMinutes;
  late ScheduleMode _schedule;
  late StudyFocus _focus;
  late bool _interleave, _spacedReview, _reviewOnly;
  bool _showErrors = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final strategy = initial?.profile.strategy ?? const StudyStrategy();
    _dailyMinutes =
        initial?.profile.dailyMinutes ??
        widget.initialMinutes ??
        defaultDailyStudyMinutes;
    for (final entry
        in initial?.fixedWeekdays.entries ??
            const <MapEntry<int, List<String>>>[]) {
      _fixedWeekdays[entry.key] = entry.value
          .where(widget.subjects.containsKey)
          .toSet();
    }
    _schedule = strategy.schedule;
    _focus = strategy.focus;
    _interleave = strategy.interleave;
    _spacedReview = strategy.spacedReview;
    _reviewOnly = initial?.reviewOnly ?? false;
  }

  bool _hasAvailableSubject(int day) =>
      _fixedWeekdays[day]?.any(widget.subjects.containsKey) ?? false;

  bool _missingSubjects(List<int?> dailyMinutes) {
    if (_schedule != ScheduleMode.fixed) return false;
    return dailyMinutes.indexed.any(
      (entry) => (entry.$2 ?? 0) > 0 && !_hasAvailableSubject(entry.$1 + 1),
    );
  }

  Future<void> _finish() async {
    FocusScope.of(context).unfocus();
    final dailyMinutes = _dailyMinutes;
    final invalidMinutes = dailyMinutes.contains(null);
    if (invalidMinutes || _missingSubjects(dailyMinutes)) {
      setState(() => _showErrors = true);
      final heading = invalidMinutes ? _availabilityHeading : _scheduleHeading;
      final target = heading.currentContext;
      if (target != null) Scrollable.ensureVisible(target);
      return;
    }

    final PlanRoutine routine = (
      profile: StudyProfile(
        dailyMinutes: dailyMinutes.cast<int>(),
        strategy: StudyStrategy(
          schedule: _schedule,
          focus: _focus,
          interleave: _interleave,
          spacedReview: _spacedReview,
        ),
      ),
      fixedWeekdays: Map<int, List<String>>.unmodifiable({
        for (final entry in _fixedWeekdays.entries)
          entry.key: List<String>.unmodifiable(entry.value),
      }),
      reviewOnly: _reviewOnly,
    );
    final confirmed = await confirmStudyAvailability(
      context,
      routine.profile.dailyMinutes,
    );
    if (!mounted || !confirmed) return;
    Navigator.pop<PlanRoutine>(context, routine);
  }

  String _weeklySummary(List<int?> dailyMinutes) {
    if (dailyMinutes.contains(null)) {
      return 'Preencha os minutos de todos os dias para ver o total.';
    }
    final minutes = dailyMinutes.cast<int>();
    final total = minutes.fold(0, (sum, day) => sum + day);
    if (total == 0) return 'Semana de pausa';
    final rests = minutes.where((day) => day == 0).length;
    final restLabel = rests == 1 ? 'dia de descanso' : 'dias de descanso';
    final h = total ~/ 60, m = total % 60;
    final span = h == 0
        ? '$m min'
        : m == 0
        ? '$h h'
        : '$h h $m min';
    return '$span por semana · $rests $restLabel';
  }

  String _subjectName(String id) =>
      widget.subjects[id] ?? 'Matéria indisponível';

  Widget _heading(String title, {Key? key}) =>
      Text(title, key: key, style: Theme.of(context).textTheme.titleLarge);

  Widget _choices<T>(
    Map<T, (String, String)> options,
    T selected,
    ValueChanged<T> onSelect,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          for (final entry in options.entries)
            ChoiceChip(
              label: Text(entry.value.$1),
              selected: selected == entry.key,
              materialTapTargetSize: MaterialTapTargetSize.padded,
              onSelected: (_) => onSelect(entry.key),
            ),
        ],
      ),
      Text(options[selected]!.$2),
    ],
  );

  Widget _fixedDay(int day) {
    final selected = _fixedWeekdays[day] ?? const <String>{};
    final count = selected.where(widget.subjects.containsKey).length;
    final selectionLabel = count == 1 ? '1 matéria' : '$count matérias';
    return ExpansionTile(
      key: PageStorageKey(day),
      title: Text(availabilityWeekdays[day - 1]),
      subtitle: Text(
        _showErrors && count == 0
            ? 'Escolha pelo menos uma matéria disponível.'
            : count == 0
            ? 'Escolher matérias'
            : selectionLabel,
      ),
      children: [
        for (final id in {...widget.subjects.keys, ...selected})
          CheckboxListTile(
            title: Text(_subjectName(id)),
            value: selected.contains(id),
            controlAffinity: ListTileControlAffinity.leading,
            onChanged: (checked) => setState(() {
              final choices = _fixedWeekdays.putIfAbsent(day, () => {});
              if (checked == true) {
                choices.add(id);
              } else {
                choices.remove(id);
              }
            }),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final dailyMinutes = _dailyMinutes;
    final maximumMinutes = dailyMinutes.fold<int>(
      1,
      (maximum, minutes) => (minutes ?? 0) > maximum ? minutes! : maximum,
    );
    final activeDays = [
      for (final (index, minutes) in dailyMinutes.indexed)
        if ((minutes ?? 0) > 0) index + 1,
    ];
    final availability = <Widget>[
      _heading('Tempo de estudo', key: _availabilityHeading),
      const SizedBox(height: 8),
      StudyAvailabilityEditor(
        initial:
            widget.initial?.profile.dailyMinutes ??
            widget.initialMinutes ??
            defaultDailyStudyMinutes,
        showErrors: _showErrors,
        onChanged: (value) => setState(() => _dailyMinutes = value),
      ),
      Text(_weeklySummary(dailyMinutes)),
      if (isDesktop(context)) ...[
        const SizedBox(height: 16),
        _heading('Distribuição da semana'),
        for (final (index, value) in dailyMinutes.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                SizedBox(
                  width: 92,
                  child: Text(
                    availabilityWeekdays[index],
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
                Expanded(
                  child: LinearProgressIndicator(
                    value: (value ?? 0) / maximumMinutes,
                    semanticsLabel:
                        '${availabilityWeekdays[index]}: ${value == null ? 'Inválido' : '$value min'}',
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 64,
                  child: Text(
                    value == null ? '—' : '$value min',
                    textAlign: TextAlign.end,
                  ),
                ),
              ],
            ),
          ),
      ],
      const SizedBox(height: 24),
    ];
    final organization = <Widget>[
      _heading('Organização', key: _scheduleHeading),
      const SizedBox(height: 8),
      _choices(
        _scheduleOptions,
        _schedule,
        (value) => setState(() => _schedule = value),
      ),
      if (_schedule == ScheduleMode.fixed && activeDays.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: widget.subjects.isEmpty
              ? const Text(
                  'Adicione matérias ao objetivo para usar a agenda fixa.',
                )
              : const Text(
                  'Abra cada dia de estudo para escolher as matérias.',
                ),
        ),
      if (_schedule == ScheduleMode.fixed && widget.subjects.isNotEmpty)
        for (final day in activeDays) _fixedDay(day),
      const SizedBox(height: 24),
      _heading('Foco do estudo'),
      const SizedBox(height: 8),
      _choices(
        _focusOptions,
        _focus,
        (value) => setState(() => _focus = value),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Intercalar matérias'),
        subtitle: const Text('Espalhe as revisões entre as matérias do dia.'),
        value: _interleave,
        onChanged: (value) => setState(() => _interleave = value),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Revisões automáticas'),
        subtitle: const Text('Inclua cartões e assuntos com erros no treino.'),
        value: _spacedReview,
        onChanged: (value) => setState(() => _spacedReview = value),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Só revisar esta semana'),
        subtitle: const Text(
          'Nesta semana, as novas atividades serão revisões e cartões.',
        ),
        value: _reviewOnly,
        onChanged: (value) => setState(() => _reviewOnly = value),
      ),
      const SizedBox(height: 24),
      AppPanel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _heading('Resumo da rotina'),
            const SizedBox(height: 8),
            Text(_weeklySummary(dailyMinutes)),
            Text(
              '${_scheduleOptions[_schedule]!.$1} · ${_focusOptions[_focus]!.$1}',
            ),
            if (_reviewOnly) const Text('Só revisar esta semana'),
          ],
        ),
      ),
      const SizedBox(height: 16),
      FilledButton(
        onPressed:
            isDesktop(context) &&
                widget.initial == null &&
                widget.initialMinutes != null &&
                activeDays.isEmpty
            ? null
            : _finish,
        child: const Text('Ver prévia'),
      ),
    ];
    if (isDesktop(context)) {
      return Scaffold(
        body: DesktopPage(
          title: 'Configurar rotina',
          body: SingleChildScrollView(
            child: DesktopSplit(
              leading: AppPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: availability,
                ),
              ),
              trailing: AppPanel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: organization,
                ),
              ),
            ),
          ),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Configurar rotina')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            RitmoTokens.pageInset,
            12,
            RitmoTokens.pageInset,
            24,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [...availability, ...organization],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
