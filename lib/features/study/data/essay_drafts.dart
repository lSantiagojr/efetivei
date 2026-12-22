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
}
