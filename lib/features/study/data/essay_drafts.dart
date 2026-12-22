import 'dart:convert';

import '../../../core/actions/actions.dart';
import '../../../core/db/database.dart';

String essayKey(String profile, String room, int? topic) =>
    'essay.local.${base64Url.encode(utf8.encode(jsonEncode([profile, room, topic])))}';

void registerEssayDrafts(ActionRegistry registry, AppDatabase db) {
  registry.register(
    AppAction<String, String?>(
      name: 'essay.read',
      validate: (key) => key.startsWith('essay.local.')
          ? const []
          : const [
              ValidationIssue(code: 'invalid', message: 'Rascunho inválido'),
            ],
      execute: (key) async => ActionSuccess(await db.readSetting(key)),
    ),
  );
  registry.register(
    AppAction<({String key, String value}), bool>(
      name: 'essay.save',
      validate: (request) => request.key.startsWith('essay.local.')
          ? const []
          : const [
              ValidationIssue(code: 'invalid', message: 'Rascunho inválido'),
            ],
      execute: (request) async {
        await db.saveSetting(request.key, request.value);
        return const ActionSuccess(true);
      },
    ),
  );
  registry.register(
    AppAction<String, bool>(
      name: 'essay.discard',
      validate: (key) => key.startsWith('essay.local.')
          ? const []
          : const [
              ValidationIssue(code: 'invalid', message: 'Rascunho inválido'),
            ],
      execute: (key) async {
        await db.transaction(() async {
          await db.saveSetting(key, '');
          await db.saveSetting(essayFileKey(key), '');
        });
        return const ActionSuccess(true);
      },
    ),
  );
}

String essayFileKey(String key) => '$key.file';

String essayTopicPointer(int topic, int savedAt) => '$topic:$savedAt';

int? newestEssayTopic(String? stored, String? backup) {
  ({int topic, int savedAt})? parse(String? value) {
    if (value == null || value.isEmpty) return null;
    final parts = value.split(':');
    final topic = int.tryParse(parts.first);
    final savedAt = parts.length == 1 ? 0 : int.tryParse(parts.last);
    if (parts.length > 2 ||
        topic == null ||
        savedAt == null ||
        topic < 0 ||
        savedAt < 0) {
      return null;
    }
    return (topic: topic, savedAt: savedAt);
  }

  final primary = parse(stored);
  final local = parse(backup);
  return local != null && (primary == null || local.savedAt > primary.savedAt)
      ? local.topic
      : primary?.topic;
}
