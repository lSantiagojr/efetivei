import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/ritmo_tokens.dart';
import '../../../../app/widgets/smooth_progress.dart';

class DesktopQuestionLayout extends StatefulWidget {
  const DesktopQuestionLayout({
    super.key,
    required this.position,
    required this.total,
    required this.answered,
    required this.time,
    required this.question,
    required this.map,
    this.footer,
    required this.titleFocus,
    required this.onChoose,
    this.onConfirm,
    this.onPrevious,
    this.onNext,
    this.toolsBuilder,
    this.assistantAction,
  });

  final int position, total, answered;
  final String time;
  final Widget question, map;
  final Widget? footer;
  final FocusNode titleFocus;
  final ValueChanged<String> onChoose;
  final VoidCallback? onConfirm, onPrevious, onNext;
  final Widget Function(int position)? toolsBuilder;
  final Widget? assistantAction;

  static void closeTools(BuildContext context) {
    context
        .findAncestorStateOfType<_DesktopQuestionLayoutState>()
        ?._selectTools(false);
  }

  @override
  State<DesktopQuestionLayout> createState() => _DesktopQuestionLayoutState();
}

class _DesktopQuestionLayoutState extends State<DesktopQuestionLayout> {
  bool _tools = false;
  bool _toolsOpened = false;

  void _selectTools(bool value) {
    setState(() {
      _tools = value;
      _toolsOpened = _toolsOpened || value;
    });
    if (!value) widget.titleFocus.requestFocus();
  }

  KeyEventResult _key(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent ||
        ModalRoute.of(context)?.isCurrent != true ||
        HardwareKeyboard.instance.isControlPressed ||
        HardwareKeyboard.instance.isAltPressed ||
        HardwareKeyboard.instance.isMetaPressed) {
      return KeyEventResult.ignored;
    }
    final focused = FocusManager.instance.primaryFocus?.context;
    if (focused?.findAncestorWidgetOfExactType<EditableText>() != null ||
        focused?.widget is EditableText) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    final label = key.keyLabel.toUpperCase();
    if (const ['A', 'B', 'C', 'D', 'E'].contains(label)) {
      widget.onChoose(label);
    } else if (key == LogicalKeyboardKey.enter &&
        widget.titleFocus.hasFocus &&
        widget.onConfirm != null) {
      widget.onConfirm!();
    } else if (key == LogicalKeyboardKey.arrowLeft &&
        widget.onPrevious != null) {
      widget.onPrevious!();
    } else if (key == LogicalKeyboardKey.arrowRight && widget.onNext != null) {
      widget.onNext!();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final inset = width < 1200 ? 16.0 : 24.0;
    final gap = width < 1200 ? 16.0 : 20.0;
    final side = math.min(620.0, math.max(360.0, width * .34));
    final theme = Theme.of(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1672),
        child: Padding(
          padding: EdgeInsets.all(inset),
          child: Column(
            children: [
              Row(
                children: [
                  const Icon(Icons.timer_outlined),
                  const SizedBox(width: 8),
                  Flexible(flex: 2, child: Text(widget.time)),
                  const SizedBox(width: 24),
                  Expanded(
                    child: SmoothProgress(widget.answered / widget.total),
                  ),
                  const SizedBox(width: 12),
                  Flexible(
                    flex: 2,
                    child: Text(
                      '${widget.answered}/${widget.total} respondidas',
                      textAlign: TextAlign.end,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Focus(
                        canRequestFocus: false,
                        onKeyEvent: _key,
                        child: Column(
                          children: [
                            Focus(
                              focusNode: widget.titleFocus,
                              autofocus: true,
                              child: Semantics(
                                header: true,
                                child: Text(
                                  'Questão ${widget.position + 1} de ${widget.total}',
                                  style: theme.textTheme.titleLarge?.copyWith(
                                    fontFamily:
                                        theme.textTheme.bodyLarge?.fontFamily,
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    maxWidth: 680,
                                  ),
                                  child: widget.question,
                                ),
                              ),
                            ),
                            if (widget.footer != null) widget.footer!,
                            if (widget.assistantAction != null)
                              widget.assistantAction!,
                            const Padding(
                              padding: EdgeInsets.all(8),
                              child: Text(
                                'A–E  Escolher   ·   Enter  Confirmar   ·   ← →  Navegar',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(width: gap),
                    SizedBox(
                      width: side,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: theme.colorScheme.surface,
                          border: Border.all(
                            color: theme.colorScheme.outlineVariant,
                          ),
                          borderRadius: BorderRadius.circular(
                            RitmoTokens.panelRadius,
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(RitmoTokens.columnGap),
                          child: Column(
                            children: [
                              if (widget.toolsBuilder != null)
                                SegmentedButton<bool>(
                                  segments: const [
                                    ButtonSegment(
                                      value: false,
                                      label: Text('Mapa'),
                                    ),
                                    ButtonSegment(
                                      value: true,
                                      label: Text('Ferramentas'),
                                    ),
                                  ],
                                  selected: {_tools},
                                  onSelectionChanged: (values) =>
                                      _selectTools(values.single),
                                ),
                              Expanded(
                                child: IndexedStack(
                                  index: _tools && widget.toolsBuilder != null
                                      ? 1
                                      : 0,
                                  children: [
                                    ExcludeFocus(
                                      excluding:
                                          _tools && widget.toolsBuilder != null,
                                      child: Focus(
                                        canRequestFocus: false,
                                        onKeyEvent: _key,
                                        child: widget.map,
                                      ),
                                    ),
                                    if (_toolsOpened &&
                                        widget.toolsBuilder != null)
                                      ExcludeFocus(
                                        excluding: !_tools,
                                        child: widget.toolsBuilder!(
                                          widget.position,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
