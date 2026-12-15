import 'package:material_ui/material_ui.dart';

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
      if (_paper == null && papers.isNotEmpty) _paper = papers.first;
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
      await Navigator.of(context).push(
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
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            MockExamScreen(session: session, onFinished: widget.onFinished),
      ),
    );
    if (mounted) _load();
  }

  Future<void> _discard(MockSession session) async {
    final yes = await showDialog<bool>(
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
          FilledButton(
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
    return Scaffold(
      appBar: AppBar(title: const Text('Simulado')),
      body: SafeArea(
        child: !_ready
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
                      FilledButton(
                        onPressed: _load,
                        child: const Text('Tentar novamente'),
                      ),
                    ],
                  ),
                ),
              )
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                    children: _body(theme),
                  ),
                ),
              ),
      ),
    );
  }

  List<Widget> _body(ThemeData theme) {
    final open = _open;
    return [
      if (open != null) _openCard(theme, open),
      Text('Escolha o caminho', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          ChoiceChip(
            label: const Text('Personalizado'),
            selected: _path == _Path.custom,
            onSelected: (_) {
              _path = _Path.custom;
              _refresh();
            },
          ),
          ChoiceChip(
            label: const Text('Prova real da banca'),
            selected: _path == _Path.real,
            onSelected: (_) {
              _path = _Path.real;
              _refresh();
            },
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (_path == _Path.custom) ..._custom(theme) else ..._real(theme),
      const SizedBox(height: 20),
      Text('Antes de começar', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      ..._summary(theme),
      const SizedBox(height: 12),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _preview == null || open != null || _starting
            ? null
            : _start,
        icon: const Icon(Icons.play_arrow),
        label: Text(_starting ? 'Abrindo…' : 'Começar'),
      ),
      if (open != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'Termine ou descarte o simulado em andamento para começar outro.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      if (_history.isNotEmpty) ..._historyList(theme),
    ];
  }

  Widget _openCard(ThemeData theme, MockSession open) => Container(
    margin: const EdgeInsets.only(bottom: 18),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: theme.colorScheme.primaryContainer,
      borderRadius: BorderRadius.circular(20),
    ),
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
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => _resume(open),
              child: const Text('Continuar'),
            ),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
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
          style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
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

  List<Widget> _real(ThemeData theme) {
    if (_papers.isEmpty) {
      return [
        Text('Prova real', style: theme.textTheme.labelLarge),
        const SizedBox(height: 4),
        const Text(
          'Ainda não há provas reais neste aparelho. Quando uma prova '
          'transcrita por inteiro for incluída, ela aparece aqui.',
        ),
      ];
    }
    return [
      Text('Prova real', style: theme.textTheme.labelLarge),
      const SizedBox(height: 4),
      for (final paper in _papers)
        _choice(
          theme,
          selected: identical(_paper, paper),
          title: paper.title,
          subtitle: '${paper.agency} · ${paper.role} · ${paper.year}',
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
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    String? badge,
    String? extra,
  }) {
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Semantics(
        selected: selected,
        child: Material(
          color: selected
              ? scheme.primaryContainer
              : scheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 56),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      selected
                          ? Icons.radio_button_checked
                          : Icons.radio_button_off,
                      size: 22,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title, style: theme.textTheme.titleSmall),
                          if (badge != null)
                            Text(
                              badge,
                              style: theme.textTheme.labelMedium?.copyWith(
                                color: scheme.primary,
                              ),
                            ),
                          Text(subtitle, style: theme.textTheme.bodySmall),
                          if (extra != null)
                            Text(extra, style: theme.textTheme.bodySmall),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _summary(ThemeData theme) {
    final draft = _preview;
    if (draft == null) {
      return [
        Text(
          _previewFailed
              ? 'Não foi possível montar este simulado agora.'
              : _path == _Path.real
              ? (_papers.isEmpty
                    ? 'Escolha uma prova real quando houver alguma disponível.'
                    : 'Não dá para abrir esta prova: faltam questões dela '
                          'neste aparelho.')
              : _goal == null
              ? 'Defina o objetivo para ver o que cabe no simulado.'
              : 'Não há questões das suas matérias neste aparelho para '
                    'montar este simulado.',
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
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(builder: (_) => MockResultScreen(session: s)),
        ),
      ),
  ];
}
