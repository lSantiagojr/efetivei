import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../domain/content_selection.dart';

export '../domain/content_selection.dart';

typedef ContentItem = ({String subject, String label, String topic});

/// Use em uma área com altura limitada, como o corpo de uma tela.
class ContentPicker extends StatefulWidget {
  const ContentPicker({
    super.key,
    required this.items,
    required this.selection,
    required this.onChanged,
    this.available,
    this.goalSubjects = const {},
  });

  final Iterable<ContentItem> items;
  final Iterable<ContentKey>? available;
  final ContentSelection selection;
  final ValueChanged<ContentSelection> onChanged;
  final Set<String> goalSubjects;

  @override
  State<ContentPicker> createState() => _ContentPickerState();
}

class _ContentPickerState extends State<ContentPicker> {
  final search = TextEditingController();
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  String query = '';
  late Map<String, String> labels;
  late Map<String, Set<String>> topics;
  late Map<String, int> subjectCounts;
  late Map<ContentKey, int> topicCounts;

  @override
  void initState() {
    super.initState();
    _index();
  }

  @override
  void didUpdateWidget(ContentPicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.items != widget.items ||
        oldWidget.available != widget.available) {
      _index();
    }
  }

  void _index() {
    labels = {};
    topics = {};
    subjectCounts = {};
    topicCounts = {};
    for (final item in widget.items) {
      labels[item.subject] = item.label;
      (topics[item.subject] ??= {}).add(item.topic);
    }
    for (final key
        in widget.available ??
            widget.items.map(
              (item) => (subject: item.subject, topic: item.topic),
            )) {
      subjectCounts.update(
        key.subject,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
      topicCounts.update(key, (count) => count + 1, ifAbsent: () => 1);
    }
  }

  String _fold(String text) => text
      .toLowerCase()
      .replaceAll(RegExp('[áàâãä]'), 'a')
      .replaceAll(RegExp('[éèêë]'), 'e')
      .replaceAll(RegExp('[íìîï]'), 'i')
      .replaceAll(RegExp('[óòôõö]'), 'o')
      .replaceAll(RegExp('[úùûü]'), 'u')
      .replaceAll('ç', 'c');

  String _count(int count) => '$count ${count == 1 ? 'questão' : 'questões'}';

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    final chosen = selection.subjects;
    final selectedCount = topicCounts.entries
        .where((entry) => selection.includes(entry.key))
        .fold(0, (total, entry) => total + entry.value);
    final summary = chosen.entries.map((entry) {
      final subject = labels[entry.key] ?? entry.key;
      final topics = entry.value?.join(', ') ?? 'Todos os assuntos';
      return '$subject · $topics';
    }).toList();
    final subjects = labels.keys.toList()
      ..sort((a, b) => labels[a]!.compareTo(labels[b]!));
    final goal = subjects.where(widget.goalSubjects.contains).toList();
    final visibleTopics = {for (final id in subjects) id: _visibleTopics(id)};
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            RitmoTokens.pageInset,
            RitmoTokens.pageInset,
            RitmoTokens.pageInset,
            0,
          ),
          child: TextField(
            controller: search,
            decoration: const InputDecoration(
              labelText: 'Buscar conteúdo',
              prefixIcon: Icon(Icons.search),
              constraints: BoxConstraints(minHeight: 48),
            ),
            onChanged: (value) => setState(() => query = _fold(value.trim())),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(RitmoTokens.pageInset),
            children: [
              Wrap(
                spacing: 8,
                children: [
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: goal.isEmpty
                        ? null
                        : () => widget.onChanged(ContentSelection.all(goal)),
                    child: const Text('Do meu objetivo'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    onPressed: () =>
                        widget.onChanged(ContentSelection.all(subjects)),
                    child: const Text('Tudo'),
                  ),
                ],
              ),
              if (subjects.isEmpty) ...[
                const Text('Ainda não há matérias disponíveis.'),
                TextButton(
                  onPressed: () => Navigator.maybePop(context),
                  child: const Text('Voltar à seleção'),
                ),
              ],
              if (subjects.isNotEmpty &&
                  visibleTopics.values.every((topics) => topics.isEmpty)) ...[
                const Text('Nenhuma matéria ou assunto com essa busca.'),
                TextButton(
                  onPressed: () {
                    search.clear();
                    setState(() => query = '');
                  },
                  child: const Text('Limpar busca'),
                ),
              ],
              for (final id in subjects)
                if (visibleTopics[id] case final List<String> visible
                    when visible.isNotEmpty)
                  ExpansionTile(
                    key: PageStorageKey((id, query)),
                    initiallyExpanded: query.isNotEmpty,
                    minTileHeight: 48,
                    title: Text(labels[id]!),
                    subtitle: Text(
                      '${_count(subjectCounts[id] ?? 0)} · '
                      '${!chosen.containsKey(id)
                          ? 'Sem seleção'
                          : chosen[id] == null
                          ? 'Todos os assuntos'
                          : '${chosen[id]!.length} selecionados'}',
                    ),
                    children: [
                      CheckboxListTile(
                        dense: false,
                        visualDensity: VisualDensity.standard,
                        title: const Text('Todos os assuntos'),
                        value: chosen.containsKey(id) && chosen[id] == null,
                        onChanged: (checked) => widget.onChanged(
                          selection.withSubject(id, checked! ? null : {}),
                        ),
                      ),
                      for (final topic in visible)
                        CheckboxListTile(
                          dense: false,
                          visualDensity: VisualDensity.standard,
                          title: Text(topic),
                          subtitle: Text(
                            _count(
                              topicCounts[(subject: id, topic: topic)] ?? 0,
                            ),
                          ),
                          value: selection.includes((
                            subject: id,
                            topic: topic,
                          )),
                          onChanged: (checked) {
                            final next = <String>{
                              if (chosen.containsKey(id))
                                ...?chosen[id] ?? topics[id],
                            };
                            if (checked!) {
                              next.add(topic);
                            } else {
                              next.remove(topic);
                            }
                            widget.onChanged(selection.withSubject(id, next));
                          },
                        ),
                    ],
                  ),
            ],
          ),
        ),
        Material(
          color: Theme.of(context).colorScheme.surfaceContainer,
          child: Padding(
            padding: const EdgeInsets.all(RitmoTokens.pageInset),
            child: Row(
              children: [
                Expanded(
                  child: Semantics(
                    liveRegion: true,
                    child: Text(
                      'Seleção · ${chosen.length} ${chosen.length == 1 ? 'matéria' : 'matérias'}'
                      ' · ${_count(selectedCount)}',
                    ),
                  ),
                ),
                if (summary.isNotEmpty)
                  IconButton(
                    constraints: const BoxConstraints(
                      minWidth: 48,
                      minHeight: 48,
                    ),
                    tooltip: 'Ver seleção',
                    onPressed: () => showDialog<void>(
                      context: context,
                      builder: (context) => AlertDialog(
                        scrollable: true,
                        title: const Text('Conteúdo selecionado'),
                        content: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [for (final line in summary) Text(line)],
                        ),
                        actions: [
                          TextButton(
                            style: TextButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            onPressed: () => Navigator.pop(context),
                            child: const Text('Fechar'),
                          ),
                        ],
                      ),
                    ),
                    icon: const Icon(Icons.list_alt),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<String> _visibleTopics(String subject) =>
      topics[subject]!
          .where(
            (topic) =>
                _fold(labels[subject]!).contains(query) ||
                _fold(topic).contains(query),
          )
          .toList()
        ..sort();
}
