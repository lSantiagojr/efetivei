import 'package:material_ui/material_ui.dart';

import '../../../../app/theme/ritmo_tokens.dart';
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
  });

  final QuestionToolsController controller;
  final int position;
  final VoidCallback onClose;

  @override
  State<QuestionToolsPanel> createState() => _QuestionToolsPanelState();
}

class _QuestionToolsPanelState extends State<QuestionToolsPanel> {
  final _notes = TextEditingController();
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
                onSelected: (_) => setState(() => _tab = index),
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
                          const Text('Disponível até sair da correção.'),
                        ],
                      ),
                      QuestionSketch(
                        key: ValueKey(widget.position),
                        position: widget.position,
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
}
