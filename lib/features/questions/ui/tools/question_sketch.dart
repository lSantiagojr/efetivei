import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/illustrations.dart';
import '../../../../app/layout/breakpoints.dart';
import '../../../../app/widgets/press_feedback.dart';
import '../../../../app/theme/ritmo_tokens.dart';
import 'question_tools_controller.dart';

class QuestionSketch extends StatefulWidget {
  const QuestionSketch({
    super.key,
    required this.position,
    required this.paper,
    this.subject = '',
  });

  final int position;
  final String subject;
  final SketchPaper paper;

  @override
  State<QuestionSketch> createState() => _QuestionSketchState();
}

class _QuestionSketchState extends State<QuestionSketch> {
  SketchBrush _brush = SketchBrush.pen;
  int _tone = 0;
  double _width = 3;
  int? _pointer;
  final _points = <Offset>[];
  final _canvasKey = GlobalKey();
  final _focus = FocusNode(debugLabel: 'Rascunho');

  SketchPaper get paper => widget.paper;

  @override
  void didUpdateWidget(covariant QuestionSketch oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Pincel, tom e espessura ficam; só o traço em andamento é descartado.
    if (oldWidget.paper != widget.paper) {
      _pointer = null;
      _points.clear();
    }
  }

  void _start(PointerDownEvent event) {
    if (_pointer != null || event.buttons != kPrimaryButton) return;
    _focus.requestFocus();
    setState(() {
      _pointer = event.pointer;
      if (_brush != SketchBrush.move) {
        _points.add(paper.toPaper(event.localPosition));
      }
    });
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    if (_brush == SketchBrush.move) {
      paper.move(event.delta);
    } else {
      setState(() => _points.add(paper.toPaper(event.localPosition)));
    }
  }

  void _stop(PointerEvent event) {
    if (_pointer != event.pointer) return;
    if (_points.isNotEmpty && event is PointerUpEvent) {
      paper.addStroke(SketchStroke(_brush, _tone, _width, _points));
    }
    setState(() {
      _pointer = null;
      _points.clear();
    });
  }

  void _zoom(double factor) {
    final box = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
    paper.zoomBy(factor, box?.size.center(Offset.zero) ?? Offset.zero);
  }

  void _scroll(PointerSignalEvent event) {
    if (event is PointerScrollEvent &&
        HardwareKeyboard.instance.isControlPressed) {
      GestureBinding.instance.pointerSignalResolver.register(event, (_) {
        paper.zoomBy(event.scrollDelta.dy > 0 ? .8 : 1.25, event.localPosition);
      });
    }
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Widget _brushBar(BuildContext context, List<String> names) {
    final colors = Theme.of(context).colorScheme;
    const icons = [
      Icons.edit_outlined,
      Icons.border_color_outlined,
      Icons.auto_fix_normal,
      Icons.open_with,
    ];
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border.all(color: colors.outlineVariant),
        borderRadius: BorderRadius.circular(RitmoTokens.optionRadius),
      ),
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final columns = MediaQuery.textScalerOf(context).scale(12) > 16
                ? 2
                : 4;
            final width = (constraints.maxWidth - (columns - 1) * 2) / columns;
            return Wrap(
              spacing: 2,
              runSpacing: 2,
              children: [
                for (final brush in SketchBrush.values)
                  SizedBox(
                    width: width,
                    child: Semantics(
                      selected: _brush == brush,
                      child: PressFeedback(
                        onPressed: _pointer != null
                            ? null
                            : () => setState(() => _brush = brush),
                        builder: (press) => TextButton(
                          onPressed: press,
                          style: TextButton.styleFrom(
                            minimumSize: const Size(48, 60),
                            padding: const EdgeInsets.all(4),
                            foregroundColor: _brush == brush
                                ? colors.primary
                                : colors.onSurface,
                            backgroundColor: _brush == brush
                                ? colors.surface
                                : null,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(
                                RitmoTokens.columnGap,
                              ),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(icons[brush.index], size: 20),
                              const SizedBox(height: 4),
                              Text(
                                names[brush.index],
                                textAlign: TextAlign.center,
                                style: Theme.of(context).textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final desktop = isDesktop(context);
    final palette = List.generate(
      5,
      (index) => Illustration.tone(colors, index),
    );
    const names = ['Índigo', 'Terracota', 'Verde', 'Rosa', 'Azul'];
    const brushes = ['Caneta', 'Marca-texto', 'Borracha', 'Mover'];
    return ListenableBuilder(
      listenable: paper,
      builder: (context, _) => LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          physics: _pointer != null
              ? const NeverScrollableScrollPhysics()
              : null,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: RitmoTokens.spacingUnit,
            children: [
              Text(
                'Questão ${widget.position + 1}${desktop && widget.subject.isNotEmpty ? ' · ${widget.subject}' : ''}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              if (desktop)
                _brushBar(context, brushes)
              else
                Wrap(
                  spacing: RitmoTokens.spacingUnit,
                  children: [
                    for (final brush in SketchBrush.values)
                      ChoiceChip(
                        label: Text(brushes[brush.index]),
                        selected: _brush == brush,
                        onSelected: _pointer != null
                            ? null
                            : (_) => setState(() => _brush = brush),
                      ),
                  ],
                ),
              Wrap(
                children: [
                  for (var index = 0; index < palette.length; index++)
                    IconButton(
                      tooltip: names[index],
                      isSelected: _tone == index,
                      onPressed: _pointer != null
                          ? null
                          : () => setState(() => _tone = index),
                      icon: Icon(Icons.circle, color: palette[index]),
                      selectedIcon: Icon(
                        Icons.check_circle,
                        color: palette[index],
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: RitmoTokens.spacingUnit,
                children: [
                  for (final weight in [2.0, 3.0, 6.0])
                    ChoiceChip(
                      avatar: desktop
                          ? Container(
                              width: 20,
                              height: weight,
                              color: colors.onSurface,
                            )
                          : null,
                      label: Text('${weight.toInt()} px'),
                      selected: _width == weight,
                      onSelected: _pointer != null
                          ? null
                          : (_) => setState(() => _width = weight),
                    ),
                  IconButton(
                    tooltip: 'Desfazer',
                    onPressed: paper.canUndo ? paper.undo : null,
                    icon: const Icon(Icons.undo),
                  ),
                  IconButton(
                    tooltip: 'Refazer',
                    onPressed: paper.canRedo ? paper.redo : null,
                    icon: const Icon(Icons.redo),
                  ),
                  TextButton(
                    onPressed: paper.clear,
                    child: const Text('Limpar'),
                  ),
                ],
              ),
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Diminuir',
                    onPressed: paper.zoom > .5 ? () => _zoom(.8) : null,
                    icon: const Icon(Icons.remove),
                  ),
                  TextButton(
                    onPressed: paper.recenter,
                    child: const Text('100%'),
                  ),
                  IconButton(
                    tooltip: 'Ampliar',
                    onPressed: paper.zoom < 4 ? () => _zoom(1.25) : null,
                    icon: const Icon(Icons.add),
                  ),
                  Text('${(paper.zoom * 100).round()}% · Ctrl + roda'),
                ],
              ),
              SizedBox(
                height: (constraints.maxHeight - 300).clamp(
                  200,
                  double.infinity,
                ),
                width: double.infinity,
                child: Focus(
                  focusNode: _focus,
                  child: Semantics(
                    label: 'Folha de rascunho',
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(
                        RitmoTokens.actionRadius,
                      ),
                      child: ColoredBox(
                        color: colors.surfaceContainerLow,
                        child: MouseRegion(
                          cursor: _brush == SketchBrush.move
                              ? SystemMouseCursors.grab
                              : SystemMouseCursors.precise,
                          child: Listener(
                            key: _canvasKey,
                            behavior: HitTestBehavior.opaque,
                            onPointerDown: _start,
                            onPointerMove: _move,
                            onPointerUp: _stop,
                            onPointerCancel: _stop,
                            onPointerSignal: _scroll,
                            child: CustomPaint(
                              painter: _SketchPainter(
                                strokes: [
                                  ...paper.strokes,
                                  if (_points.isNotEmpty)
                                    SketchStroke(
                                      _brush,
                                      _tone,
                                      _width,
                                      _points,
                                    ),
                                ],
                                offset: paper.offset,
                                zoom: paper.zoom,
                                palette: palette,
                                grid: colors.outlineVariant,
                                squared: desktop,
                              ),
                            ),
                          ),
                        ),
                      ),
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

class _SketchPainter extends CustomPainter {
  const _SketchPainter({
    required this.strokes,
    required this.offset,
    required this.zoom,
    required this.palette,
    required this.grid,
    required this.squared,
  });

  final List<SketchStroke> strokes;
  final Offset offset;
  final double zoom;
  final List<Color> palette;
  final Color grid;
  final bool squared;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    final spacing = 16 * zoom;
    final dot = Paint()..color = grid;
    if (squared) {
      for (var x = offset.dx % spacing; x < size.width; x += spacing) {
        canvas.drawLine(Offset(x, 0), Offset(x, size.height), dot);
      }
      for (var y = offset.dy % spacing; y < size.height; y += spacing) {
        canvas.drawLine(Offset(0, y), Offset(size.width, y), dot);
      }
    } else {
      for (var x = offset.dx % spacing; x < size.width; x += spacing) {
        for (var y = offset.dy % spacing; y < size.height; y += spacing) {
          canvas.drawCircle(Offset(x, y), 1, dot);
        }
      }
    }
    // A borracha remove só tinta, preservando a folha pontilhada.
    canvas.saveLayer(Offset.zero & size, Paint());
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(zoom);
    for (final stroke in strokes) {
      final highlight = stroke.brush == SketchBrush.highlighter;
      final erase = stroke.brush == SketchBrush.eraser;
      final width =
          stroke.width *
          (erase
              ? 8
              : highlight
              ? 5
              : 1);
      final paint = Paint()
        ..color = palette[stroke.tone].withValues(alpha: highlight ? .35 : 1)
        ..blendMode = erase ? BlendMode.clear : BlendMode.srcOver
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = width;
      if (stroke.points.isEmpty) continue;
      if (stroke.points.length == 1) {
        canvas.drawCircle(stroke.points.first, width / 2, paint);
      } else {
        final path = Path()..addPolygon(stroke.points, false);
        canvas.drawPath(path, paint..style = PaintingStyle.stroke);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SketchPainter oldDelegate) => true;
}
