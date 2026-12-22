import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/ritmo_tokens.dart';
import '../../../../app/widgets/smooth_progress.dart';
import '../../../../app/widgets/app_panel.dart';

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
    this.eyebrow,
    this.scrollController,
    this.headerInAppBar = false,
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
  final String? eyebrow;
  final ScrollController? scrollController;
  final bool headerInAppBar;
  final FocusNode titleFocus;
  final ValueChanged<String> onChoose;
  final VoidCallback? onConfirm, onPrevious, onNext;
  final Widget Function(int position)? toolsBuilder;
  final Widget? assistantAction;

  static Widget header({
    required String title,
    required String time,
    required int answered,
    required int total,
  }) => Row(
    children: [
      Flexible(
        child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      const SizedBox(width: 24),
      Expanded(flex: 3, child: _progress(time, answered, total)),
    ],
  );

  static Widget _progress(String time, int answered, int total) => Builder(
    builder: (context) => DefaultTextStyle(
      style: Theme.of(context).textTheme.bodyMedium!,
      child: Row(
        children: [
          const Icon(Icons.timer_outlined, size: 18),
          const SizedBox(width: 8),
          Flexible(
            flex: 2,
            child: Text(time, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(width: 12),
          Expanded(child: SmoothProgress(answered / total)),
          const SizedBox(width: 12),
          Flexible(
            flex: 2,
            child: Text(
              '$answered/$total respondidas',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ),
  );

  static void closeTools(BuildContext context) {
    context
        .findAncestorStateOfType<_DesktopQuestionLayoutState>()
        ?._selectTools(false);
  }

  static bool isMaterialWide(BuildContext context) =>
      context.findAncestorStateOfType<_DesktopQuestionLayoutState>()?._wide ??
      false;

  static bool setMaterialWide(BuildContext context, bool wide) {
    final state = context
        .findAncestorStateOfType<_DesktopQuestionLayoutState>();
    if (state == null) return false;
    state._setWide(wide);
    return true;
  }

  @override
  State<DesktopQuestionLayout> createState() => _DesktopQuestionLayoutState();
}

class _DesktopQuestionLayoutState extends State<DesktopQuestionLayout> {
  bool _tools = false;
  bool _toolsOpened = false;
  bool _wide = false;

  void _setWide(bool value) {
    if (_wide != value) setState(() => _wide = value);
  }

  void _selectTools(bool value) {
    setState(() {
      _tools = value;
      if (!value) _wide = false;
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
          padding: EdgeInsets.symmetric(horizontal: inset),
          child: Column(
            children: [
              if (!widget.headerInAppBar)
                SizedBox(
                  height: 28,
                  child: DesktopQuestionLayout._progress(
                    widget.time,
                    widget.answered,
                    widget.total,
                  ),
                ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 16),
                  child: LayoutBuilder(
                    builder: (context, constraints) => Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Expanded(
                          child: Offstage(
                            offstage: _wide,
                            child: OverflowBox(
                              alignment: Alignment.topLeft,
                              minWidth: constraints.maxWidth - side - gap,
                              maxWidth: constraints.maxWidth - side - gap,
                              child: ExcludeFocus(
                                excluding: _wide,
                                child: Focus(
                                  canRequestFocus: false,
                                  onKeyEvent: _key,
                                  child: SingleChildScrollView(
                                    controller: widget.scrollController,
                                    padding: const EdgeInsets.only(right: 15),
                                    child: AppPanel(
                                      margin: EdgeInsets.zero,
                                      padding: EdgeInsets.all(
                                        width >= 1600
                                            ? 36
                                            : width >= 1200
                                            ? 24
                                            : 16,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          if (widget.eyebrow != null)
                                            Text(
                                              widget.eyebrow!,
                                              style: theme.textTheme.labelLarge
                                                  ?.copyWith(
                                                    color: theme
                                                        .colorScheme
                                                        .primary,
                                                  ),
                                            ),
                                          Focus(
                                            focusNode: widget.titleFocus,
                                            autofocus: true,
                                            child: Semantics(
                                              header: true,
                                              child: Text(
                                                'Questão ${widget.position + 1} de ${widget.total}',
                                                style: theme
                                                    .textTheme
                                                    .titleLarge
                                                    ?.copyWith(
                                                      fontFamily: theme
                                                          .textTheme
                                                          .bodyLarge
                                                          ?.fontFamily,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(height: 12),
                                          widget.question,
                                          if (widget.assistantAction != null)
                                            widget.assistantAction!,
                                          if (widget.footer != null) ...[
                                            const Divider(height: 24),
                                            widget.footer!,
                                          ],
                                          const SizedBox(height: 12),
                                          Text(
                                            'A–E  Escolher   ·   Enter  Confirmar   ·   ← →  Navegar',
                                            textAlign: TextAlign.center,
                                            style: theme.textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        if (!_wide) SizedBox(width: gap),
                        SizedBox(
                          width: _wide
                              ? math.min(1100, constraints.maxWidth)
                              : side,
                          height: constraints.maxHeight,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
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
                              const SizedBox(height: 10),
                              Expanded(
                                child: Align(
                                  alignment: Alignment.topCenter,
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
                                      padding: const EdgeInsets.all(16),
                                      child: Stack(
                                        children: [
                                          Offstage(
                                            offstage: _tools,
                                            child: ExcludeFocus(
                                              excluding: _tools,
                                              child: widget.map,
                                            ),
                                          ),
                                          if (_toolsOpened &&
                                              widget.toolsBuilder != null)
                                            Offstage(
                                              offstage: !_tools,
                                              child: ExcludeFocus(
                                                excluding: !_tools,
                                                child: widget.toolsBuilder!(
                                                  widget.position,
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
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
              ),
            ],
          ),
        ),
      ),
    );
  }
}
