import 'dart:convert';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _maxBytes = 256 * 1024;
const _format = XTypeGroup(
  label: 'Cronograma',
  extensions: ['json', 'txt'],
  mimeTypes: ['application/json', 'text/plain'],
  uniformTypeIdentifiers: ['public.json', 'public.plain-text'],
);

Future<String?> pickPlanFile() async {
  final file = await openFile(acceptedTypeGroups: const [_format]);
  if (file == null) return null;
  if (await file.length() > _maxBytes) {
    throw const FormatException('O arquivo deve ter até 256 KB.');
  }
  final data = BytesBuilder(copy: false);
  await for (final chunk in file.openRead()) {
    if (data.length + chunk.length > _maxBytes) {
      throw const FormatException('O arquivo deve ter até 256 KB.');
    }
    data.add(chunk);
  }
  return utf8.decode(data.takeBytes());
}

Future<void> sharePlanFile(String text) async {
  final bytes = utf8.encode(text);
  if (bytes.length > _maxBytes) {
    throw const FormatException('O arquivo deve ter até 256 KB.');
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    await const MethodChannel('efetivei/plans')
        .invokeMethod<void>('share', bytes);
    return;
  }
  final location = await getSaveLocation(
    suggestedName: 'cronograma.json',
    acceptedTypeGroups: const [_format],
  );
  if (location == null) return;
  await XFile.fromData(
    bytes,
    mimeType: 'application/json',
  ).saveTo(location.path);
}

const _assistants = MethodChannel('efetivei/assistants');

/// Assistentes instalados (ChatGPT, Gemini, Claude). Vazio fora do Android.
Future<List<String>> listAssistantApps() async {
  if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return [];
  try {
    return await _assistants.invokeListMethod<String>('list') ?? [];
  } on Exception {
    return [];
  }
}

/// Abre o assistente com o pedido já no campo de mensagem.
Future<void> sendToAssistant(String app, String prompt) =>
    _assistants.invokeMethod<void>('share', {'app': app, 'prompt': prompt});
