import '../../../app/layout/breakpoints.dart';
import '../../../app/widgets/app_dialog.dart';

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/icon_badge.dart';
import '../../../app/widgets/option_tile.dart';
import '../../../app/widgets/smooth_progress.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../core/actions/actions.dart';
import '../../account/domain/account.dart';
import '../../account/ui/account_screen.dart';
import '../../planner/domain/availability.dart';
import '../../planner/domain/plan_controller.dart';
import '../../planner/domain/study_profile.dart';
import '../../planner/ui/widgets/study_availability_editor.dart';
import '../../study/domain/session.dart';
import '../../study/ui/study_scope.dart';
import '../domain/goal.dart';
import '../domain/goal_controller.dart';
import '../domain/text_input.dart';
import 'goal_scope.dart';

import '../../catalog/data/catalog_asset.dart';
import '../../catalog/domain/exam_catalog.dart';
import '../../edital/domain/notice.dart';
import '../../edital/ui/widgets/notice_reader.dart';
import '../../edital/ui/widgets/notice_review.dart';

enum _Path { choose, list, area, pdf }

final examCatalogProvider = FutureProvider((ref) => loadExamCatalog());

///
/// Com [editing], abre direto no objetivo, sem "Pular", para o item
/// "Meu objetivo" do menu.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.onDone,
    this.editing = false,
    this.startWithPdf = false,
  }) : assert(!startWithPdf || editing);
  final VoidCallback onDone;
  final bool editing;
  final bool startWithPdf;

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

enum _DateChoice { later, date, noNotice }

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  int step = 0;
  List<int?>? _dailyMinutes;
  bool _showAvailabilityErrors = false;
  bool _goalSaved = false;

  int get _lastStep => widget.editing ? 3 : 4;

  _Path path = _Path.choose;
  GoalOrigin origin = GoalOrigin.manual;
  String? area, examId, hash;
  String query = '';
  bool? essay;
  final duration = TextEditingController();
  Notice? notice;
  int selected = 0;
  List<Subject> items = [];
  List<CatalogSubject> imports = [];
  Map<String, SubjectDraft> reviewedDrafts = {};
  final addedDrafts = <String, SubjectDraft>{};
  final levelOverrides = <String, SubjectLevel?>{};

  Map<String, SubjectDraft> get drafts => {...addedDrafts, ...reviewedDrafts};

  Map<String, SubjectOption> get subjectOptions => {
    for (final option in goals.subjects) option.id: option,
    for (final draft in drafts.entries)
      draft.key: draft.value.option(goals.subjects),
  };

  void _back() {
    if (busy) return;
    setState(() {
      if (step == 0) return;
      if (step == 1 && path != _Path.choose) {
        path = _Path.choose;
      } else if (step == 3 && origin == GoalOrigin.general) {
        step = 1;
      } else {
        _goalSaved = false;
        step--;
      }
    });
  }

  void _select(
    Goal g, {
    List<CatalogSubject> subjects = const [],
    Notice? review,
  }) {
    setState(() {
      errors = {};
      notice = review;
      imports = subjects;
      reviewedDrafts = {};
      addedDrafts.clear();
      levelOverrides.clear();
      items = [];
      levels.clear();
      board = null;
      otherBoard.clear();
      _populate(g);
      if (review != null) _role(0);
      step = 2;
    });
  }

  void _role(int index) {
    selected = index;
    final r = notice!.roles[index];
    role.text = r.name ?? '';
    essay = r.essay;
    duration.text = r.minutes?.toString() ?? '';
    items = List.of(r.subjects);
  }

  bool _prepare() {
    final subjects = notice == null
        ? imports.map((m) => SubjectDraft(m.name, m.topics, catalogId: m.id))
        : items.map((m) => SubjectDraft(m.name, m.topics));
    final next = <String, SubjectDraft>{};
    for (final draft in subjects) {
      final id = draft.option(goals.subjects).id;
      final previous = next[id];
      next[id] = previous == null
          ? draft
          : SubjectDraft(
              draft.name,
              {...previous.topics, ...draft.topics}.toList(),
              catalogId: draft.catalogId,
            );
    }
    if (next.values.any((draft) => draft.invalid)) {
      _message('Confira as matérias e os tópicos.');
      return false;
    }
    for (final id in reviewedDrafts.keys.where((id) => !next.containsKey(id))) {
      if (!levelOverrides.containsKey(id) ||
          (!addedDrafts.containsKey(id) &&
              !goals.subjects.any((s) => s.id == id))) {
        levels.remove(id);
      }
    }
    for (final id in next.keys) {
      if (levelOverrides.containsKey(id)) {
        if (levelOverrides[id] case final level?) levels[id] = level;
      } else {
        levels.putIfAbsent(
          id,
          () => goals.goal?.levels[id] ?? SubjectLevel.medium,
        );
      }
    }
    reviewedDrafts = next;
    return true;
  }

  void _general(CatalogArea? a, ExamCatalog catalog) {
    final ids = {
      if (a != null)
        for (final e in catalog.exams)
          if (e.area == a.id) ...e.subjects,
    };
    _select(
      Goal(exam: a?.name ?? 'Geral', source: GoalOrigin.general, area: a?.id),
      subjects: ids.map(catalog.subject).whereType<CatalogSubject>().toList(),
    );
    unawaited(_next());
  }

  List<Widget> _paths(TextTheme text) {
    final value = ref.watch(examCatalogProvider);
    final catalog = value.asData?.value ?? ExamCatalog.empty;
    final colors = Theme.of(context).colorScheme;
    Widget card(IconData icon, String label, VoidCallback action) => AppPanel(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      radius: RitmoTokens.optionRadius,
      onTap: busy ? null : action,
      child: Row(
        children: [
          IconBadge(icon, color: colors.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: text.titleSmall)),
          const Icon(Icons.chevron_right),
        ],
      ),
    );
    return [
      _title(text, 'O que você vai estudar?', switch (path) {
        _Path.choose => 'Escolha como começar. Você pode mudar depois.',
        _Path.list => 'Procure pelo órgão ou pelo cargo.',
        _Path.area => 'Escolha uma área ou estude no modo Geral.',
        _Path.pdf => 'Vamos ler e revisar o edital juntos.',
      }),
      ...switch (path) {
        _Path.choose => [
          card(
            Icons.search,
            'Um concurso da lista',
            () => setState(() {
              query = '';
              path = _Path.list;
            }),
          ),
          card(
            Icons.picture_as_pdf_outlined,
            'Tenho o edital (PDF)',
            () => setState(() => path = _Path.pdf),
          ),
          card(
            Icons.school_outlined,
            'Só estudando',
            () => setState(() => path = _Path.area),
          ),
        ],
        _Path.list => [
          TextField(
            decoration: const InputDecoration(labelText: 'Buscar concurso'),
            onChanged: (s) => setState(() => query = s),
          ),
          TextButton(
            onPressed: () => _select(const Goal(exam: '')),
            child: const Text('Não achei o meu'),
          ),
          if (value.isLoading) const LinearProgressIndicator(),
          for (final e in catalog.search(query))
            card(
              Icons.work_outline,
              e.title,
              () => _select(
                Goal(
                  exam: e.agency,
                  role: e.role,
                  board: e.latestBoard,
                  essay: e.essay,
                  source: GoalOrigin.catalog,
                  area: e.area,
                  catalogExamId: e.id,
                ),
                subjects: e.subjects
                    .map(catalog.subject)
                    .whereType<CatalogSubject>()
                    .toList(),
              ),
            ),
        ],
        _Path.area => [
          card(Icons.school, 'Geral', () => _general(null, catalog)),
          for (final a in catalog.areas)
            card(Icons.book_outlined, a.name, () => _general(a, catalog)),
        ],
        _Path.pdf => [
          NoticeReader(
            manual: () => _select(const Goal(exam: '')),
            general: () => _general(null, catalog),
            onRead: (n) => _select(
              Goal(
                exam: n.agency ?? n.exam ?? '',
                board: n.board,
                examDate: n.date,
                noticeHash: n.hash,
                source: GoalOrigin.edital,
              ),
              review: n,
            ),
          ),
        ],
      },
    ];
  }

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
    if (widget.startWithPdf) {
      step = 1;
      path = _Path.pdf;
      return;
    }
    if (widget.editing) step = g == null ? 1 : 2;
    if (g == null) return;
    _populate(g);
  }

  void _populate(Goal g) {
    origin = g.source;
    area = g.area;
    examId = g.catalogExamId;
    essay = g.essay;
    hash = g.noticeHash;
    duration.text = g.durationMinutes?.toString() ?? '';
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
    for (final c in [duration, name, exam, role, otherBoard, newSubject]) {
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
    'exam': ?nameProblem(
      exam.text,
      what: 'o concurso',
      min: origin == GoalOrigin.manual ? 3 : 2,
      max: origin == GoalOrigin.manual ? 120 : 200,
    ),
    if (_text(role) != null)
      'role': ?nameProblem(
        role.text,
        what: 'o cargo',
        min: origin == GoalOrigin.manual ? 3 : 2,
        max: origin == GoalOrigin.manual ? 120 : 200,
      ),
    if (board == '')
      'board': ?nameProblem(
        otherBoard.text,
        what: 'a banca',
        max: origin == GoalOrigin.manual ? 60 : 200,
      ),
    if (duration.text.isNotEmpty &&
        ((int.tryParse(duration.text) ?? 0) < 1 ||
            (int.tryParse(duration.text) ?? 0) > 1440))
      'duration': 'Use de 1 a 1440 minutos.',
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
    if (step == 2) {
      setState(() => errors = _goalErrors());
      if (errors.isNotEmpty || !_prepare()) return;
    }
    if (step < _lastStep) {
      setState(() {
        step++;
        if (!widget.editing && step == _lastStep) {
          _dailyMinutes ??=
              session.planner.latest?.routine.profile.dailyMinutes ??
              defaultDailyStudyMinutes;
        }
      });
      return;
    }
    final minutes = _dailyMinutes ?? defaultDailyStudyMinutes;
    if (!widget.editing && minutes.contains(null)) {
      setState(() => _showAvailabilityErrors = true);
      return;
    }

    setState(() => busy = true);
    try {
      if (!widget.editing &&
          !await confirmStudyAvailability(context, minutes.cast<int>())) {
        return;
      }
      if (!mounted) return;
      if (!_goalSaved) {
        final saved = await goals.save(
          Goal(
            source: origin,
            catalogExamId: examId,
            area: area,
            noticeHash: hash,
            essay: essay,
            durationMinutes: int.tryParse(duration.text),
            exam: exam.text,
            role: _text(role),
            board: board == '' ? _text(otherBoard) : board,
            examDate: dateChoice == _DateChoice.date ? examDate : null,
            noNotice: dateChoice == _DateChoice.noNotice,
            levels: Map.of(levels),
            draftSubjects: drafts,
          ),
        );
        if (!mounted) return;
        if (saved is ActionFailure) {
          _message(_error(saved));
          return;
        }
        _goalSaved = true;
      }
      if (!widget.editing) {
        final goal = goals.goal;
        if (goal == null ||
            !await _saveInitialPlan(goal, minutes.cast<int>())) {
          if (mounted) {
            _message('Não consegui montar seu cronograma. Tente de novo.');
          }
          return;
        }
        if (!mounted) return;
        final finished = await goals.finish(OnboardingOutcome.done);
        if (!mounted) return;
        if (finished is ActionFailure) {
          _message(_error(finished));
          return;
        }
      }
      widget.onDone();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> _saveInitialPlan(Goal goal, List<int> minutes) async {
    final planner = session.planner;
    await planner.load(goal);
    if (!mounted || planner.failed) return false;
    final inventory = goal.levels.isEmpty
        ? null
        : await planner.inventory(goal);
    if (!mounted || inventory == null && goal.levels.isNotEmpty) return false;
    final proposal = buildPlan(
      goal: goal,
      routine: (
        profile: StudyProfile(dailyMinutes: minutes),
        fixedWeekdays: const {},
        reviewOnly: false,
      ),
      now: session.now(),
      inventory: inventory ?? const {},
      previous: planner.latest,
      history: planner.allBlocks,
    );
    return planner.save(goal, proposal.plan, planner.revision);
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
      initialDate:
          examDate != null &&
              !examDate!.isBefore(today) &&
              !examDate!.isAfter(today.add(const Duration(days: 365 * 5)))
          ? examDate
          : today.add(const Duration(days: 90)),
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
    final typed = await showAppDialog<String>(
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
    if (!mounted) return;
    if (nameProblem(typed, what: 'a matéria', max: 60) case final error?) {
      return _message(error);
    }
    final draft = SubjectDraft(cleanText(typed), const []);
    final id = draft.option(subjectOptions.values).id;
    if (subjectOptions.containsKey(id)) {
      return _message('Essa matéria já existe.');
    }
    setState(() {
      addedDrafts[id] = draft;
      _chooseLevel(id, SubjectLevel.medium);
    });
  }

  void _chooseLevel(String id, SubjectLevel? level) {
    levelOverrides[id] = level;
    if (level == null) {
      levels.remove(id);
    } else {
      levels[id] = level;
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final colors = Theme.of(context).colorScheme;
    final first = widget.editing ? 1 : 0;
    final atStart = step == first && path == _Path.choose;
    final canGo = step != 2 || exam.text.trim().isNotEmpty;
    return PopScope(
      canPop: atStart,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: isDesktop(context) ? 760 : 620,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isDesktop(context))
                    Padding(
                      padding: const EdgeInsets.all(RitmoTokens.sectionGap),
                      child: Text(
                        widget.editing ? 'Meu objetivo' : 'Primeiro acesso',
                        textAlign: TextAlign.center,
                        style: text.headlineMedium,
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 4, 8, 0),
                    child: Row(
                      children: [
                        if (atStart && !widget.editing)
                          const SizedBox(width: RitmoTokens.minimumTapSize)
                        else
                          IconButton(
                            tooltip: atStart ? 'Fechar' : 'Voltar',
                            onPressed: atStart
                                ? () => Navigator.maybePop(context)
                                : _back,
                            icon: Icon(
                              atStart ? Icons.close : Icons.arrow_back,
                            ),
                          ),
                        if (!widget.editing)
                          Expanded(
                            child: Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: busy ? null : _skip,
                                child: const Text('Pular por enquanto'),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: RitmoTokens.pageInset,
                    ),
                    child: Semantics(
                      label: 'Etapa ${step + 1} de ${_lastStep + 1}',
                      child: SmoothProgress((step + 1) / (_lastStep + 1)),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      key: ValueKey((step, path)),
                      padding: const EdgeInsets.fromLTRB(
                        RitmoTokens.pageInset,
                        RitmoTokens.sectionGap,
                        RitmoTokens.pageInset,
                        RitmoTokens.sectionGap,
                      ),
                      children: [
                        Text(
                          'Etapa ${step + 1} de ${_lastStep + 1}',
                          style: text.labelLarge?.copyWith(
                            color: colors.primary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ...switch (step) {
                          0 => _you(text, colors),
                          1 => _paths(text),
                          2 => _goal(text, colors),
                          3 => _knowledge(text, colors),
                          _ => [
                            Text('Tempo de estudo', style: text.headlineSmall),
                            const SizedBox(height: 16),
                            StudyAvailabilityEditor(
                              initial:
                                  _dailyMinutes ?? defaultDailyStudyMinutes,
                              showErrors: _showAvailabilityErrors,
                              onChanged: (value) => _dailyMinutes = value,
                            ),
                          ],
                        },
                      ],
                    ),
                  ),
                  if (step != 1)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        RitmoTokens.pageInset,
                        8,
                        RitmoTokens.pageInset,
                        RitmoTokens.pageInset,
                      ),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(
                          minHeight: RitmoTokens.actionHeight,
                        ),
                        child: FilledButton(
                          onPressed: busy || !canGo ? null : _next,
                          child: Text(
                            busy
                                ? 'Salvando…'
                                : step < _lastStep
                                ? 'Continuar'
                                : 'Concluir',
                          ),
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
    padding: const EdgeInsets.only(bottom: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: text.headlineSmall),
        const SizedBox(height: 8),
        Text(hint, style: text.bodyMedium),
      ],
    ),
  );

  Widget _label(TextTheme text, String label) => Padding(
    padding: const EdgeInsets.only(top: 24, bottom: 8),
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
      notice == null ? 'Confirme seu objetivo' : 'Passo 6 de 6 · Revisão',
      notice == null
          ? 'Você pode preencher cargo, banca e data depois.'
          : 'Confira os dados antes de continuar. A IA pode errar.',
    ),
    if (notice case final n?) ...[
      if (n.roles.length > 1) ...[
        _label(text, 'Escolha o cargo'),
        for (final (i, r) in n.roles.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OptionTile(
              leading: IconBadge(Icons.work_outline, color: colors.primary),
              state: i == selected ? OptionState.selected : OptionState.neutral,
              onTap: () => setState(() => _role(i)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(r.name ?? 'Cargo ${i + 1}'),
                  if (n.check(r.name)) const Text('Confira'),
                ],
              ),
            ),
          ),
      ],
      if (n.check(n.agency)) const Text('Órgão · confira'),
      if (n.check(n.roles[selected].name)) const Text('Cargo · confira'),
      if (n.check(n.board)) const Text('Banca · confira'),
    ],
    TextField(
      controller: exam,
      textCapitalization: TextCapitalization.sentences,
      maxLength: origin == GoalOrigin.manual ? 120 : 200,
      decoration: InputDecoration(
        labelText: origin == GoalOrigin.general
            ? 'Área'
            : origin == GoalOrigin.edital
            ? 'Órgão'
            : 'Concurso',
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
      maxLength: origin == GoalOrigin.manual ? 120 : 200,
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
          maxLength: origin == GoalOrigin.manual ? 60 : 200,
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
    if (origin == GoalOrigin.edital) ...[
      _label(text, 'Redação'),
      Wrap(
        spacing: 8,
        children: [
          _choice('Sim', essay == true, () => essay = true),
          _choice('Não', essay == false, () => essay = false),
          _choice('Preencher depois', essay == null, () => essay = null),
        ],
      ),
      TextField(
        controller: duration,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'Duração em minutos',
          errorText: errors['duration'],
        ),
      ),
      if (notice case final n?)
        NoticeReview(key: ValueKey(selected), notice: n, items: items),
    ],
  ];

  List<Widget> _knowledge(TextTheme text, ColorScheme colors) => [
    _title(
      text,
      'Quais matérias caem e como você está em cada uma?',
      'Marque as matérias da sua prova. Dá para mudar depois em "Meu objetivo".',
    ),
    for (final s in subjectOptions.values) ...[
      CheckboxListTile(
        contentPadding: EdgeInsets.zero,
        controlAffinity: ListTileControlAffinity.leading,
        value: levels.containsKey(s.id),
        title: Text(s.name),
        onChanged: (on) => setState(
          () => _chooseLevel(s.id, on == true ? SubjectLevel.medium : null),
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
                _choice(l.label, level == l, () => _chooseLevel(s.id, l)),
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
