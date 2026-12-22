import 'dart:convert';
import 'dart:typed_data';

const essayFileLimit = 10 * 1024 * 1024;

bool essayFileSizeAllowed(int bytes) => bytes <= essayFileLimit;

class EssayDraft {
  EssayDraft({required this.topic, required this.minutes});

  final int topic, minutes;
  String text = '';
  bool fileMode = false, delivered = false;
  int zoom = 1;
  int savedAt = 0;
  DateTime? end;
  String? filename;
  Uint8List? file;

  factory EssayDraft.decode(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    final draft = EssayDraft(topic: data['topic'], minutes: data['minutes'])
      ..text = data['text']
      ..fileMode = data['fileMode']
      ..delivered = data['delivered']
      ..zoom = data['zoom']
      ..savedAt = data['savedAt'] ?? 0
      ..end = data['end'] == null ? null : DateTime.parse(data['end'])
      ..filename = data['filename']
      ..file = data['file'] == null ? null : base64Decode(data['file']);
    if (draft.topic < 0 ||
        draft.minutes <= 0 ||
        draft.zoom < 0 ||
        draft.zoom > 3 ||
        draft.savedAt < 0 ||
        (draft.file != null && draft.filename?.isNotEmpty != true)) {
      throw const FormatException('Rascunho inválido');
    }
    return draft;
  }

  void restoreFile(String value) {
    if (value.isEmpty) {
      filename = null;
      file = null;
      return;
    }
    final data = jsonDecode(value) as Map<String, dynamic>;
    filename = data['filename'];
    file = base64Decode(data['file']);
    if (filename?.isNotEmpty != true) {
      throw const FormatException('Arquivo inválido');
    }
  }

  String encodeFile() => file == null
      ? ''
      : jsonEncode({'filename': filename, 'file': base64Encode(file!)});

  String encode() => jsonEncode({
    'topic': topic,
    'minutes': minutes,
    'text': text,
    'fileMode': fileMode,
    'delivered': delivered,
    'zoom': zoom,
    'end': end?.toIso8601String(),
    'savedAt': savedAt,
  });

  static EssayDraft? newest(String? stored, String? backup) {
    EssayDraft? primary, local;
    Object? error;
    try {
      if (stored != null && stored.isNotEmpty) {
        primary = EssayDraft.decode(stored);
      }
    } catch (failure) {
      error = failure;
    }
    try {
      if (backup != null && backup.isNotEmpty) {
        local = EssayDraft.decode(backup);
      }
    } catch (failure) {
      error ??= failure;
    }
    if (primary == null && local == null && error != null) throw error;
    if (local != null && (primary == null || local.savedAt > primary.savedAt)) {
      // Mantém o arquivo de versões antigas até migrá-lo para sua chave.
      local.file = primary?.file;
      local.filename = primary?.filename;
      return local;
    }
    return primary;
  }
}
