import '../../../app/widgets/app_dialog.dart';
import '../../../app/layout/breakpoints.dart';
import '../../../app/layout/desktop_page.dart';
import '../../../app/layout/desktop_split.dart';
import '../../../app/layout/desktop_navigation.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/action_button.dart';
import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/option_tile.dart';

import '../../../core/actions/actions.dart';
import '../../catalog/domain/exam_catalog.dart';
import '../../goal/domain/goal.dart';
import '../../goal/ui/goal_prompt.dart';
import '../../goal/ui/goal_scope.dart';
import '../../planner/data/local_planning.dart';
import '../../questions/data/practice_store.dart';
import '../../study/ui/study_scope.dart';
import '../domain/exam_paper.dart';
import '../domain/mock_builder.dart';
import '../domain/mock_exam.dart';
import 'mock_exam_screen.dart';
import 'mock_format.dart';
import 'mock_result_screen.dart';
import 'mock_services.dart';

enum _Path { custom, real }

const _customKinds = [
  MockKind.diagnostic,
  MockKind.mini,
  MockKind.full,
  MockKind.weak,
];

const _kindHints = {
  MockKind.diagnostic: 'Mostra por onde começar.',
  MockKind.mini: 'Curto, para encaixar no dia.',
  MockKind.full: 'Treino de prova inteira, com tempo.',
  MockKind.weak: 'Só o que você mais erra.',
};

/// Porta de entrada do simulado: continuar, montar, escolher uma prova real
/// ou rever o histórico. [planBlock] e [minutes] vêm do cronograma.
class MockHubScreen extends StatefulWidget {
  const MockHubScreen({
    super.key,
    this.planBlock,
    this.minutes,
    this.initial,
    this.onFinished,
    this.services = const MockServices(),
  });
  final String? planBlock;
  final int? minutes;
  final MockKind? initial;
  final ValueChanged<MockSession>? onFinished;
  final MockServices services;

  @override
  State<MockHubScreen> createState() => _MockHubScreenState();
}

class _MockHubScreenState extends State<MockHubScreen> {
  late final ActionRegistry _registry;
  late final DateTime Function() _now;
  late final int _seed;
  bool _ready = false, _failed = false, _starting = false;
  List<MockSession> _sessions = const [];
  List<ExamPaper> _papers = const [];
  PracticeSnapshot? _bank;
  ExamCatalog _catalog = ExamCatalog.empty;
  MockAdvice? _advice;
  _Path _path = _Path.custom;
  MockKind _kind = MockKind.mini;
  ExamPaper? _paper;
  int? _paperYear;
  String? _paperBoard;
  MockDraft? _preview;
  bool _previewFailed = false;
  Goal? _goal;
  bool _initialized = false;

  MockSession? get _open => _sessions.where((s) => !s.finished).firstOrNull;
  List<MockSession> get _history => [
    for (final s in _sessions)
      if (s.finished) s,
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final scope = StudyScope.of(context);
    final goal = GoalScope.of(context).goal;
    if (!_initialized) {
      _initialized = true;
      _registry = scope.registry;
      _now = scope.now;
      _seed = scope.random.nextInt(1 << 30);
      _goal = goal;
      _load();
    } else if (!identical(goal, _goal)) {
      _goal = goal;
      _refresh();
    }
  }

  Future<void> _load() async {
    setState(() {
      _ready = false;
      _failed = false;
    });
    final ActionResult<Object?> list, bank;
    final ExamCatalog catalog;
    final List<ExamPaper> papers;
    try {
      list = await _registry.run('mock.list', true);
      bank = await _registry.run('practice.open', true);
      catalog = await widget.services.loadCatalog();
      papers = await readPapers(widget.services);
    } on Object {
      if (mounted) {
        setState(() {
          _ready = true;
          _failed = true;
        });
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _ready = true;
      _failed = list is! ActionSuccess || bank is! ActionSuccess;
      if (list case ActionSuccess(:final value)) {
        _sessions = value as List<MockSession>;
      }
      if (bank case ActionSuccess(:final value)) {
        _bank = value as PracticeSnapshot;
      }
      _catalog = catalog;
      _papers = papers;
      if (isDesktop(context)) {
        if (!papers.any((paper) => paper.year == _paperYear)) _paperYear = null;
        if (!papers.any((paper) => paper.board == _paperBoard)) {
          _paperBoard = null;
        }
        final visible = _visiblePapers;
        _paper =
            visible.where((paper) => paper.id == _paper?.id).firstOrNull ??
            visible.firstOrNull;
      } else if (_paper == null && papers.isNotEmpty) {
        _paper = papers.first;
      }
      _advise();
      if (widget.initial == MockKind.real) {
        // Só na abertura: depois vale o caminho que a pessoa escolheu.
        if (!_pickedKind) _path = _Path.real;
        _pickedKind = true;
      } else if (!_pickedKind) {
        _kind = widget.initial ?? _advice?.kind ?? MockKind.mini;
        _pickedKind = widget.initial != null || _advice != null;
      }
      _refresh(notify: false);
    });
  }

  bool _pickedKind = false;

  Map<String, List<String>> _links(Goal goal) {
    final goals = GoalScope.of(context);
    return bankSubjects(
      goal,
      _catalog,
      customNames: {
        for (final id in goal.levels.keys) id: goals.subjectName(id),
      },
    );
  }

  void _advise() {
    final goal = _goal, bank = _bank;
    _advice = null;
    if (goal == null || bank == null) return;
    try {
      _advice = widget.services.suggest(
        goal: goal,
        subjects: _links(goal),
        bank: bank,
        history: _history,
        today: _now(),
      );
    } on Object {
      _advice = null;
    }
  }

  void _refresh({bool notify = true}) {
    void compute() {
      _preview = null;
      _previewFailed = false;
      final goal = _goal, bank = _bank;
      if (bank == null) return;
      try {
        if (_path == _Path.real) {
          final paper = _paper;
          if (paper != null) {
            _preview = widget.services.paperToDraft(paper, bank, goal: goal);
          }
        } else if (goal != null) {
          _preview = widget.services.build(
            kind: _kind,
            goal: goal,
            subjects: _links(goal),
            bank: bank,
            catalog: _catalog,
            seed: _seed,
            minutes: widget.minutes,
          );
        }
      } on Object {
        _previewFailed = true;
      }
    }

    if (notify) {
      setState(compute);
    } else {
      compute();
    }
  }

  String _problem(ActionResult<Object?> result) => switch (result) {
    ActionFailure(error: final RuleError e) => e.message,
    _ => 'Não foi possível concluir. Tente novamente.',
  };

  void _tell(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  /// O bloco do cronograma só é concluído pelo tipo de simulado que ele pede;
  /// a prova real vale como simulado completo.
  bool _fitsPlan(MockKind kind) =>
      kind == widget.initial ||
      widget.initial == MockKind.full && kind == MockKind.real;

  Future<void> _start() async {
    final base = _preview;
    if (base == null || _starting) return;
    setState(() => _starting = true);
    final draft = widget.planBlock == null || !_fitsPlan(base.kind)
        ? base
        : base.forPlan(widget.planBlock);
    final result = await _registry.run('mock.start', draft);
    if (!mounted) return;
    setState(() => _starting = false);
    if (result case ActionSuccess(:final value)) {
      await Navigator.of(context, rootNavigator: isDesktop(context)).push(
        MaterialPageRoute<void>(
          builder: (_) => MockExamScreen(
            session: value as MockSession,
            onFinished: widget.onFinished,
          ),
        ),
      );
      if (mounted) _load();
    } else {
      _tell(_problem(result));
      _load();
    }
  }

  Future<void> _resume(MockSession session) async {
    await Navigator.of(context, rootNavigator: isDesktop(context)).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            MockExamScreen(session: session, onFinished: widget.onFinished),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _discard(MockSession session) async {
    final yes = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Descartar o simulado?'),
        content: const Text(
          'As respostas dele serão perdidas e não entram no seu plano.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Manter'),
          ),
          ActionButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Descartar'),
          ),
        ],
      ),
    );
    if (yes != true || !mounted) return;
    final result = await _registry.run('mock.discard', session.id);
    if (!mounted) return;
    if (result is! ActionSuccess) _tell(_problem(result));
    _load();
  }

  static String _duration(int minutes) {
    if (minutes < 60) return '$minutes min';
    final m = minutes % 60;
    return '${minutes ~/ 60} h${m == 0 ? '' : ' ${m.toString().padLeft(2, '0')} min'}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final desktop = isDesktop(context);
    final body = !_ready
        ? const Center(child: CircularProgressIndicator())
        : _failed
        ? Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('Não foi possível abrir os simulados.'),
                  const SizedBox(height: 12),
                  ActionButton(
                    onPressed: _load,
                    child: const Text('Tentar novamente'),
                  ),
                ],
              ),
            ),
          )
        : desktop
        ? _desktopBody(theme)
        : Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(
                  RitmoTokens.pageInset,
                  12,
                  RitmoTokens.pageInset,
                  24,
                ),
                children: _body(theme),
              ),
            ),
          );
    return Scaffold(
      appBar: desktop ? null : AppBar(title: const Text('Simulado')),
      body: SafeArea(
        child: desktop
            ? DesktopPage(
                title: 'Simulado',
                actions: [
                  if (context
                              .getInheritedWidgetOfExactType<
                                DesktopNavigation
                              >()
                              ?.navigatorKey
                              .currentState !=
                          Navigator.of(context) &&
                      Navigator.canPop(context))
                    TextButton.icon(
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back),
                      label: const Text('Voltar'),
                    ),
                ],
                body: body,
              )
            : body,
      ),
    );
  }

  Widget _desktopBody(ThemeData theme) {
    final open = _open;
    return ListView(
      children: [
        if (open != null) _openCard(theme, open),
        DesktopSplit(
          leading: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _choices(theme),
          ),
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _setupSummary(theme),
          ),
        ),
        if (_history.isNotEmpty)
          ..._historyList(theme)
        else
          AppPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Histórico de simulados',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                const Text(
                  'Seu primeiro simulado concluído aparece aqui com o resultado e a revisão dos erros.',
                ),
              ],
            ),
          ),
      ],
    );
  }

  List<Widget> _body(ThemeData theme) {
    final open = _open;
    return [
      if (open != null) _openCard(theme, open),
      ..._choices(theme),
      ..._setupSummary(theme),
      if (_history.isNotEmpty) ..._historyList(theme),
    ];
  }

  List<Widget> _choices(ThemeData theme) => [
    Text('Escolha o caminho', style: theme.textTheme.titleMedium),
    const SizedBox(height: 8),
    _pathTile(_Path.custom, Icons.tune, 'Personalizado'),
    _pathTile(_Path.real, Icons.description_outlined, 'Prova real da banca'),
    const SizedBox(height: 8),
    if (_path == _Path.custom) ..._custom(theme) else ..._real(theme),
  ];

  List<Widget> _setupSummary(ThemeData theme) {
    final open = _open;
    return [
      const SizedBox(height: 24),
      Text('Antes de começar', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      AppPanel(
        margin: EdgeInsets.zero,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: _summary(theme),
        ),
      ),
      const SizedBox(height: 12),
      ActionButton(
        onPressed: _preview == null || open != null || _starting
            ? null
            : _start,
        icon: const Icon(Icons.play_arrow),
        child: Text(_starting ? 'Abrindo…' : 'Começar'),
      ),
      if (open != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Termine ou descarte o simulado em andamento para começar outro.',
            style: theme.textTheme.bodySmall,
          ),
        ),
    ];
  }

  Widget _pathTile(_Path path, IconData icon, String label) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OptionTile(
      leading: Icon(icon),
      state: _path == path ? OptionState.selected : OptionState.neutral,
      onTap: () {
        _path = path;
        _refresh();
      },
      child: Text(label),
    ),
  );

  Widget _openCard(ThemeData theme, MockSession open) => AppPanel(
    margin: const EdgeInsets.only(bottom: 24),
    color: theme.colorScheme.primaryContainer,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Simulado em andamento', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          '${originLabel(open.kind)} · ${open.title}\n'
          'Resta ${formatClock(open.remainingSeconds)}',
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ActionButton(
              onPressed: () => _resume(open),
              child: const Text('Continuar'),
            ),
            OutlinedButton(
              onPressed: () => _discard(open),
              child: const Text('Descartar'),
            ),
          ],
        ),
      ],
    ),
  );

  List<Widget> _custom(ThemeData theme) {
    if (_goal == null) {
      return [
        const Text(
          'Para montar um simulado do seu jeito, defina seu objetivo.',
        ),
        const SizedBox(height: 8),
        OutlinedButton(
          onPressed: () => openGoalForm(context),
          child: const Text('Definir objetivo'),
        ),
      ];
    }
    return [
      Text('Simulado do app', style: theme.textTheme.labelLarge),
      const SizedBox(height: 4),
      for (final kind in _customKinds)
        _choice(
          theme,
          selected: _kind == kind,
          icon: Icons.quiz_outlined,
          title: kind.label,
          subtitle: _kindHints[kind]!,
          badge: _advice?.kind == kind ? 'Sugerido' : null,
          extra: _advice?.kind == kind ? _advice!.reason : null,
          onTap: () {
            _kind = kind;
            _pickedKind = true;
            _refresh();
          },
        ),
    ];
  }

  Iterable<ExamPaper> get _visiblePapers => _papers.where(
    (paper) =>
        (_paperYear == null || paper.year == _paperYear) &&
        (_paperBoard == null || paper.board == _paperBoard),
  );

  void _filterPapers() {
    final visible = _visiblePapers;
    if (!visible.contains(_paper)) _paper = visible.firstOrNull;
    _refresh();
  }

  List<Widget> _real(ThemeData theme) {
    if (_papers.isEmpty) {
      return [
        Text('Prova real', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        const Text(
          'Ainda não há provas reais neste aparelho. Quando uma prova '
          'transcrita por inteiro for incluída, ela aparece aqui.',
        ),
        TextButton(
          onPressed: () {
            _path = _Path.custom;
            _refresh();
          },
          child: const Text('Montar um simulado personalizado'),
        ),
      ];
    }
    final desktop = isDesktop(context);
    final visible = desktop ? _visiblePapers : _papers;
    return [
      Text('Prova real', style: theme.textTheme.labelLarge),
      const SizedBox(height: 4),
      if (desktop) ...[
        DropdownButtonFormField<int>(
          key: ValueKey(_paperYear),
          initialValue: _paperYear,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Ano'),
          hint: const Text('Todos os anos'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Todos os anos')),
            for (final year in ({
              for (final paper in _papers) paper.year,
            }.toList()..sort((a, b) => b.compareTo(a))))
              DropdownMenuItem(value: year, child: Text('$year')),
          ],
          onChanged: (year) {
            _paperYear = year;
            _filterPapers();
          },
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(_paperBoard),
          initialValue: _paperBoard,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Banca'),
          hint: const Text('Todas as bancas'),
          items: [
            const DropdownMenuItem(value: null, child: Text('Todas as bancas')),
            for (final board in ({
              for (final paper in _papers) paper.board,
            }.toList()..sort()))
              DropdownMenuItem(
                value: board,
                child: Text(board, overflow: TextOverflow.ellipsis),
              ),
          ],
          onChanged: (board) {
            _paperBoard = board;
            _filterPapers();
          },
        ),
        const SizedBox(height: 12),
        if (visible.isEmpty) const Text('Nenhuma prova com esses filtros.'),
      ],
      for (final paper in visible)
        _choice(
          theme,
          selected: identical(_paper, paper),
          icon: Icons.description_outlined,
          title: paper.title,
          subtitle:
              '${paper.agency} · ${paper.role} · ${paper.year}${desktop ? ' · ${paper.board}' : ''}',
          onTap: () {
            _paper = paper;
            _refresh();
          },
        ),
    ];
  }

  Widget _choice(
    ThemeData theme, {
    required bool selected,
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
    String? extra,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OptionTile(
      leading: Icon(icon),
      state: selected ? OptionState.selected : OptionState.neutral,
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              color: selected
                  ? theme.colorScheme.onPrimaryContainer
                  : theme.colorScheme.onSurface,
            ),
          ),
          if (badge != null) Text(badge),
          const SizedBox(height: 8),
          Text(subtitle),
          if (extra != null) Text(extra),
        ],
      ),
    ),
  );

  List<Widget> _summary(ThemeData theme) {
    final draft = _preview;
    if (draft == null) {
      return [
        Text(
          _previewFailed
              ? 'Não foi possível montar este simulado agora.'
              : _path == _Path.real
              ? (isDesktop(context) &&
                        _visiblePapers.isEmpty &&
                        _papers.isNotEmpty
                    ? 'Altere os filtros para escolher uma prova.'
                    : _papers.isEmpty
                    ? 'Escolha uma prova real quando houver alguma disponível.'
                    : 'Não dá para abrir esta prova: faltam questões dela '
                          'neste aparelho.')
              : _goal == null
              ? 'Defina o objetivo para ver o que cabe no simulado.'
              : 'Não há questões das suas matérias neste aparelho para '
                    'montar este simulado.',
        ),
        if (_previewFailed)
          TextButton(
            onPressed: _load,
            child: const Text('Tentar montar de novo'),
          )
        else if (_goal != null && _path == _Path.custom)
          TextButton(
            onPressed: () => openGoalForm(context),
            child: const Text('Ajustar matérias'),
          )
        else if (_path == _Path.real && _papers.isNotEmpty)
          TextButton(
            onPressed: () {
              _path = _Path.custom;
              _refresh();
            },
            child: const Text('Montar um simulado personalizado'),
          ),
      ];
    }
    final counts = [
      for (final i in draft.blocks.indexed)
        draft.items.where((x) => x.block == i.$1).length,
    ];
    return [
      Text(
        '${originLabel(draft.kind)} · ${draft.title}',
        style: theme.textTheme.titleSmall,
      ),
      const SizedBox(height: 6),
      Text('${draft.items.length} questões'),
      Text('Duração: ${_duration(draft.minutes)}'),
      const SizedBox(height: 6),
      for (final (i, block) in draft.blocks.indexed)
        Text(
          '${block.name}: ${counts[i]} questões'
          '${block.minimum == null ? '' : ' · mínimo ${block.minimum} acertos'}',
        ),
      for (final notice in draft.notices)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: 8),
              Expanded(child: Text(notice)),
            ],
          ),
        ),
    ];
  }

  List<Widget> _historyList(ThemeData theme) => [
    const SizedBox(height: 24),
    Text('Histórico', style: theme.textTheme.titleMedium),
    const SizedBox(height: 4),
    for (final s in _history)
      ListTile(
        minVerticalPadding: 12,
        contentPadding: EdgeInsets.zero,
        leading: const Icon(Icons.history),
        title: Text(s.title),
        subtitle: Text(
          '${originLabel(s.kind)} · '
          '${MaterialLocalizations.of(context).formatShortDate(s.finishedAt!.toLocal())}'
          ' · ${MockResult(s).total.correct} de ${MockResult(s).total.total}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => isDesktop(context)
            ? DesktopNavigation.push<void>(
                context,
                MockResultScreen(session: s),
              )
            : Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => MockResultScreen(session: s),
                ),
              ),
      ),
  ];
}
