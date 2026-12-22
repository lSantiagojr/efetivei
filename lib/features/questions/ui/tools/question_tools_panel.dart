import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/ritmo_tokens.dart';
import '../../../../app/layout/breakpoints.dart';
import '../widgets/desktop_question_layout.dart';
import 'question_tools_controller.dart';
import 'question_sketch.dart';
import 'question_material.dart';

export 'question_tools_controller.dart';

class QuestionToolsPanel extends StatefulWidget {
  const QuestionToolsPanel({
    super.key,
    required this.controller,
    required this.position,
    required this.onClose,
    this.subject = '',
    this.topic = '',
    this.footnote = 'Disponível até sair da correção.',
  });

  final String footnote, subject, topic;
  final QuestionToolsController controller;
  final int position;
  final VoidCallback onClose;

  @override
  State<QuestionToolsPanel> createState() => _QuestionToolsPanelState();
}

class _QuestionToolsPanelState extends State<QuestionToolsPanel> {
  final _notes = TextEditingController();
  final _noteScroll = ScrollController();
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _syncNote();
    widget.controller.addListener(_syncNote);
  }

  @override
  void didUpdateWidget(covariant QuestionToolsPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_syncNote);
      widget.controller.addListener(_syncNote);
    }
    _syncNote();
  }

  void _syncNote() {
    final value = widget.controller.noteAt(widget.position);
    if (_notes.text != value) _notes.text = value;
  }

  @override
  void dispose() {
    widget.controller.removeListener(_syncNote);
    _notes.dispose();
    _noteScroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FocusScope(
    debugLabel: 'QuestionTools',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.start,
          spacing: RitmoTokens.spacingUnit,
          children: [
            for (final (index, title) in [
              'Notas',
              'Rascunho',
              'Material',
            ].indexed)
              ChoiceChip(
                label: Text(title),
                selected: _tab == index,
                onSelected: (_) {
                  if (index != 2) {
                    DesktopQuestionLayout.setMaterialWide(context, false);
                  }
                  setState(() => _tab = index);
                },
              ),
            IconButton(
              tooltip: 'Fechar ferramentas',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close),
            ),
          ],
        ),
        const SizedBox(height: RitmoTokens.columnGap),
        Expanded(
          child: IndexedStack(
            index: _tab,
            sizing: StackFit.expand,
            children:
                [
                      if (isDesktop(context))
                        _desktopNotes(context)
                      else
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Notas · Questão ${widget.position + 1}',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: RitmoTokens.spacingUnit),
                            Expanded(
                              child: TextField(
                                key: ValueKey(widget.position),
                                controller: _notes,
                                onChanged: (value) => widget.controller.setNote(
                                  widget.position,
                                  value,
                                ),
                                keyboardType: TextInputType.multiline,
                                expands: true,
                                maxLines: null,
                                textAlignVertical: TextAlignVertical.top,
                                decoration: const InputDecoration(
                                  hintText: 'Escreva aqui…',
                                  border: OutlineInputBorder(),
                                ),
                              ),
                            ),
                            const SizedBox(height: RitmoTokens.spacingUnit),
                            Text(widget.footnote),
                          ],
                        ),
                      QuestionSketch(
                        position: widget.position,
                        subject: widget.subject,
                        paper: widget.controller.paperAt(widget.position),
                      ),
                      QuestionMaterial(
                        controller: widget.controller,
                        active: _tab == 2,
                      ),
                    ].indexed
                    .map(
                      (entry) => ExcludeFocus(
                        excluding: entry.$1 != _tab,
                        child: entry.$2,
                      ),
                    )
                    .toList(),
          ),
        ),
      ],
    ),
  );

  Widget _desktopNotes(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.bodyLarge!;
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final painter = TextPainter(
      text: TextSpan(text: ' ', style: style),
      strutStyle: strut,
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    )..layout();
    final lineHeight = painter.computeLineMetrics().single.height;
    painter.dispose();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 10,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) => SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    children: [
                      Icon(Icons.edit_note, size: 40, color: colors.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Notas · Questão ${widget.position + 1}',
                              style: theme.textTheme.titleMedium,
                            ),
                            if (widget.subject.isNotEmpty) Text(widget.subject),
                            if (widget.topic.isNotEmpty)
                              Text(
                                widget.topic,
                                style: theme.textTheme.bodySmall,
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  SizedBox(
                    height: (constraints.maxHeight - 104).clamp(
                      168,
                      double.infinity,
                    ),
                    child: CustomPaint(
                      painter: _RuledPaper(
                        colors.surfaceContainerLow,
                        colors.outlineVariant,
                        colors.primary.withValues(alpha: .35),
                        lineHeight,
                        _noteScroll,
                      ),
                      child: TextField(
                        key: ValueKey(widget.position),
                        controller: _notes,
                        scrollController: _noteScroll,
                        onChanged: (value) =>
                            widget.controller.setNote(widget.position, value),
                        keyboardType: TextInputType.multiline,
                        expands: true,
                        maxLines: null,
                        style: style,
                        strutStyle: strut,
                        textAlignVertical: TextAlignVertical.top,
                        decoration: const InputDecoration(
                          filled: false,
                          hintText: 'Que ideia vale lembrar?',
                          contentPadding: EdgeInsets.fromLTRB(32, 8, 12, 12),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.all(
                              Radius.circular(RitmoTokens.optionRadius),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  ValueListenableBuilder(
                    valueListenable: _notes,
                    builder: (context, value, _) => Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      children: [
                        Text(
                          '${value.text.characters.length} ${value.text.characters.length == 1 ? 'caractere' : 'caracteres'}',
                          style: theme.textTheme.bodySmall,
                        ),
                        Text(
                          value.text.isEmpty ? 'Sem notas' : 'Salvo na rodada',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: RitmoTokens.of(context).onCompletedContainer,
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
        Text(widget.footnote, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _RuledPaper extends CustomPainter {
  _RuledPaper(
    this.background,
    this.line,
    this.margin,
    this.spacing,
    this.scroll,
  ) : super(repaint: scroll);
  final Color background, line, margin;
  final double spacing;
  final ScrollController scroll;

  @override
  void paint(Canvas canvas, Size size) {
    final bounds = RRect.fromRectAndRadius(
      Offset.zero & size,
      const Radius.circular(RitmoTokens.optionRadius),
    );
    canvas.save();
    canvas.clipRRect(bounds);
    canvas.drawRRect(bounds, Paint()..color = background);
    final paint = Paint()..color = line;
    final offset = scroll.hasClients
        ? scroll.positions.first.pixels % spacing
        : 0;
    for (var y = 8 + spacing - offset; y < size.height; y += spacing) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
    canvas.drawLine(
      const Offset(22, 0),
      Offset(22, size.height),
      paint..color = margin,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _RuledPaper oldDelegate) =>
      oldDelegate.background != background ||
      oldDelegate.line != line ||
      oldDelegate.margin != margin ||
      oldDelegate.spacing != spacing;
}
