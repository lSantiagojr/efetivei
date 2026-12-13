import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../core/actions/actions.dart';
import '../../account/domain/account.dart';
import '../../account/ui/account_screen.dart';
import '../../study/domain/session.dart';
import '../../study/ui/study_scope.dart';
import '../domain/goal.dart';
import '../domain/goal_controller.dart';
import '../domain/text_input.dart';
import 'goal_scope.dart';

/// Primeiro acesso em 3 etapas: você, objetivo e conhecimentos.
///
/// Com [editing], abre direto no objetivo, sem "Pular", para o item
/// "Meu objetivo" do menu.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.editing = false,
  });
  final VoidCallback onDone;
  final bool editing;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

enum _DateChoice { later, date, noNotice }

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  late int step = widget.editing ? 1 : 0;
  final name = TextEditingController(),
      exam = TextEditingController(),
      role = TextEditingController(),
      otherBoard = TextEditingController(),
      newSubject = TextEditingController();
  bool nameTouched = false, busy = false, loaded = false;

  /// Erros por campo da etapa 2, mostrados embaixo de cada um.
  Map<String, String> errors = const {};

  /// `null` = preencher depois; `''` = outra banca (texto livre).
  String? board;
  _DateChoice dateChoice = _DateChoice.later;
  DateTime? examDate;
  final levels = <String, SubjectLevel>{};
  late Session session;
  late GoalController goals;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    session = StudyScope.of(context);
    goals = GoalScope.of(context);
    if (!nameTouched && session.hasOwnName) name.text = session.name;
    if (loaded) return;
    loaded = true;
    final g = goals.goal;
    if (g == null) return;
    exam.text = g.exam;
    role.text = g.role ?? '';
    if (g.board != null) {
      board = commonBoards.contains(g.board) ? g.board : '';
      if (board == '') otherBoard.text = g.board!;
    }
    examDate = g.examDate;
    dateChoice = g.examDate != null
        ? _DateChoice.date
        : g.noNotice
        ? _DateChoice.noNotice
        : _DateChoice.later;
    levels.addAll(g.levels);
  }

  @override
  void dispose() {
    for (final c in [name, exam, role, otherBoard, newSubject]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _text(TextEditingController c) =>
      c.text.trim().isEmpty ? null : c.text.trim();

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  String _error(ActionResult<Object?> r) => switch (r) {
    ActionFailure(error: ValidationError(:final issues)) =>
      issues.first.message,
    _ => 'Não foi possível salvar. Tente de novo.',
  };

  Future<void> _skip() async {
    setState(() => busy = true);
    await goals.finish(OnboardingOutcome.skipped);
    if (mounted) widget.onDone();
  }

  Map<String, String> _goalErrors() => {
    'exam': ?nameProblem(exam.text, what: 'o concurso', min: 3),
    if (_text(role) != null)
      'role': ?nameProblem(role.text, what: 'o cargo', min: 3),
    if (board == '')
      'board': ?nameProblem(otherBoard.text, what: 'a banca', max: 60),
  };

  Future<void> _next() async {
    if (step == 0) {
      final typed = cleanText(name.text);
      if (typed.isNotEmpty && typed != session.name) {
        if (nameProblem(typed, what: 'seu nome', max: 60) case final p?) {
          return _message(p);
        }
        session.profile(typed, session.avatar);
      }
    }
    if (step == 1) {
      setState(() => errors = _goalErrors());
      if (errors.isNotEmpty) return;
    }
    if (step < 2) return setState(() => step++);
    setState(() => busy = true);
    final saved = await goals.save(
      Goal(
        exam: exam.text,
        role: _text(role),
        board: board == '' ? _text(otherBoard) : board,
        examDate: dateChoice == _DateChoice.date ? examDate : null,
        noNotice: dateChoice == _DateChoice.noNotice,
        levels: Map.of(levels),
      ),
    );
    if (saved is ActionFailure) {
      if (mounted) {
        setState(() => busy = false);
        _message(_error(saved));
      }
      return;
    }
    if (!widget.editing) await goals.finish(OnboardingOutcome.done);
    if (mounted) widget.onDone();
  }

  Future<void> _google(Account account) async {
    final result = await loginAction(account)
        .run((step: LoginStep.google, email: '', code: ''));
    if (result is ActionFailure && mounted) {
      _message('Não foi possível entrar com o Google agora.');
    }
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(session.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: examDate ?? today.add(const Duration(days: 90)),
      firstDate: today,
      lastDate: today.add(const Duration(days: 365 * 5)),
      helpText: 'Data da prova',
    );
    if (picked != null) {
      setState(() {
        examDate = picked;
        dateChoice = _DateChoice.date;
      });
    }
  }

  Future<void> _addSubject() async {
    newSubject.clear();
    final typed = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Nova matéria'),
        content: TextField(
          controller: newSubject,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Nome da matéria'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, newSubject.text),
            child: const Text('Adicionar'),
          ),
        ],
      ),
    );
    if (typed == null) return;
    final result = await goals.addSubject(typed);
    if (!mounted) return;
    switch (result) {
      case ActionSuccess(value: final SubjectOption s):
        setState(() => levels[s.id] = SubjectLevel.medium);
      default:
        _message(_error(result));
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final first = widget.editing ? 1 : 0;
    final canGo = step != 1 || exam.text.trim().isNotEmpty;
    return PopScope(
      canPop: step == first,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) setState(() => step--);
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: [
                        if (step == first && !widget.editing)
                          const SizedBox(width: RitmoTokens.minimumTapSize)
                        else
                          IconButton(
                            tooltip: step == first ? 'Fechar' : 'Voltar',
                            onPressed: step == first
                                ? () => Navigator.maybePop(context)
                                : () => setState(() => step--),
                            icon: Icon(
                              step == first ? Icons.close : Icons.arrow_back,
                            ),
                          ),
                        const Spacer(),
                        if (!widget.editing)
                          Flexible(
                            child: TextButton(
                              onPressed: busy ? null : _skip,
                              child: const Text(
                                'Pular por enquanto',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          )
                        else
                          const SizedBox(width: 12),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: RitmoTokens.pageInset,
                    ),
                    child: Semantics(
                      label: 'Etapa ${step + 1} de 3',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(99),
                        child: LinearProgressIndicator(
                          value: (step + 1) / 3,
                          minHeight: RitmoTokens.progressHeight,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey(step),
                      padding: const EdgeInsets.fromLTRB(
                        RitmoTokens.pageInset,
                        RitmoTokens.sectionGap,
                        RitmoTokens.pageInset,
                        RitmoTokens.sectionGap,
                      ),
                      children: [
                        Text(
                          'Etapa ${step + 1} de 3',
                          style: text.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        ...switch (step) {
                          0 => _you(text, colors),
                          1 => _goal(text, colors),
                          _ => _knowledge(text, colors),
                        },
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(
                      RitmoTokens.pageInset,
                      8,
                      RitmoTokens.pageInset,
                      RitmoTokens.pageInset,
                    ),
                    child: SizedBox(
                      height: RitmoTokens.actionHeight,
                      child: FilledButton(
                        onPressed: busy || !canGo ? null : _next,
                        child: Text(step < 2 ? 'Continuar' : 'Concluir'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _title(TextTheme text, String title, String hint) => Padding(
    padding: const EdgeInsets.only(bottom: RitmoTokens.sectionGap),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.headlineSmall),
        const SizedBox(height: 6),
        Text(hint, style: text.bodyMedium),
      ],
    ),
  );

  Widget _label(TextTheme text, String label) => Padding(
    padding: const EdgeInsets.only(top: RitmoTokens.sectionGap, bottom: 8),
    child: Text(label, style: text.titleSmall),
  );

  List<Widget> _you(TextTheme text, ColorScheme colors) {
    final account = ref.watch(accountProvider);
    return [
      _title(
        text,
        'Como podemos te chamar?',
        'Você estuda sem conta. A conta serve só para amigos e salas.',
      ),
      TextField(
        controller: name,
        maxLength: 60,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
          labelText: 'Seu nome',
          border: OutlineInputBorder(),
          counterText: '',
        ),
        onChanged: (_) => nameTouched = true,
      ),
      if (account != null && account.googleEnabled && account.email == null)
        Padding(
          padding: const EdgeInsets.only(top: RitmoTokens.sectionGap),
          child: OutlinedButton.icon(
            onPressed: () => unawaited(_google(account)),
            icon: const Icon(Icons.login),
            label: const Text('Entrar com Google (opcional)'),
          ),
        ),
    ];
  }

  Widget _choice(String label, bool selected, VoidCallback onTap) => ChoiceChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => setState(onTap),
  );

  List<Widget> _goal(TextTheme text, ColorScheme colors) => [
    _title(
      text,
      'O que você vai estudar?',
      'Só o concurso é obrigatório. O resto pode ficar para depois: o app '
          'pergunta de novo quando precisar.',
    ),
    TextField(
      controller: exam,
      textCapitalization: TextCapitalization.sentences,
      maxLength: 120,
      decoration: InputDecoration(
        labelText: 'Concurso',
        hintText: 'Ex.: TRT 2ª Região, Polícia Civil, INSS',
        border: const OutlineInputBorder(),
        errorText: errors['exam'],
        counterText: '',
      ),
      onChanged: (_) => setState(() {}),
    ),
    const SizedBox(height: RitmoTokens.columnGap),
    TextField(
      controller: role,
      textCapitalization: TextCapitalization.sentences,
      maxLength: 120,
      decoration: InputDecoration(
        labelText: 'Cargo (opcional)',
        border: const OutlineInputBorder(),
        errorText: errors['role'],
        counterText: '',
      ),
    ),
    _label(text, 'Banca'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final b in commonBoards) _choice(b, board == b, () => board = b),
        _choice('Outra', board == '', () => board = ''),
        _choice('Preencher depois', board == null, () => board = null),
      ],
    ),
    if (board == '')
      Padding(
        padding: const EdgeInsets.only(top: RitmoTokens.columnGap),
        child: TextField(
          controller: otherBoard,
          maxLength: 60,
          decoration: InputDecoration(
            labelText: 'Nome da banca',
            border: const OutlineInputBorder(),
            errorText: errors['board'],
            counterText: '',
          ),
        ),
      ),
    _label(text, 'Data da prova'),
    Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        ChoiceChip(
          avatar: const Icon(Icons.event_outlined, size: 18),
          label: Text(
            dateChoice == _DateChoice.date && examDate != null
                ? MaterialLocalizations.of(context).formatShortDate(examDate!)
                : 'Escolher data',
          ),
          selected: dateChoice == _DateChoice.date,
          onSelected: (_) => unawaited(_pickDate()),
        ),
        _choice(
          'Ainda sem edital',
          dateChoice == _DateChoice.noNotice,
          () => dateChoice = _DateChoice.noNotice,
        ),
        _choice(
          'Preencher depois',
          dateChoice == _DateChoice.later,
          () => dateChoice = _DateChoice.later,
        ),
      ],
    ),
  ];

  List<Widget> _knowledge(TextTheme text, ColorScheme colors) => [
    _title(
      text,
      'Quais matérias caem e como você está em cada uma?',
      'Marque as matérias da sua prova. Dá para mudar depois em "Meu objetivo".',
    ),
    for (final s in goals.subjects) ...[
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: levels.containsKey(s.id),
        title: Text(s.name),
        onChanged: (on) => setState(
          () => on == true
              ? levels[s.id] = SubjectLevel.medium
              : levels.remove(s.id),
        ),
      ),
      if (levels[s.id] case final level?)
        Padding(
          padding: const EdgeInsets.only(left: 12, bottom: 10),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final l in SubjectLevel.values)
                _choice(l.label, level == l, () => levels[s.id] = l),
            ],
          ),
        ),
    ],
    const SizedBox(height: 8),
    Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        onPressed: busy ? null : () => unawaited(_addSubject()),
        icon: const Icon(Icons.add),
        label: const Text('Adicionar matéria'),
      ),
    ),
  ];
}
