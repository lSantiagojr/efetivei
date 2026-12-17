import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/app_panel.dart';

import '../domain/availability.dart';
import '../domain/plan_routine.dart';
import '../domain/study_profile.dart';

const _weekdays = [
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo',
];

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
  const PlanSetupScreen({super.key, required this.subjects, this.initial});

  final Map<String, String> subjects;
  final PlanRoutine? initial;

  @override
  State<PlanSetupScreen> createState() => _PlanSetupScreenState();
}

class _PlanSetupScreenState extends State<PlanSetupScreen> {
  final _availabilityHeading = GlobalKey();
  final _scheduleHeading = GlobalKey();
  final _fixedWeekdays = <int, Set<String>>{};
  late final List<TextEditingController> _minutes;
  late ScheduleMode _schedule;
  late StudyFocus _focus;
  late bool _paused, _interleave, _spacedReview, _reviewOnly;
  bool _showErrors = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    final strategy = initial?.profile.strategy ?? const StudyStrategy();
    final dailyMinutes = initial?.profile.dailyMinutes;
    _minutes = List.generate(
      _weekdays.length,
      (index) => TextEditingController(
        text: '${dailyMinutes?[index] ?? (index < 5 ? 45 : 0)}',
      ),
    );
    for (final entry
        in initial?.fixedWeekdays.entries ??
            const <MapEntry<int, List<String>>>[]) {
      _fixedWeekdays[entry.key] = entry.value
          .where(widget.subjects.containsKey)
          .toSet();
    }
    _paused = dailyMinutes?.every((value) => value == 0) ?? false;
    _schedule = strategy.schedule;
    _focus = strategy.focus;
    _interleave = strategy.interleave;
    _spacedReview = strategy.spacedReview;
    _reviewOnly = initial?.reviewOnly ?? false;
  }

  @override
  void dispose() {
    for (final controller in _minutes) {
      controller.dispose();
    }
    super.dispose();
  }

  int? _parseMinutes(String text) {
    final value = int.tryParse(text.trim(), radix: 10);
    return value != null && value >= 0 && value <= 1440 ? value : null;
  }

  List<int?> get _dailyMinutes => [
    for (final controller in _minutes)
      _paused ? 0 : _parseMinutes(controller.text),
  ];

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
    final longDays = [
      for (final (index, minutes) in routine.profile.dailyMinutes.indexed)
        if (minutes >= highDailyAvailabilityMinutes) _weekdays[index],
    ];
    if (longDays.isNotEmpty) {
      final confirmed = await showDialog<bool>(
        context: context,
        animationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        builder: (context) => AlertDialog(
          scrollable: true,
          title: const Text('Confirmar disponibilidade?'),
          content: Text(
            'Você informou 10 h ou mais para estes dias: '
            '${longDays.join(', ')}. Confira se os minutos estão certos.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Ajustar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Manter horários'),
            ),
          ],
        ),
      );
      if (!mounted || confirmed != true) return;
    }
    Navigator.pop<PlanRoutine>(context, routine);
  }

  String _weeklySummary(List<int?> dailyMinutes) {
    if (dailyMinutes.contains(null)) {
      return 'Preencha os minutos de todos os dias para ver o total.';
    }
    final minutes = dailyMinutes.cast<int>();
    final total = minutes.fold(0, (sum, day) => sum + day);
    if (total == 0) return 'Pausa total · 0 min na semana';
    final rests = minutes.where((day) => day == 0).length;
    final restLabel = rests == 1 ? 'dia de descanso' : 'dias de descanso';
    return '$total min na semana · $rests $restLabel';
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
      title: Text(_weekdays[day - 1]),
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
    final activeDays = [
      for (final (index, minutes) in dailyMinutes.indexed)
        if ((minutes ?? 0) > 0) index + 1,
    ];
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
                children: [
                  _heading('Tempo de estudo', key: _availabilityHeading),
                  const SizedBox(height: 8),
                  const Text(
                    'Informe os minutos de cada dia. Use 0 para descansar.',
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Pausar toda a rotina'),
                    subtitle: const Text('Zera o tempo de todos os dias.'),
                    value: _paused,
                    onChanged: (value) => setState(() => _paused = value),
                  ),
                  if (!_paused)
                    for (final (index, controller) in _minutes.indexed)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextField(
                          controller: controller,
                          keyboardType: TextInputType.number,
                          textInputAction: index == _weekdays.length - 1
                              ? TextInputAction.done
                              : TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: _weekdays[index],
                            suffixText: 'min',
                            errorText:
                                _showErrors && dailyMinutes[index] == null
                                ? 'Digite um número inteiro de 0 a 1440.'
                                : null,
                            errorMaxLines: 3,
                          ),
                          onChanged: (_) => setState(() {}),
                        ),
                      ),
                  Text(_weeklySummary(dailyMinutes)),
                  const SizedBox(height: 24),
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
                  if (_schedule == ScheduleMode.fixed &&
                      widget.subjects.isNotEmpty)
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
                    subtitle: const Text(
                      'Espalhe as revisões entre as matérias do dia.',
                    ),
                    value: _interleave,
                    onChanged: (value) => setState(() => _interleave = value),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Revisões automáticas'),
                    subtitle: const Text(
                      'Inclua cartões e assuntos com erros no treino.',
                    ),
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
                    onPressed: _finish,
                    child: const Text('Ver prévia'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
