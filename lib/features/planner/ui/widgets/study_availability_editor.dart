import '../../../../app/layout/breakpoints.dart';
import '../../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../domain/availability.dart';

const availabilityWeekdays = [
  'Segunda-feira',
  'Terça-feira',
  'Quarta-feira',
  'Quinta-feira',
  'Sexta-feira',
  'Sábado',
  'Domingo',
];

const _shortWeekdays = ['Seg', 'Ter', 'Qua', 'Qui', 'Sex', 'Sáb', 'Dom'];

String _duration(int minutes) => switch ((minutes ~/ 60, minutes % 60)) {
  (0, final min) => '$min min',
  (final hours, 0) => '$hours h',
  (final hours, final min) => '$hours h $min',
};

Future<bool> confirmStudyAvailability(
  BuildContext context,
  List<int> dailyMinutes,
) async {
  final longDays = [
    for (final (day, minutes) in dailyMinutes.indexed)
      if (minutes >= highDailyAvailabilityMinutes) availabilityWeekdays[day],
  ];
  if (longDays.isEmpty) return true;
  return await showAppDialog<bool>(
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
      ) ??
      false;
}

class StudyAvailabilityEditor extends StatefulWidget {
  const StudyAvailabilityEditor({
    super.key,
    required this.initial,
    required this.onChanged,
    this.showErrors = false,
  });

  final List<int?> initial;
  final ValueChanged<List<int?>> onChanged;
  final bool showErrors;

  @override
  State<StudyAvailabilityEditor> createState() =>
      _StudyAvailabilityEditorState();
}

class _StudyAvailabilityEditorState extends State<StudyAvailabilityEditor> {
  late final List<TextEditingController> _fields = [
    for (final minutes in widget.initial)
      TextEditingController(text: minutes?.toString() ?? ''),
  ];
  late SimpleAvailability? _simple = simpleAvailabilityFrom(widget.initial);
  bool _paused = false;

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    super.dispose();
  }

  List<int?> get _detailed => [
    for (final field in _fields)
      _paused ? 0 : parseDailyAvailability(field.text),
  ];

  void _useDetailed() {
    for (final (day, minutes) in expandAvailability(_simple!).indexed) {
      _fields[day].text = '$minutes';
    }
    setState(() {
      _simple = null;
      _paused = false;
    });
  }

  void _setSimple(SimpleAvailability value) {
    setState(() => _simple = value);
    widget.onChanged(expandAvailability(value));
  }

  Future<void> _useSimple() async {
    final detailed = _detailed;
    final exact = simpleAvailabilityFrom(detailed);
    if (exact != null) {
      _setSimple(exact);
      return;
    }
    final suggested = detailed.where(studyDurationOptions.contains).firstOrNull;
    final minutes = suggested ?? 45;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        scrollable: true,
        title: const Text('Usar o mesmo tempo nos dias de estudo?'),
        content: Text(
          'Os dias de descanso continuam como estão. Os outros dias '
          'passam a ter ${_duration(minutes)} de estudo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Usar modo simples'),
          ),
        ],
      ),
    );
    if (!mounted || confirmed != true) return;
    _setSimple((
      minutes: minutes,
      restDays: {
        for (final (day, value) in detailed.indexed)
          if (value == 0) day,
      },
    ));
  }

  @override
  Widget build(BuildContext context) {
    final simple = _simple;
    final detailed = simple == null ? _detailed : null;
    Widget dailyField(int day, TextEditingController field) => Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: field,
        keyboardType: TextInputType.number,
        textInputAction: day == DateTime.daysPerWeek - 1
            ? TextInputAction.done
            : TextInputAction.next,
        decoration: InputDecoration(
          labelText: availabilityWeekdays[day],
          suffixText: 'min',
          errorText: widget.showErrors && detailed![day] == null
              ? 'Digite um número inteiro de 0 a $maximumDailyAvailabilityMinutes.'
              : null,
          errorMaxLines: 3,
        ),
        onChanged: (_) {
          setState(() {});
          widget.onChanged(_detailed);
        },
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (simple != null) ...[
          Text(
            'Dias de descanso',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final (day, label) in _shortWeekdays.indexed)
                Semantics(
                  label: availabilityWeekdays[day],
                  child: FilterChip(
                    label: Text(label),
                    selected: simple.restDays.contains(day),
                    materialTapTargetSize: MaterialTapTargetSize.padded,
                    onSelected: (selected) {
                      final rests = {...simple.restDays};
                      if (selected) {
                        rests.add(day);
                      } else {
                        rests.remove(day);
                      }
                      _setSimple((minutes: simple.minutes, restDays: rests));
                    },
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          InputDecorator(
            decoration: const InputDecoration(
              labelText: 'Tempo por dia de estudo',
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<int>(
                value: simple.minutes,
                isExpanded: true,
                items: [
                  for (final minutes in studyDurationOptions)
                    DropdownMenuItem(
                      value: minutes,
                      child: Text(_duration(minutes)),
                    ),
                ],
                onChanged: (minutes) {
                  if (minutes != null) {
                    _setSimple((minutes: minutes, restDays: simple.restDays));
                  }
                },
              ),
            ),
          ),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _useDetailed,
            child: const Text('Mais detalhes: ajustar dia a dia'),
          ),
        ] else ...[
          const Text('Informe os minutos de cada dia. Use 0 para descansar.'),
          TextButton(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _useSimple,
            child: const Text('Voltar para o modo simples'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Pausar toda a rotina'),
            subtitle: const Text('Zera o tempo de todos os dias.'),
            value: _paused,
            onChanged: (value) {
              setState(() => _paused = value);
              widget.onChanged(_detailed);
            },
          ),
          if (!_paused)
            if (isDesktop(context))
              LayoutBuilder(
                builder: (context, constraints) {
                  final width = constraints.maxWidth >= 360
                      ? (constraints.maxWidth - 12) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 12,
                    children: [
                      for (final (day, field) in _fields.indexed)
                        SizedBox(width: width, child: dailyField(day, field)),
                    ],
                  );
                },
              )
            else
              for (final (day, field) in _fields.indexed)
                dailyField(day, field),
        ],
      ],
    );
  }
}
