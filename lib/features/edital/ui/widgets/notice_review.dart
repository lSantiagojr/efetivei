import '../../../../app/widgets/app_dialog.dart';

import 'package:material_ui/material_ui.dart';

import '../../../../app/widgets/app_panel.dart';

import '../../../../core/actions/actions.dart';
import '../../../goal/ui/goal_scope.dart';
import '../../data/notice_service.dart';
import '../../domain/notice.dart';

class NoticeReview extends StatefulWidget {
  const NoticeReview({super.key, required this.notice, required this.items});
  final Notice notice;
  final List<Subject> items;
  @override
  State<NoticeReview> createState() => _ReviewState();
}

class _ReviewState extends State<NoticeReview> {
  Future<void> _report() async {
    final actions = GoalScope.of(context).registry;
    final fields = <String>{};
    var comment = '';
    final submit = await showAppDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          scrollable: true,
          title: const Text('O que está errado?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final f in reportFields)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(f),
                  value: fields.contains(f),
                  onChanged: (v) => refresh(() {
                    if (v == true) {
                      fields.add(f);
                    } else {
                      fields.remove(f);
                    }
                  }),
                ),
              TextField(
                maxLength: 500,
                onChanged: (s) => comment = s,
                decoration: const InputDecoration(
                  labelText: 'Comentário (sem dados pessoais)',
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: fields.isEmpty
                  ? null
                  : () => Navigator.pop(context, true),
              child: const Text('Reportar'),
            ),
          ],
        ),
      ),
    );
    if (submit != true || !mounted) return;
    final result = await actions.run('edital.report', (
      hash: widget.notice.hash,
      fields: fields.toList(),
      comment: comment,
    ));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result is ActionSuccess
                ? 'Reporte salvo para envio.'
                : 'Não foi possível salvar o reporte.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Matérias e tópicos',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        for (final (i, m) in items.indexed)
          AppPanel(
            key: ObjectKey(m),
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 8),
            child: Column(
              children: [
                TextFormField(
                  initialValue: m.name,
                  maxLength: 200,
                  decoration: InputDecoration(
                    labelText: widget.notice.check(m.name)
                        ? 'Matéria · confira'
                        : 'Matéria',
                  ),
                  onChanged: (value) => items[i] = (
                    name: value,
                    questions: m.questions,
                    topics: items[i].topics,
                  ),
                ),
                TextFormField(
                  initialValue: m.topics.join('\n'),
                  minLines: 1,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Tópicos (um por linha)',
                  ),
                  onChanged: (value) => items[i] = (
                    name: items[i].name,
                    questions: m.questions,
                    topics: value
                        .split('\n')
                        .where((s) => s.trim().isNotEmpty)
                        .toList(),
                  ),
                ),
                TextButton(
                  onPressed: () => setState(() => items.removeAt(i)),
                  child: const Text('Remover matéria'),
                ),
              ],
            ),
          ),
        if (items.length < 40)
          OutlinedButton(
            onPressed: () => setState(
              () => items.add((name: '', questions: null, topics: <String>[])),
            ),
            child: const Text('Adicionar matéria'),
          ),
        TextButton(
          onPressed: _report,
          child: const Text('Informações do edital estão erradas'),
        ),
      ],
    );
  }
}
