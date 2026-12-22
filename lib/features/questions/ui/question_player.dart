import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/adaptive_layout.dart';
import '../../../app/layout/breakpoints.dart';
import 'widgets/desktop_question_layout.dart';
import 'assistant/explain_with_assistant_button.dart';
import 'tools/question_tools_panel.dart';
import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/widgets/action_button.dart';
import '../../../app/widgets/app_panel.dart';
import '../../../app/widgets/option_tile.dart';
import '../../mock/ui/mock_format.dart' show formatClock;
import '../../mock/ui/widgets/question_view.dart';
import '../domain/question_display.dart';
import '../domain/question_round.dart';
import 'question_map.dart';
import 'round_ending.dart';
import 'widgets/subject_report.dart';

enum RoundNext { retryIncorrect, more, changeContent }

class QuestionPlayerScreen extends StatefulWidget {
  const QuestionPlayerScreen({
    super.key,
    required this.round,
    required this.clock,
    required this.saveAnswer,
    required this.submitAnswers,
    this.firstName,
    this.avatar,
    this.isFavorite,
    this.setFavorite,
    this.onDelivered,
    this.toolsBuilder,
    this.assistantAction,
  });

  final Widget Function(int position)? toolsBuilder;
  final Widget? assistantAction;
  final QuestionRound round;
  final DateTime Function() clock;
  final Future<bool?> Function(RoundAnswer) saveAnswer;
  final Future<List<bool>?> Function(List<RoundAnswer>) submitAnswers;
  final String? firstName;
  final ImageProvider? avatar;
  final bool Function(String)? isFavorite;
  final Future<bool> Function(String, bool)? setFavorite;
  final Future<String?> Function(DateTime deliveredAt)? onDelivered;

  @override
  State<QuestionPlayerScreen> createState() => _QuestionPlayerScreenState();
}

class _QuestionPlayerScreenState extends State<QuestionPlayerScreen> {
  final _scroll = ScrollController();
  final _titleFocus = FocusNode();
  final _favorites = <String, bool>{};
  final _pendingChoices = <int, String>{};
  Timer? _timer;
  Route<dynamic>? _overlay;
  bool _saving = false, _submitting = false, _finished = false;
  bool _expired = false, _changingFavorite = false;
  bool _reviewing = false;
  final _tools = QuestionToolsController();
  int? _remaining;
  String? _deliveryFeedback;

  QuestionRound get _round => widget.round;
  bool get _immediate => _round.mode == CorrectionMode.immediate;
  bool get _locked => _saving || _submitting || _reviewing;
  bool get _canNavigate => !_locked || _reviewing;
  // Na correção, a última questão não sai sozinha: a saída é o botão voltar.
  bool get _canNext =>
      _canNavigate &&
      !(_reviewing && _round.index + 1 >= _round.entries.length);
  bool get _hasOverlay => _overlay?.isActive ?? false;

  Future<T?> _pushOverlay<T>(Route<T> route) async {
    _overlay = route;
    try {
      return await Navigator.of(context).push(route);
    } finally {
      if (identical(_overlay, route)) _overlay = null;
    }
  }

  @override
  void initState() {
    super.initState();
    _remaining = _round.remainingSeconds(widget.clock());
    if (_remaining != null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _checkTime());
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _checkTime();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!isDesktop(context)) _promotePending();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _tools.dispose();
    _scroll.dispose();
    _titleFocus.dispose();
    super.dispose();
  }

  bool _checkTime() {
    if (_finished) return false;
    final remaining = _round.remainingSeconds(widget.clock());
    if (remaining != _remaining) setState(() => _remaining = remaining);
    if (remaining != 0) return !_submitting;
    _expired = true;
    if (_locked) return false;
    final overlay = _overlay;
    if (overlay != null && overlay.isActive) {
      Navigator.of(context).removeRoute(overlay);
    }
    unawaited(_deliver());
    return false;
  }

  void _go(int index) {
    if (!_reviewing && (_locked || !_checkTime())) return;
    setState(() {
      if (_reviewing) {
        _round.index = index;
      } else {
        final previous = _round.current;
        final hasPending = _pendingChoices.containsKey(_round.index);
        _round.visit(index);
        if (hasPending) previous.skipped = false;
      }
    });
    if (_scroll.hasClients) _scroll.jumpTo(0);
    if (isDesktop(context)) _titleFocus.requestFocus();
  }

  void _next() {
    if (_round.index + 1 < _round.entries.length) {
      _go(_round.index + 1);
    } else if (!_reviewing) {
      _askDelivery();
    }
  }

  void _choose(String choice) {
    if (!_checkTime()) return;
    setState(() {
      if (isDesktop(context) && !_immediate) {
        _pendingChoices[_round.index] = choice;
      } else {
        _round.current.choice = choice;
      }
      if (isDesktop(context)) _round.current.skipped = false;
    });
  }

  void _confirmDeferred() {
    if (_locked || !_checkTime()) return;
    final choice = _pendingChoices[_round.index];
    if (choice == null) return;
    setState(
      () => _round.current.choice = _pendingChoices.remove(_round.index),
    );
  }

  void _promotePending() {
    for (final item in _pendingChoices.entries) {
      _round.entries[item.key].choice = item.value;
    }
    _pendingChoices.clear();
  }

  Future<void> _confirm() async {
    final entry = _round.current;
    final answer = entry.answer;
    if (_locked || answer == null || entry.correct != null) return;
    setState(() => _saving = true);
    bool? correct;
    try {
      correct = await widget.saveAnswer(answer);
    } catch (_) {
      correct = null;
    }
    if (!mounted) return;
    setState(() {
      entry.correct = correct;
      _saving = false;
    });
    if (correct == null) _message('A resposta não foi salva. Tente novamente.');
  }

  Future<void> _askDelivery() async {
    if (_locked || _hasOverlay || _finished) return;
    if (!_checkTime()) return;
    final open = _round.open
        .where((index) => !_pendingChoices.containsKey(index))
        .toList();
    if (open.isNotEmpty ||
        (isDesktop(context) && _round.entries.any((e) => e.marked))) {
      if (open.isNotEmpty) _go(open.first);
      final deliver = await _dialog(
        title: open.isEmpty
            ? 'Questões marcadas para revisar'
            : open.length == 1
            ? 'Falta 1 questão'
            : 'Faltam ${open.length} questões',
        message: open.isEmpty
            ? 'Confira as questões marcadas antes de entregar.'
            : _immediate
            ? 'Você está na primeira questão sem confirmação.'
            : 'Você está na primeira questão em branco.',
        cancel: 'Continuar respondendo',
        confirm: 'Entregar mesmo assim',
        pending: isDesktop(context)
            ? [
                ...{
                  ...open,
                  for (final (i, e) in _round.entries.indexed)
                    if (e.marked) i,
                },
              ]
            : null,
      );
      if (!mounted || !deliver || !_checkTime()) return;
    }
    await _deliver();
  }

  Future<void> _deliver() async {
    if (_saving || _finished) return;
    final deliveredAt = widget.clock();
    if (_round.remainingSeconds(deliveredAt) == 0) _expired = true;
    if (!_immediate) {
      setState(() {
        _promotePending();
        _saving = true;
        _submitting = true;
      });
      final drafts = _round.drafts;
      List<bool>? results;
      try {
        results = drafts.isEmpty
            ? const <bool>[]
            : await widget.submitAnswers([
                for (final entry in drafts) entry.answer!,
              ]);
      } catch (_) {
        results = null;
      }
      if (!mounted) return;
      if (results == null || results.length != drafts.length) {
        setState(() => _saving = false);
        return;
      }
      for (final (i, correct) in results.indexed) {
        drafts[i].correct = correct;
      }
    }
    _timer?.cancel();
    final onDelivered = widget.onDelivered;
    if (onDelivered != null) _deliveryFeedback = await onDelivered(deliveredAt);
    if (!mounted) return;
    setState(() {
      _saving = false;
      _finished = true;
    });
  }

  Future<bool> _dialog({
    required String title,
    required String message,
    required String cancel,
    required String confirm,
    List<int>? pending,
  }) async {
    final navigator = Navigator.of(context);
    final result = await _pushOverlay(
      DialogRoute<bool>(
        context: context,
        themes: InheritedTheme.capture(from: context, to: navigator.context),
        animationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        barrierColor:
            DialogTheme.of(context).barrierColor ??
            Theme.of(context).dialogTheme.barrierColor ??
            Theme.of(context).colorScheme.scrim.withValues(alpha: .54),
        builder: (context) {
          return AlertDialog(
            scrollable: true,
            title: Text(title),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(message),
                if (pending != null)
                  for (final index in pending)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context, false);
                        _go(index);
                      },
                      child: Text(
                        'Questão ${index + 1}${_round.entries[index].marked ? " · Revisar" : ""}',
                      ),
                    ),
              ],
            ),
            actions: [
              TextButton(
                style: _touch,
                onPressed: () => Navigator.pop(context, false),
                child: Text(cancel),
              ),
              TextButton(
                style: _touch,
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirm),
              ),
            ],
          );
        },
      ),
    );
    return result ?? false;
  }

  Future<void> _exit() async {
    if (_reviewing) {
      _tools.discardAll();
      setState(() => _reviewing = false);
      return;
    }
    if (_saving || _hasOverlay) return;
    if (_finished) {
      Navigator.pop(context);
      return;
    }
    final exit = await _dialog(
      title: 'Sair do treino?',
      message: _immediate
          ? 'As respostas confirmadas ficam no histórico.'
          : 'A rodada será encerrada. As respostas precisam ser entregues '
                'para entrar no histórico.',
      cancel: 'Continuar rodada',
      confirm: 'Sair da rodada',
    );
    if (mounted && exit) Navigator.pop(context);
  }

  void _message(String text) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));

  QuestionMapState _state(RoundEntry entry, {int? position}) {
    if (_reviewing && entry.correct == null) {
      return isDesktop(context)
          ? QuestionMapState.blank
          : entry.marked
          ? QuestionMapState.review
          : QuestionMapState.blank;
    }
    if ((_immediate && entry.choice != null && entry.correct == null) ||
        (isDesktop(context) && _pendingChoices.containsKey(position))) {
      return entry.marked
          ? QuestionMapState.reviewPending
          : QuestionMapState.pending;
    }
    if (entry.correct == false) return QuestionMapState.incorrect;
    if (entry.correct != null || !_immediate && entry.choice != null) {
      return entry.marked
          ? QuestionMapState.reviewAnswered
          : QuestionMapState.answered;
    }
    if (entry.marked && !isDesktop(context)) return QuestionMapState.review;
    if (entry.skipped) return QuestionMapState.skipped;
    return QuestionMapState.unseen;
  }

  Future<void> _showMap() async {
    if (_hasOverlay || !_checkTime()) return;
    final navigator = Navigator.of(context);
    final localizations = MaterialLocalizations.of(context);
    final selected = await _pushOverlay(
      ModalBottomSheetRoute<int>(
        capturedThemes: InheritedTheme.capture(
          from: context,
          to: navigator.context,
        ),
        barrierLabel: localizations.scrimLabel,
        barrierOnTapHint: localizations.scrimOnTapHint(
          localizations.bottomSheetLabel,
        ),
        modalBarrierColor: Theme.of(context).bottomSheetTheme.modalBarrierColor,
        isScrollControlled: true,
        showDragHandle: true,
        sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
            ? AnimationStyle.noAnimation
            : null,
        builder: (context) {
          return QuestionMap(
            states: _round.entries.map(_state).toList(),
            currentIndex: _round.index,
            onSelect: (index) => Navigator.pop(context, index),
          );
        },
      ),
    );
    if (mounted && selected != null) _go(selected);
  }

  Future<void> _favorite(String id, bool enabled) async {
    setState(() => _changingFavorite = true);
    bool saved;
    try {
      saved = await widget.setFavorite!(id, enabled);
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      _changingFavorite = false;
      if (saved) _favorites[id] = enabled;
    });
    if (!saved) _message('Não foi possível salvar a favorita.');
  }

  static const _touch = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(48, 48)),
    visualDensity: VisualDensity.standard,
  );

  @override
  Widget build(BuildContext context) {
    if (_finished && !_reviewing) return _result(context);
    final entry = _round.current;
    final question = entry.question;
    final favorite =
        _favorites[question.id] ?? widget.isFavorite?.call(question.id);
    final details = question.details;
    final options = (details['options'] as Map).cast<String, String>();
    final answer = details['answer'] as String;
    final corrected = entry.correct != null || _reviewing;
    final pendingChoice = _pendingChoices[_round.index];
    final selectedChoice = _reviewing && entry.correct == null
        ? null
        : pendingChoice ?? entry.choice;
    final desktop = isDesktop(context);
    final children = <Widget>[
      if (!desktop && _remaining != null)
        Text('Tempo restante · ${formatClock(_remaining!)}'),
      if (!desktop) Text('${question.subjectLabel} · ${question.topic}'),
      Wrap(
        spacing: 4,
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
            tooltip: entry.marked
                ? 'Remover marca de revisão'
                : 'Marcar para revisar',
            isSelected: entry.marked,
            onPressed: _locked
                ? null
                : () {
                    if (_checkTime()) {
                      setState(() => entry.marked = !entry.marked);
                    }
                  },
            icon: const Icon(Icons.flag_outlined),
            selectedIcon: const Icon(Icons.flag),
          ),
          if (favorite != null && widget.setFavorite != null)
            IconButton(
              constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
              tooltip: favorite ? 'Remover favorita' : 'Favoritar questão',
              onPressed: _changingFavorite || _locked
                  ? null
                  : () => _favorite(question.id, !favorite),
              icon: Icon(favorite ? Icons.star : Icons.star_border),
            ),
          if (!desktop &&
              !_reviewing &&
              (entry.choice == null || _immediate && !corrected))
            TextButton(
              style: _touch,
              onPressed: _locked
                  ? null
                  : () {
                      if (!_checkTime()) return;
                      setState(() => entry.skipped = true);
                      _next();
                    },
              child: const Text('Pular'),
            ),
        ],
      ),
      if ((_immediate && entry.choice != null || pendingChoice != null) &&
          !corrected)
        Semantics(
          liveRegion: true,
          child: const Text('Escolhida, falta confirmar'),
        ),
      if (details['style'] case final String style) Text('Estilo $style'),
      if (details['notice'] case final String notice) Text(notice),
      QuestionView(
        details: {
          ...details,
          if (details['prompt'] case final String prompt)
            'prompt': displayQuestionPrompt(prompt),
        },
      ),
      const SizedBox(height: 16),
      for (final option in options.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: OptionTile(
            leading: Text(option.key),
            state: switch ((
              corrected,
              option.key == selectedChoice,
              option.key == answer,
            )) {
              (true, _, true) => OptionState.correct,
              (true, true, false) => OptionState.incorrect,
              (false, true, _) => OptionState.selected,
              _ => OptionState.neutral,
            },
            onTap: corrected || _locked
                ? null
                : () {
                    _choose(option.key);
                  },
            child: Text(option.value),
          ),
        ),
      if (corrected)
        Semantics(
          liveRegion: true,
          child: AppPanel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(switch (entry.correct) {
                  true => 'Resposta correta',
                  false => 'Resposta incorreta',
                  null => 'Em branco',
                }),
                Text('Gabarito · $answer — ${options[answer]}'),
                if (details['explanation'] case final String explanation)
                  Text(explanation),
              ],
            ),
          ),
        ),
      if (!desktop && (!_submitting || _saving))
        TextButton(
          style: _touch,
          onPressed: _saving ? null : _askDelivery,
          child: Text(_submitting ? 'Entregando…' : 'Entregar rodada'),
        ),
    ];
    final content = desktop
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          )
        : _list(controller: _scroll, children: children);
    final footer = SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: RitmoTokens.pageInset),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_immediate && !corrected && !_reviewing)
              ActionButton(
                style: _touch,
                onPressed: entry.choice == null || _locked ? null : _confirm,
                child: Text(_saving ? 'Salvando…' : 'Confirmar resposta'),
              ),
            if (_submitting && !_saving && !_reviewing) ...[
              Semantics(
                liveRegion: true,
                child: const Text('A entrega não foi salva.'),
              ),
              ActionButton(
                style: _touch,
                onPressed: _deliver,
                child: const Text('Tentar entregar de novo'),
              ),
            ],
            QuestionNavigationBar(
              onPrevious: !_canNavigate || _round.index == 0
                  ? null
                  : () => _go(_round.index - 1),
              onNext: _canNext ? _next : null,
            ),
          ],
        ),
      ),
    );
    return PopScope<RoundNext>(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _exit();
      },
      child: Scaffold(
        appBar: AppBar(
          toolbarHeight: desktop ? 76 : null,
          leading: BackButton(onPressed: _exit),
          title: desktop
              ? DesktopQuestionLayout.header(
                  title: _reviewing ? 'Correção' : 'Treino',
                  time: _remaining == null
                      ? 'Sem limite de tempo'
                      : 'Tempo restante · ${formatClock(_remaining!)}',
                  answered: _round.entries.length - _round.open.length,
                  total: _round.entries.length,
                )
              : questionTitle(_round.index + 1, _round.entries.length),
          actions: [
            if (desktop && !_reviewing)
              TextButton(
                onPressed: _locked ? null : _askDelivery,
                child: const Text('Entregar rodada'),
              ),
            if (!desktop)
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Mapa de questões',
                onPressed: _locked ? null : _showMap,
                icon: const Icon(Icons.grid_view_outlined),
              ),
          ],
        ),
        bottomNavigationBar: desktop ? null : footer,
        body: SafeArea(
          bottom: false,
          child: desktop
              ? DesktopQuestionLayout(
                  position: _round.index,
                  total: _round.entries.length,
                  answered: _round.entries.length - _round.open.length,
                  time: _remaining == null
                      ? 'Sem limite de tempo'
                      : 'Tempo restante · ${formatClock(_remaining!)}',
                  question: content,
                  scrollController: _scroll,
                  headerInAppBar: true,
                  eyebrow: '${question.subjectLabel} · ${question.topic}',
                  footer: Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(
                        onPressed: _canNavigate && _round.index > 0
                            ? () => _go(_round.index - 1)
                            : null,
                        child: const Text('Anterior'),
                      ),
                      if (!_reviewing &&
                          pendingChoice == null &&
                          (entry.choice == null || _immediate && !corrected))
                        TextButton(
                          onPressed: _locked
                              ? null
                              : () {
                                  if (!_checkTime()) return;
                                  setState(() => entry.skipped = true);
                                  _next();
                                },
                          child: const Text('Pular'),
                        ),
                      if (!corrected &&
                          !_reviewing &&
                          (_immediate || pendingChoice != null))
                        ActionButton(
                          style: _touch,
                          onPressed: selectedChoice == null || _locked
                              ? null
                              : _immediate
                              ? _confirm
                              : _confirmDeferred,
                          child: Text(
                            _saving ? 'Salvando…' : 'Confirmar resposta',
                          ),
                        ),
                      if (_submitting && !_saving && !_reviewing) ...[
                        Semantics(
                          liveRegion: true,
                          child: const Text('A entrega não foi salva.'),
                        ),
                        ActionButton(
                          onPressed: _deliver,
                          child: const Text('Tentar entregar de novo'),
                        ),
                      ],
                      OutlinedButton(
                        onPressed: _canNext ? _next : null,
                        child: Text(
                          !_reviewing &&
                                  _round.index == _round.entries.length - 1
                              ? 'Entregar'
                              : 'Próxima',
                        ),
                      ),
                    ],
                  ),
                  map: ListenableBuilder(
                    listenable: _tools,
                    builder: (context, _) => QuestionMap(
                      states: [
                        for (final (i, entry) in _round.entries.indexed)
                          _state(entry, position: i),
                      ],
                      subjects: _round.entries
                          .map((e) => e.question.subjectLabel)
                          .toList(),
                      currentIndex: _round.index,
                      onSelect: _go,
                      desktop: true,
                      marked: [for (final e in _round.entries) e.marked],
                      annotated: [
                        for (var i = 0; i < _round.entries.length; i++)
                          _tools.hasAnnotation(i),
                      ],
                      revealErrors: _immediate || _reviewing,
                    ),
                  ),
                  titleFocus: _titleFocus,
                  onChoose: (key) {
                    if (!corrected && !_locked && options.containsKey(key)) {
                      _choose(key);
                    }
                  },
                  onConfirm: _immediate && !corrected && !_locked
                      ? _confirm
                      : !_immediate && !_locked && pendingChoice != null
                      ? _confirmDeferred
                      : !_immediate && !_locked && entry.choice != null
                      ? _next
                      : null,
                  onPrevious: _canNavigate && _round.index > 0
                      ? () => _go(_round.index - 1)
                      : null,
                  onNext: _canNext ? _next : null,
                  toolsBuilder:
                      widget.toolsBuilder ??
                      (position) => Builder(
                        builder: (toolsContext) => QuestionToolsPanel(
                          controller: _tools,
                          position: position,
                          subject: question.subjectLabel,
                          topic: question.topic,
                          onClose: () =>
                              DesktopQuestionLayout.closeTools(toolsContext),
                        ),
                      ),
                  assistantAction: !corrected
                      ? null
                      : widget.assistantAction ??
                            ExplainWithAssistantButton(
                              question: AssistantQuestion(
                                passage: details['passage'] as String?,
                                prompt: displayQuestionPrompt(
                                  (details['prompt'] as String?) ?? '',
                                ),
                                alternatives: options,
                                selectedAnswer: selectedChoice,
                                correctAnswer: answer,
                              ),
                            ),
                )
              : content,
        ),
      ),
    );
  }

  Widget _list({
    required List<Widget> children,
    ScrollController? controller,
  }) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isDesktop(context) ? 680 : 620),
      child: ListView(
        controller: controller,
        padding: const EdgeInsets.all(RitmoTokens.pageInset),
        children: children,
      ),
    ),
  );

  Widget _result(BuildContext context) {
    final scores = _round.subjectScores;
    return Scaffold(
      appBar: AppBar(title: const Text('Resultado')),
      body: SafeArea(
        child: _list(
          children: [
            RoundEnding(
              correct: _round.correct,
              total: _round.entries.length,
              firstName: widget.firstName,
              avatar: widget.avatar,
            ),
            if (_expired) const Text('O tempo acabou.'),
            if (_deliveryFeedback case final String feedback) Text(feedback),
            const SizedBox(height: 12),
            Text('Por matéria', style: Theme.of(context).textTheme.titleMedium),
            SubjectReport(scores),
            if (isDesktop(context))
              OutlinedButton(
                onPressed: () {
                  setState(() {
                    _reviewing = true;
                    _round.index = 0;
                  });
                },
                child: const Text('Rever correção'),
              ),
            const SizedBox(height: 12),
            if (_round.incorrectIds.isNotEmpty)
              ActionButton(
                style: _touch,
                onPressed: () =>
                    Navigator.pop(context, RoundNext.retryIncorrect),
                child: const Text('Refazer as que errei'),
              ),
            OutlinedButton(
              style: _touch,
              onPressed: () => Navigator.pop(context, RoundNext.more),
              child: const Text('Mais questões destas'),
            ),
            TextButton(
              style: _touch,
              onPressed: () => Navigator.pop(context, RoundNext.changeContent),
              child: const Text('Trocar conteúdo'),
            ),
          ],
        ),
      ),
    );
  }
}
