typedef ContentKey = ({String subject, String topic});

/// Uma matéria ausente está desmarcada. Um valor nulo inclui todos os assuntos.
class ContentSelection {
  ContentSelection([Map<String, Set<String>?> subjects = const {}])
    : subjects = Map.unmodifiable({
        for (final entry in subjects.entries)
          if (entry.value?.isNotEmpty ?? true)
            entry.key: entry.value == null
                ? null
                : Set<String>.unmodifiable(entry.value!),
      });

  factory ContentSelection.all(Iterable<String> subjects) =>
      ContentSelection({for (final subject in subjects) subject: null});

  factory ContentSelection.fromJson(Map<String, Object?> json) =>
      ContentSelection({
        for (final entry in json.entries)
          entry.key: entry.value == null
              ? null
              : (entry.value as List).cast<String>().toSet(),
      });

  final Map<String, Set<String>?> subjects;

  Map<String, List<String>?> toJson() => {
    for (final entry in subjects.entries) entry.key: entry.value?.toList(),
  };

  ContentSelection withSubject(String subject, Set<String>? topics) =>
      ContentSelection({...subjects, subject: topics});

  bool includes(ContentKey content) =>
      subjects.containsKey(content.subject) &&
      (subjects[content.subject]?.contains(content.topic) ?? true);

  List<T> filter<T>(Iterable<T> items, ContentKey Function(T) contentOf) =>
      items.where((item) => includes(contentOf(item))).toList();

  int count<T>(Iterable<T> items, ContentKey Function(T) contentOf) =>
      items.where((item) => includes(contentOf(item))).length;
}
