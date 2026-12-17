String _cleanLabel(String label) =>
    label.trim().replaceAll(RegExp(r'\s+'), ' ');

String subjectDisplayKey(String label) => _cleanLabel(label).toLowerCase();

Map<String, List<String>> groupSubjects(Map<String, String> labels) {
  final groups = <String, List<String>>{};
  for (final entry in labels.entries) {
    (groups[subjectDisplayKey(entry.value)] ??= []).add(entry.key);
  }
  return groups;
}

String subjectDisplayLabel(Iterable<String> labels) => labels
    .map(_cleanLabel)
    .reduce((first, next) => first.compareTo(next) <= 0 ? first : next);

final _listItem = RegExp(
  r'^\s*(?:[-*•–—]\s|(?:\d+|[A-Za-z]|[IVXLCDMivxlcdm]+)(?:[.)]\s|\s*[-–—]\s))',
);

String displayQuestionPrompt(String prompt) {
  final lines = prompt
      .replaceAll('\r\n', '\n')
      .replaceAll('\r', '\n')
      .split('\n');
  final result = StringBuffer();
  var line = lines.first;
  for (var i = 1; i < lines.length; i++) {
    final next = lines[i];
    if (line.trim().isEmpty ||
        next.trim().isEmpty ||
        _listItem.hasMatch(line) ||
        _listItem.hasMatch(next)) {
      result.writeln(line);
      line = next;
    } else {
      result.write('${line.trimRight()} ');
      line = next.trimLeft();
    }
  }
  result.write(line);
  return result.toString();
}
