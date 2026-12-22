import '../../../app/widgets/app_dialog.dart';

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/adaptive_layout.dart';
import '../../../app/layout/breakpoints.dart';
import '../../questions/ui/widgets/desktop_question_layout.dart';
import '../../questions/ui/assistant/explain_with_assistant_button.dart';
import '../../../app/widgets/app_panel.dart';
import '../../questions/ui/tools/question_tools_panel.dart';
import '../../../app/theme/motion.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/action_button.dart';
import '../../../app/widgets/option_tile.dart';
import '../../../app/widgets/smooth_progress.dart';

import '../../../core/actions/actions.dart';
import '../../questions/data/practice_store.dart';
import '../../questions/ui/question_map.dart';
import '../../questions/ui/widgets/guess_chip.dart';
import '../../goal/ui/goal_scope.dart';
import '../../study/ui/study_scope.dart';
import '../domain/mock_exam.dart';
import 'mock_format.dart';
import 'mock_result_screen.dart';
import 'widgets/question_view.dart';

class _Answer {
  _Answer(MockEntry e)
    : selected = e.selected,
      guessed = e.guessed,
      seconds = e.seconds;
  String? selected;
  bool guessed;
  int seconds;
}

/// Prova em andamento: uma questão por vez, sem gabarito. Tudo é gravado por
/// `mock.save`, então fechar e voltar continua de onde parou.
class MockExamScreen extends StatefulWidget {
  const MockExamScreen({
    super.key,
    required this.session,
    this.onFinished,
    this.toolsBuilder,
  });
  final Widget Function(int position)? toolsBuilder;
  final MockSession session;
  final ValueChanged<MockSession>? onFinished;

  @override
  State<MockExamScreen> createState() => _MockExamScreenState();
}

class _MockExamScreenState extends State<MockExamScreen>
    with WidgetsBindingObserver {
  final _tools = QuestionToolsController();
  static const _saveEvery = 15;
  late final List<_Answer> _answers = [
    for (final e in widget.session.entries) _Answer(e),
  ];
  final _scroll = ScrollController();
  final _titleFocus = FocusNode();
  late int _index = _resumeAt();
  late int _elapsed = widget.session.elapsedSeconds;
  int _lastSaved = 0;
  ActionRegistry? _registry;
  DateTime Function()? _now;
  PracticeSnapshot? _bank;
  final _subjects = <String, String>{};
  late final _visited = <int>{
    for (final (i, entry) in widget.session.entries.indexed)
      if (i != _index && entry.seconds > 0) i,
  };
  final _pending = <int, String>{};
  final _failedSaves = <int>{};
  final _marked = <int>{};
  bool _failed = false, _finishing = false, _warned = false;
  bool _expired = false;
  bool _loading = false;
  MockSession? _completed;
  bool _reviewing = false;
  bool _reviewed = false;
  bool _completionNotified = false;
  bool _timedOut = false;
  DateTime? _mark;
  Timer? _timer;
  Future<void> _queue = Future.value();

  int get _limit => widget.session.limitSeconds;
  int get _remaining => (_limit - _elapsed).clamp(0, _limit);

  /// Volta à última questão que o aluno chegou a ver.
  int _resumeAt() {
    var last = 0;
    for (final (i, e) in widget.session.entries.indexed) {
      if (e.seconds > 0 || e.selected != null) last = i;
    }
    return last;
  }

  @override
  void initState() {
    super.initState();
    _lastSaved = _elapsed;
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = StudyScope.of(context);
    _registry = s.registry;
    _now = s.now;
    if (!isDesktop(context) && !_locked) _promotePending();
    if (_bank == null && !_loading && !_failed) _load();
  }

  Future<void> _load() async {
    _loading = true;
    final result = await _registry!.run('practice.open', true);
    _loading = false;
    if (!mounted) return;
    setState(() {
      if (result case ActionSuccess(:final value)) {
        _bank = value as PracticeSnapshot;
        for (final q in _bank!.questions) {
          _subjects.putIfAbsent(q.subjectKey, () => q.subjectLabel);
        }
        _mark = _now!();
      } else {
        _failed = true;
      }
    });
    if (_failed) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    if (_remaining == 0) _finish(timedOut: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    if (!_finishing && _bank != null) {
      _sync();
      _save(_index);
    }
    _tools.dispose();
    _scroll.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (_bank == null || _locked) return;
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _sync();
      _save(_index);
      _mark = null;
    } else if (state == AppLifecycleState.resumed && _mark == null) {
      _mark = _now!();
    }
  }

  /// Soma ao total e à questão atual os segundos inteiros desde a última vez.
  void _sync() {
    final mark = _mark;
    if (mark == null || _finishing) return;
    final delta = _now!().difference(mark).inSeconds;
    if (delta <= 0) return;
    _mark = mark.add(Duration(seconds: delta));
    _elapsed = (_elapsed + delta).clamp(0, _limit);
    _answers[_index].seconds += delta;
  }

  void _tick() {
    if (!mounted || _finishing || _mark == null) return;
    _sync();
    if (_elapsed - _lastSaved >= _saveEvery) _save(_index);
    if (_remaining == 0) {
      _finish(timedOut: true);
      return;
    }
    setState(() {});
  }

  void _save(int position) {
    final a = _answers[position], registry = _registry!;
    final input = (
      mockId: widget.session.id,
      position: position,
      selected: a.selected,
      guessed: a.selected != null && a.guessed,
      seconds: a.seconds,
      elapsed: _elapsed,
    );
    _lastSaved = _elapsed;
    _queue = _queue.then((_) async {
      final result = await registry.run('mock.save', input);
      if (result is ActionSuccess) {
        _failedSaves.remove(position);
        _warned = false;
        return;
      }
      _failedSaves.add(position);
      if (mounted && !_warned) {
        _warned = true;
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text(
                'Não foi possível salvar agora. Tentaremos de novo.',
              ),
            ),
          );
      }
    });
  }

  bool get _locked => _finishing || _expired;

  void _choose(String key, {bool toggle = true}) {
    if (_locked) return;
    final a = _answers[_index];
    if (isDesktop(context)) {
      final current = _pending[_index] ?? a.selected;
      if (!toggle && current == key) return;
      _sync();
      setState(() {
        if (key == a.selected || toggle && current == key) {
          _pending.remove(_index);
          if (a.selected == null) a.guessed = false;
        } else {
          _pending[_index] = key;
        }
      });
      return;
    }
    if (!toggle && a.selected == key) return;
    _sync();
    setState(() {
      a.selected = a.selected == key && toggle ? null : key;
      if (a.selected == null) a.guessed = false;
    });
    _save(_index);
  }

  void _confirmChoice() {
    if (_locked) return;
    final selected = _pending[_index];
    if (selected == null) return;
    _sync();
    setState(() => _answers[_index].selected = _pending.remove(_index));
    _save(_index);
  }

  void _promotePending() {
    if (_pending.isEmpty) return;
    _sync();
    for (final entry in _pending.entries) {
      _answers[entry.key].selected = entry.value;
      _save(entry.key);
    }
    _pending.clear();
  }

  void _toggleGuess() {
    if (_locked) return;
    final a = _answers[_index];
    if (a.selected == null && !_pending.containsKey(_index)) return;
    _sync();
    setState(() => a.guessed = !a.guessed);
    _save(_index);
  }

  void _go(int to) {
    if ((_finishing && !_reviewing) ||
        to < 0 ||
        to >= _answers.length ||
        to == _index) {
      return;
    }
    if (!_reviewing) {
      _sync();
      _save(_index);
    }
    setState(() {
      _visited.add(_index);
      _index = to;
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (isDesktop(context)) _titleFocus.requestFocus();
  }

  bool _blank(int i) =>
      _answers[i].selected == null &&
      !_pending.containsKey(i) &&
      !widget.session.entries[i].item.annulled;

  Future<void> _askFinish() async {
    _sync();
    final blanks = [
      for (var i = 0; i < _answers.length; i++)
        if (_blank(i)) i + 1,
    ];
    final guesses = _answers.where((a) => a.guessed).length;
    final review = [
      for (final (i, a) in _answers.indexed)
        if (a.guessed) i + 1,
    ];
    final answered = _answers.indexed
        .where(
          (entry) =>
              entry.$2.selected != null || _pending.containsKey(entry.$1),
        )
        .length;
    final go = await showAppDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Finalizar a prova?'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Respondidas: $answered'),
              Text('Em branco: ${blanks.length}'),
              if (blanks.isNotEmpty) Text('Questões: ${blanks.join(', ')}'),
              if (isDesktop(context))
                for (final i in blanks)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c, false);
                      _go(i - 1);
                    },
                    child: Text('Questão $i'),
                  ),
              Text('Marcadas como chute: $guesses'),
              if (isDesktop(context))
                for (final i in review)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c, false);
                      _go(i - 1);
                    },
                    child: Text('Questão $i · Chute'),
                  ),
              if (isDesktop(context) && _marked.isNotEmpty) ...[
                const Text('Marcadas para revisar'),
                for (final i in _marked)
                  TextButton(
                    onPressed: () {
                      Navigator.pop(c, false);
                      _go(i);
                    },
                    child: Text('Questão ${i + 1} · Revisar'),
                  ),
              ],
              const SizedBox(height: 12),
              const Text(
                'Depois de finalizar, as respostas não mudam. O resultado '
                'mostra o gabarito do que você errou ou deixou em branco.',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Voltar à prova'),
          ),
          ActionButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Finalizar'),
          ),
        ],
      ),
    );
    if (go == true && mounted) _finish();
  }

  Future<void> _finish({bool timedOut = false}) async {
    if (_finishing) return;
    // Fecha só o que estiver por cima da prova (diálogo ou grade).
    final self = ModalRoute.of(context);
    if (self != null && self.isActive) {
      Navigator.of(context).popUntil((r) => r == self);
    }
    _sync();
    _promotePending();
    _save(_index);
    setState(() => _finishing = true);
    _timer?.cancel();
    await _queue;
    for (final position in _failedSaves.toList()) {
      _save(position);
    }
    await _queue;
    final result = _failedSaves.isEmpty
        ? await _registry!.run('mock.finish', widget.session.id)
        : null;
    if (!mounted) return;
    if (result case ActionSuccess(:final value)) {
      _tools.discardAll();
      if (isDesktop(context)) {
        setState(() {
          _completed = value as MockSession;
          _timedOut = timedOut;
          _index = 0;
        });
        return;
      }
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(
          builder: (_) => MockResultScreen(
            session: value as MockSession,
            onFinished: widget.onFinished,
            fresh: true,
            timedOut: timedOut,
          ),
        ),
      );
      return;
    }
    setState(() {
      _finishing = false;
      _expired = timedOut;
    });
    // Tempo esgotado: nada mais corre nem muda, só resta finalizar.
    if (timedOut) {
      _mark = null;
    } else {
      _mark = _now!();
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Não foi possível finalizar. Tente de novo.'),
      ),
    );
  }

  Future<void> _showGrid() async {
    _sync();
    final picked = await showAppBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => QuestionMap(
        states: [
          for (final (i, answer) in _answers.indexed)
            if (widget.session.entries[i].item.annulled)
              QuestionMapState.annulled
            else if (answer.selected == null)
              QuestionMapState.blank
            else if (answer.guessed)
              QuestionMapState.guessed
            else
              QuestionMapState.answered,
        ],
        currentIndex: _index,
        legend: const [
          QuestionMapState.answered,
          QuestionMapState.guessed,
          QuestionMapState.blank,
          QuestionMapState.annulled,
        ],
        onSelect: (index) => Navigator.pop(c, index),
      ),
    );
    if (picked != null && mounted) _go(picked);
  }

  String _subject(String key) {
    return _subjects[key] ?? GoalScope.of(context).subjectName(key);
  }

  void _leaveReview() {
    _tools.discardAll();
    setState(() {
      _reviewing = false;
      _reviewed = true;
    });
  }

  Widget _result() {
    final result = MockResultScreen(
      session: _completed!,
      onFinished: (session) {
        if (_completionNotified) return;
        _completionNotified = true;
        widget.onFinished?.call(session);
      },
      fresh: !_reviewed,
      timedOut: _timedOut,
    );
    if (!isDesktop(context)) return result;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: RitmoTokens.pageInset,
            ),
            child: TextButton.icon(
              onPressed: () => setState(() {
                _index = 0;
                _reviewing = true;
              }),
              icon: const Icon(Icons.fact_check_outlined),
              label: const Text('Rever correção'),
            ),
          ),
        ),
        Expanded(child: result),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_completed != null && (!_reviewing || !isDesktop(context))) {
      return Scaffold(body: SafeArea(child: _result()));
    }
    final theme = Theme.of(context);
    final n = _answers.length;
    final desktop = isDesktop(context);
    return PopScope(
      canPop: !_reviewing,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _reviewing) _leaveReview();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: desktop ? 76 : null,
          leading: _reviewing ? BackButton(onPressed: _leaveReview) : null,
          title: _bank == null
              ? Text(widget.session.title, overflow: TextOverflow.ellipsis)
              : desktop
              ? DesktopQuestionLayout.header(
                  title: _reviewing ? 'Correção' : widget.session.title,
                  time: _reviewing
                      ? 'Prova encerrada'
                      : 'Tempo restante · ${formatClock(_remaining)}',
                  answered: _answers.where((a) => a.selected != null).length,
                  total: n,
                )
              : questionTitle(_index + 1, n),
          actions: [
            if (desktop && _bank != null && !_reviewing)
              TextButton(
                onPressed: _finishing
                    ? null
                    : _expired
                    ? () => _finish(timedOut: true)
                    : _askFinish,
                child: const Text('Finalizar prova'),
              ),
            if (!desktop)
              IconButton(
                tooltip: 'Ver todas as questões',
                onPressed: _bank == null ? null : _showGrid,
                icon: const Icon(Icons.grid_view_outlined),
              ),
          ],
        ),
        body: SafeArea(
          child: _failed
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Não foi possível abrir as questões.'),
                        const SizedBox(height: 12),
                        ActionButton(
                          onPressed: () {
                            setState(() => _failed = false);
                            _load();
                          },
                          child: const Text('Tentar novamente'),
                        ),
                      ],
                    ),
                  ),
                )
              : _bank == null
              ? const Center(child: CircularProgressIndicator())
              : desktop
              ? DesktopQuestionLayout(
                  position: _index,
                  total: n,
                  answered: _answers.where((a) => a.selected != null).length,
                  time: _reviewing
                      ? 'Prova encerrada'
                      : 'Tempo restante · ${formatClock(_remaining)}',
                  scrollController: _scroll,
                  headerInAppBar: true,
                  eyebrow:
                      '${_subject(widget.session.entries[_index].item.subjectKey)} · ${originLabel(widget.session.kind)}',
                  question: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _content(theme, n),
                  ),
                  footer: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _index > 0 && (!_finishing || _reviewing)
                            ? () => _go(_index - 1)
                            : null,
                        child: const Text('Anterior'),
                      ),
                      if (!_reviewing &&
                          _answers[_index].selected == null &&
                          !_pending.containsKey(_index) &&
                          _index < n - 1)
                        TextButton(
                          onPressed: _locked ? null : () => _go(_index + 1),
                          child: const Text('Pular'),
                        ),
                      if (_pending.containsKey(_index))
                        ActionButton(
                          onPressed: _locked ? null : _confirmChoice,
                          child: const Text('Confirmar resposta'),
                        ),
                      OutlinedButton(
                        onPressed: _index < n - 1 && (!_finishing || _reviewing)
                            ? () => _go(_index + 1)
                            : null,
                        child: const Text('Próxima'),
                      ),
                      if (_index == n - 1 && !_reviewing)
                        ActionButton(
                          onPressed: _finishing
                              ? null
                              : _expired
                              ? () => _finish(timedOut: true)
                              : _askFinish,
                          child: const Text('Finalizar'),
                        ),
                    ],
                  ),
                  map: ListenableBuilder(
                    listenable: _tools,
                    builder: (context, _) => QuestionMap(
                      desktop: true,
                      subjects: [
                        for (final e in widget.session.entries)
                          _subject(e.item.subjectKey),
                      ],
                      states: [
                        for (final (i, answer) in _answers.indexed)
                          if (widget.session.entries[i].item.annulled)
                            QuestionMapState.annulled
                          else if (_reviewing)
                            _completed!.entries[i].blank
                                ? QuestionMapState.blank
                                : _completed!.entries[i].correct
                                ? QuestionMapState.answered
                                : QuestionMapState.incorrect
                          else if (_pending.containsKey(i))
                            QuestionMapState.pending
                          else if (answer.selected == null)
                            _visited.contains(i)
                                ? QuestionMapState.skipped
                                : QuestionMapState.unseen
                          else
                            QuestionMapState.answered,
                      ],
                      legend: const [
                        QuestionMapState.answered,
                        QuestionMapState.guessed,
                        QuestionMapState.skipped,
                        QuestionMapState.unseen,
                        QuestionMapState.annulled,
                      ],
                      guessed: [for (final a in _answers) a.guessed],
                      marked: [for (var i = 0; i < n; i++) _marked.contains(i)],
                      annotated: [
                        for (var i = 0; i < n; i++) _tools.hasAnnotation(i),
                      ],
                      revealErrors: _reviewing,
                      currentIndex: _index,
                      onSelect: _go,
                    ),
                  ),
                  titleFocus: _titleFocus,
                  onChoose: (key) {
                    final entry = widget.session.entries[_index];
                    final details = questionDetails(entry, _bank);
                    if (!entry.item.annulled &&
                        details?['options'] is Map &&
                        (details!['options'] as Map).containsKey(key)) {
                      _choose(key, toggle: false);
                    }
                  },
                  onConfirm: !_locked && _pending.containsKey(_index)
                      ? _confirmChoice
                      : !_locked &&
                            _answers[_index].selected != null &&
                            _index < n - 1
                      ? () => _go(_index + 1)
                      : null,
                  onPrevious: _index > 0 && (!_finishing || _reviewing)
                      ? () => _go(_index - 1)
                      : null,
                  onNext: _index < n - 1 && (!_finishing || _reviewing)
                      ? () => _go(_index + 1)
                      : null,
                  toolsBuilder:
                      widget.toolsBuilder ??
                      (position) => Builder(
                        builder: (toolsContext) => QuestionToolsPanel(
                          controller: _tools,
                          position: position,
                          subject: _subject(
                            widget.session.entries[position].item.subjectKey,
                          ),
                          footnote: _reviewing
                              ? 'Disponível até sair da correção.'
                              : 'Some ao entregar a prova.',
                          onClose: () =>
                              DesktopQuestionLayout.closeTools(toolsContext),
                        ),
                      ),
                  assistantAction: _reviewing ? _assistant() : null,
                )
              : Align(
                  alignment: Alignment.topCenter,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(
                        RitmoTokens.pageInset,
                        12,
                        RitmoTokens.pageInset,
                        24,
                      ),
                      children: _content(theme, n),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget? _assistant() {
    final entry = _completed!.entries[_index];
    final details = questionDetails(entry, _bank);
    if (entry.item.annulled || details == null) return null;
    return ExplainWithAssistantButton(
      question: AssistantQuestion(
        passage: details['passage'] as String?,
        prompt: details['prompt'] as String? ?? '',
        alternatives: (details['options'] as Map).cast<String, String>(),
        selectedAnswer: entry.selected,
        correctAnswer: entry.item.expected,
      ),
    );
  }

  List<Widget> _content(ThemeData theme, int n) {
    final entry = widget.session.entries[_index], a = _answers[_index];
    final details = questionDetails(entry, _bank);
    final options = <String, String>{
      if (details?['options'] case final Map o)
        for (final e in o.entries) e.key as String: e.value as String,
    };

    return [
      if (!isDesktop(context))
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          children: [
            Text(
              originLabel(widget.session.kind),
              style: theme.textTheme.labelLarge,
            ),
            Semantics(
              label: 'Tempo restante',
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.timer_outlined, size: 20),
                  const SizedBox(width: 6),
                  Text(
                    formatClock(_remaining),
                    style: theme.textTheme.titleMedium,
                  ),
                ],
              ),
            ),
          ],
        ),
      if (isDesktop(context) && !_reviewing)
        Align(
          alignment: Alignment.centerLeft,
          child: IconButton(
            tooltip: _marked.contains(_index)
                ? 'Remover marca de revisão'
                : 'Marcar para revisar',
            isSelected: _marked.contains(_index),
            icon: const Icon(Icons.flag_outlined),
            selectedIcon: const Icon(Icons.flag),
            onPressed: _locked
                ? null
                : () => setState(() {
                    if (!_marked.remove(_index)) _marked.add(_index);
                  }),
          ),
        ),
      if (isDesktop(context) && _pending.containsKey(_index))
        const Text('Escolhida, falta confirmar'),
      const SizedBox(height: 8),
      if (!isDesktop(context)) SmoothProgress((_index + 1) / n),
      const SizedBox(height: 16),
      AnimatedSwitcher(
        duration: Motion.of(context, Motion.fast),
        reverseDuration: Duration.zero,
        child: Column(
          key: ValueKey(_index),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (details == null)
              const Text('Esta questão não está disponível neste aparelho.')
            else ...[
              QuestionView(details: details),
              const SizedBox(height: 16),
              if (entry.item.annulled)
                Text(
                  'Questão anulada pela banca: ela não entra na sua nota.',
                  style: theme.textTheme.titleSmall,
                )
              else
                for (final o in options.entries) _option(o.key, o.value, a),
              if (_reviewing && !entry.item.annulled)
                AppPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _completed!.entries[_index].blank
                            ? 'Em branco'
                            : _completed!.entries[_index].correct
                            ? 'Resposta correta'
                            : 'Resposta incorreta',
                      ),
                      Text('Gabarito · ${entry.item.expected}'),
                      if (details['explanation'] case final String text)
                        Text(text),
                    ],
                  ),
                ),
            ],
            if (!entry.item.annulled && details != null)
              GuessChip(
                value: a.guessed,
                onToggle:
                    (a.selected == null && !_pending.containsKey(_index)) ||
                        _locked
                    ? null
                    : _toggleGuess,
              ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      if (!isDesktop(context)) _navigation(n),
      const SizedBox(height: 16),
      if (!isDesktop(context))
        ActionButton(
          onPressed: _finishing
              ? null
              : _expired
              ? () => _finish(timedOut: true)
              : _askFinish,
          icon: const Icon(Icons.flag_outlined),
          child: const Text('Finalizar prova'),
        ),
    ];
  }

  Widget _navigation(int n) => QuestionNavigationBar(
    onPrevious: _index == 0 ? null : () => _go(_index - 1),
    onNext: _index == n - 1 ? null : () => _go(_index + 1),
  );

  Widget _option(String key, String text, _Answer a) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: OptionTile(
      leading: Text(key),
      state: _reviewing
          ? key == _completed!.entries[_index].item.expected
                ? OptionState.correct
                : key == _completed!.entries[_index].selected
                ? OptionState.incorrect
                : OptionState.neutral
          : (_pending[_index] ?? a.selected) == key
          ? OptionState.selected
          : OptionState.neutral,
      onTap: _locked ? null : () => _choose(key),
      child: Text(text),
    ),
  );
}
