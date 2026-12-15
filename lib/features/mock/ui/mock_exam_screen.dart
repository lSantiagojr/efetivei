import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../core/actions/actions.dart';
import '../../questions/data/practice_store.dart';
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
  const MockExamScreen({super.key, required this.session, this.onFinished});
  final MockSession session;
  final ValueChanged<MockSession>? onFinished;

  @override
  State<MockExamScreen> createState() => _MockExamScreenState();
}

class _MockExamScreenState extends State<MockExamScreen>
    with WidgetsBindingObserver {
  static const _saveEvery = 15;
  late final List<_Answer> _answers = [
    for (final e in widget.session.entries) _Answer(e),
  ];
  final _scroll = ScrollController();
  late int _index = _resumeAt();
  late int _elapsed = widget.session.elapsedSeconds;
  int _lastSaved = 0;
  ActionRegistry? _registry;
  DateTime Function()? _now;
  PracticeSnapshot? _bank;
  bool _failed = false, _finishing = false, _warned = false;
  bool _expired = false;
  bool _loading = false;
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
    _scroll.dispose();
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
      guessed: a.guessed,
      seconds: a.seconds,
      elapsed: _elapsed,
    );
    _lastSaved = _elapsed;
    _queue = _queue.then((_) async {
      final result = await registry.run('mock.save', input);
      if (result is ActionSuccess) {
        _warned = false;
      } else if (mounted && !_warned) {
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

  void _choose(String key) {
    if (_locked) return;
    _sync();
    final a = _answers[_index];
    setState(() {
      a.selected = a.selected == key ? null : key;
      if (a.selected == null) a.guessed = false;
    });
    _save(_index);
  }

  void _toggleGuess() {
    if (_locked) return;
    final a = _answers[_index];
    if (a.selected == null) return;
    _sync();
    setState(() => a.guessed = !a.guessed);
    _save(_index);
  }

  void _go(int to) {
    if (_finishing || to < 0 || to >= _answers.length || to == _index) return;
    _sync();
    _save(_index);
    setState(() => _index = to);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  bool _blank(int i) =>
      _answers[i].selected == null && !widget.session.entries[i].item.annulled;

  Future<void> _askFinish() async {
    _sync();
    final blanks = [
      for (var i = 0; i < _answers.length; i++)
        if (_blank(i)) i + 1,
    ];
    final guesses = _answers.where((a) => a.guessed).length;
    final answered = _answers.where((a) => a.selected != null).length;
    final go = await showDialog<bool>(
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
              Text('Marcadas como chute: $guesses'),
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
          FilledButton(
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
    _save(_index);
    setState(() => _finishing = true);
    _timer?.cancel();
    await _queue;
    final result = await _registry!.run('mock.finish', widget.session.id);
    if (!mounted) return;
    if (result case ActionSuccess(:final value)) {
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
    final picked = await showModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => _NumberGrid(
        answers: _answers,
        entries: widget.session.entries,
        current: _index,
      ),
    );
    if (picked != null && mounted) _go(picked);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final n = _answers.length;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          _bank == null ? widget.session.title : 'Questão ${_index + 1} de $n',
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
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
                      FilledButton(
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
            : Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: ListView(
                    controller: _scroll,
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 28),
                    children: _content(theme, n),
                  ),
                ),
              ),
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
    final last = _index == n - 1;
    return [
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
      const SizedBox(height: 8),
      LinearProgressIndicator(value: (_index + 1) / n),
      const SizedBox(height: 16),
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
          for (final o in options.entries) _option(theme, o.key, o.value, a),
      ],
      if (!entry.item.annulled && details != null)
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: a.guessed,
          onChanged: a.selected == null || _locked
              ? null
              : (_) => _toggleGuess(),
          title: const Text('Chutei'),
          subtitle: const Text(
            'O plano trata chute certo como assunto a revisar.',
          ),
        ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 12,
        runSpacing: 8,
        children: [
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _index == 0 ? null : () => _go(_index - 1),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Anterior'),
          ),
          if (!last)
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () => _go(_index + 1),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Próxima'),
            ),
        ],
      ),
      const SizedBox(height: 16),
      FilledButton.icon(
        style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
        onPressed: _finishing
            ? null
            : _expired
            ? () => _finish(timedOut: true)
            : _askFinish,
        icon: const Icon(Icons.flag_outlined),
        label: const Text('Finalizar prova'),
      ),
    ];
  }

  Widget _option(ThemeData theme, String key, String text, _Answer a) {
    final scheme = theme.colorScheme, chosen = a.selected == key;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Semantics(
        selected: chosen,
        child: OutlinedButton(
          onPressed: _locked ? null : () => _choose(key),
          style: OutlinedButton.styleFrom(
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.all(14),
            minimumSize: const Size.fromHeight(52),
            foregroundColor: scheme.onSurface,
            disabledForegroundColor: scheme.onSurface,
            backgroundColor: chosen ? scheme.primaryContainer : null,
            side: BorderSide(
              color: chosen ? scheme.primary : scheme.outlineVariant,
              width: chosen ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                chosen ? Icons.radio_button_checked : Icons.radio_button_off,
                size: 20,
              ),
              const SizedBox(width: 10),
              Text(key, style: theme.textTheme.titleSmall),
              const SizedBox(width: 10),
              Expanded(child: Text(text, style: theme.textTheme.bodyMedium)),
            ],
          ),
        ),
      ),
    );
  }
}

class _NumberGrid extends StatelessWidget {
  const _NumberGrid({
    required this.answers,
    required this.entries,
    required this.current,
  });
  final List<_Answer> answers;
  final List<MockEntry> entries;
  final int current;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), scheme = theme.colorScheme;
    Widget legend(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16),
        const SizedBox(width: 4),
        Flexible(child: Text(text)),
      ],
    );
    return SafeArea(
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
        children: [
          Text('Questões', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              legend(Icons.check, 'Respondida'),
              legend(Icons.help_outline, 'Chute'),
              legend(Icons.crop_square, 'Em branco'),
              legend(Icons.block, 'Anulada'),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, a) in answers.indexed)
                _tile(context, scheme, theme, i, a),
            ],
          ),
        ],
      ),
    );
  }

  Widget _tile(
    BuildContext context,
    ColorScheme scheme,
    ThemeData theme,
    int i,
    _Answer a,
  ) {
    final annulled = entries[i].item.annulled;
    final (icon, state, color) = annulled
        ? (Icons.block, 'anulada', scheme.surfaceContainerHighest)
        : a.selected == null
        ? (Icons.crop_square, 'em branco', scheme.surface)
        : a.guessed
        ? (Icons.help_outline, 'chute', scheme.tertiaryContainer)
        : (Icons.check, 'respondida', scheme.primaryContainer);
    return Semantics(
      button: true,
      label: 'Questão ${i + 1}, $state${i == current ? ', atual' : ''}',
      excludeSemantics: true,
      child: Material(
        color: color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: i == current ? scheme.primary : scheme.outlineVariant,
            width: i == current ? 3 : 1,
          ),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => Navigator.pop(context, i),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('${i + 1}', style: theme.textTheme.labelLarge),
                  Icon(icon, size: 14),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
