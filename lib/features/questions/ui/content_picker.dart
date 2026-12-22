import '../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/theme/ritmo_tokens.dart';
import '../../../app/layout/breakpoints.dart';
import '../../../app/widgets/app_panel.dart';
import '../domain/content_selection.dart';
import '../domain/question_display.dart';

export '../domain/content_selection.dart';
export '../../../app/layout/desktop_page.dart' show DesktopPage;
export '../../../app/layout/desktop_split.dart' show DesktopSplit;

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
  late Map<ContentKey, int> topicCounts;
  late Map<String, List<String>> groups;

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
    topicCounts = {};
    for (final item in widget.items) {
      labels[item.subject] = item.label;
      (topics[item.subject] ??= {}).add(item.topic);
    }
    groups = groupSubjects(labels);
    for (final key
        in widget.available ??
            widget.items.map(
              (item) => (subject: item.subject, topic: item.topic),
            )) {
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

  String _label(List<String> ids) =>
      subjectDisplayLabel(ids.map((id) => labels[id]!));

  bool _allSelected(List<String> ids) => ids.every(
    (id) =>
        widget.selection.subjects.containsKey(id) &&
        widget.selection.subjects[id] == null,
  );

  Set<String> _selectedTopics(List<String> ids) => {
    for (final id in ids)
      if (widget.selection.subjects.containsKey(id))
        ...widget.selection.subjects[id] ?? topics[id]!,
  };

  void _selectTopic(List<String> ids, String topic, bool selected) {
    var next = widget.selection;
    for (final id in ids) {
      if (!topics[id]!.contains(topic)) continue;
      final existing = next.subjects;
      final changed = <String>{
        if (existing.containsKey(id)) ...existing[id] ?? topics[id]!,
      };
      if (selected) {
        changed.add(topic);
      } else {
        changed.remove(topic);
      }
      next = next.withSubject(id, changed);
    }
    widget.onChanged(next);
  }

  Widget _subject(
    List<String> ids,
    List<String> visible,
    AnimationStyle? animation,
  ) {
    final label = _label(ids);
    final all = _allSelected(ids);
    final selected = _selectedTopics(ids);
    final groupTopics = {for (final id in ids) ...topics[id]!};
    int count(String topic) => ids.fold(
      0,
      (sum, id) => sum + (topicCounts[(subject: id, topic: topic)] ?? 0),
    );
    return ExpansionTile(
      key: PageStorageKey((ids.first, query)),
      initiallyExpanded:
          query.isNotEmpty ||
          (isDesktop(context) && widget.goalSubjects.isEmpty),
      expansionAnimationStyle: animation,
      minTileHeight: 48,
      title: Text(label),
      subtitle: Text(
        '${_count(groupTopics.fold(0, (sum, topic) => sum + count(topic)))} · '
        '${all
            ? 'Todos os assuntos'
            : selected.isEmpty
            ? 'Sem seleção'
            : '${selected.length} selecionados'}',
      ),
      children: [
        CheckboxListTile(
          dense: false,
          visualDensity: VisualDensity.standard,
          title: const Text('Todos os assuntos'),
          value: all,
          onChanged: (checked) => widget.onChanged(
            ContentSelection({
              ...widget.selection.subjects,
              for (final id in ids) id: checked! ? null : <String>{},
            }),
          ),
        ),
        for (final topic in visible)
          CheckboxListTile(
            dense: false,
            visualDensity: VisualDensity.standard,
            title: Text(topic),
            subtitle: Text(_count(count(topic))),
            tristate: true,
            value:
                ids
                    .where((id) => topics[id]!.contains(topic))
                    .every(
                      (id) => widget.selection.includes((
                        subject: id,
                        topic: topic,
                      )),
                    )
                ? true
                : selected.contains(topic)
                ? null
                : false,
            onChanged: (value) => _selectTopic(ids, topic, value != null),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final selection = widget.selection;
    final selectedCount = topicCounts.entries
        .where((entry) => selection.includes(entry.key))
        .fold(0, (total, entry) => total + entry.value);
    final summary = [
      for (final ids in groups.values)
        if (ids.any(selection.subjects.containsKey))
          '${_label(ids)} · ${_allSelected(ids) ? 'Todos os assuntos' : _selectedTopics(ids).join(', ')}',
    ];
    final subjects = groups.keys.toList()..sort();
    final goal = subjects
        .where((id) => groups[id]!.any(widget.goalSubjects.contains))
        .toList();
    final visibleTopics = {
      for (final id in subjects) id: _visibleTopics(groups[id]!),
    };
    final visibleGoal = goal.where((id) => visibleTopics[id]!.isNotEmpty);
    final other = subjects.where(
      (id) => !goal.contains(id) && visibleTopics[id]!.isNotEmpty,
    );
    final animation = MediaQuery.disableAnimationsOf(context)
        ? AnimationStyle.noAnimation
        : null;
    final controls = Padding(
      padding: const EdgeInsets.fromLTRB(
        RitmoTokens.pageInset,
        RitmoTokens.pageInset,
        RitmoTokens.pageInset,
        0,
      ),
      child: TextField(
        controller: search,
        decoration: InputDecoration(
          labelText: 'Buscar conteúdo',
          prefixIcon: const Icon(Icons.search),
          constraints: const BoxConstraints(minHeight: 48),
          suffixIcon: isDesktop(context) && query.isNotEmpty
              ? IconButton(
                  tooltip: 'Limpar busca',
                  onPressed: () {
                    search.clear();
                    setState(() => query = '');
                  },
                  icon: const Icon(Icons.clear),
                )
              : null,
        ),
        onChanged: (value) => setState(() => query = _fold(value.trim())),
      ),
    );
    final choices = ListView(
      padding: const EdgeInsets.all(RitmoTokens.pageInset),
      children: [
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: goal.isEmpty
                  ? null
                  : () => widget.onChanged(
                      ContentSelection.all([
                        for (final id in goal) ...groups[id]!,
                      ]),
                    ),
              child: const Text('Do meu objetivo'),
            ),
            TextButton(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: () =>
                  widget.onChanged(ContentSelection.all(labels.keys)),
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
        if (visibleGoal.isNotEmpty) ...[
          Text(
            'Do seu objetivo',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final id in visibleGoal)
            _subject(groups[id]!, visibleTopics[id]!, animation),
        ],
        if (other.isNotEmpty)
          ExpansionTile(
            key: PageStorageKey(('other', query)),
            initiallyExpanded:
                query.isNotEmpty ||
                (isDesktop(context) && widget.goalSubjects.isEmpty),
            expansionAnimationStyle: animation,
            minTileHeight: 48,
            title: const Text('Outras matérias'),
            children: [
              for (final id in other)
                _subject(groups[id]!, visibleTopics[id]!, animation),
            ],
          ),
      ],
    );
    final footer = Material(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: Padding(
        padding: const EdgeInsets.all(RitmoTokens.pageInset),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                liveRegion: true,
                child: Text(
                  'Seleção · ${summary.length} ${summary.length == 1 ? 'matéria' : 'matérias'}'
                  ' · ${_count(selectedCount)}',
                ),
              ),
            ),
            if (summary.isNotEmpty)
              IconButton(
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                tooltip: 'Ver seleção',
                onPressed: () => showAppDialog<void>(
                  context: context,
                  animationStyle: animation,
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
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (isDesktop(context) && constraints.maxWidth >= 680) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 11,
                child: Column(
                  children: [
                    controls,
                    Expanded(child: choices),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 10,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    footer,
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.all(RitmoTokens.pageInset),
                        children: [
                          AppPanel(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Conteúdo selecionado',
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                                const SizedBox(height: 12),
                                if (summary.isEmpty)
                                  const Text('Escolha matérias ou assuntos.'),
                                for (final line in summary)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 8),
                                    child: Text(line),
                                  ),
                                TextButton(
                                  onPressed: summary.isEmpty
                                      ? null
                                      : () => widget.onChanged(
                                          ContentSelection.all(const []),
                                        ),
                                  child: const Text('Limpar seleção'),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        }
        return Column(
          children: [
            controls,
            Expanded(child: choices),
            footer,
          ],
        );
      },
    );
  }

  List<String> _visibleTopics(List<String> ids) =>
      {for (final id in ids) ...topics[id]!}
          .where(
            (topic) =>
                _fold(_label(ids)).contains(query) ||
                _fold(topic).contains(query),
          )
          .toList()
        ..sort();
}
