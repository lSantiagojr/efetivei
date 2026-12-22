import 'dart:convert';
import 'dart:typed_data';

class EssayDraft {
  EssayDraft({required this.topic, required this.minutes});

  final int topic, minutes;
  String text = '';
  bool fileMode = false, delivered = false;
  int zoom = 1;
  DateTime? end;
  String? filename;
  Uint8List? file;

  factory EssayDraft.decode(String value) {
    final data = jsonDecode(value) as Map<String, dynamic>;
    return EssayDraft(topic: data['topic'], minutes: data['minutes'])
      ..text = data['text']
      ..fileMode = data['fileMode']
      ..delivered = data['delivered']
      ..zoom = data['zoom']
      ..end = DateTime.tryParse(data['end'] ?? '')
      ..filename = data['filename']
      ..file = data['file'] == null ? null : base64Decode(data['file']);
  }

  String encode() => jsonEncode({
    'topic': topic,
    'minutes': minutes,
    'text': text,
    'fileMode': fileMode,
    'delivered': delivered,
    'zoom': zoom,
    'end': end?.toIso8601String(),
    'filename': filename,
    'file': file == null ? null : base64Encode(file!),
  });
}
