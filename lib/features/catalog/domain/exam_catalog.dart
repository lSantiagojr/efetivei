/// Catálogo de concursos e matérias que vem dentro do app
/// (`assets/catalogo/catalogo.json`). É só leitura: o usuário escolhe um
/// concurso e o objetivo é preenchido a partir dele.
library;

enum ExamLevel {
  fundamental('Fundamental'),
  medio('Médio'),
  superior('Superior');

  const ExamLevel(this.label);
  final String label;

  static ExamLevel? parse(Object? value) {
    for (final level in values) {
      if (level.name == value) return level;
    }
    return null;
  }
}

class CatalogArea {
  const CatalogArea(this.id, this.name);
  final String id, name;
}

class CatalogSubject {
  const CatalogSubject(this.id, this.name, this.topics);
  final String id, name;
  final List<String> topics;
}

/// Um concurso recorrente (órgão + cargo), não um edital específico.
class CatalogExam {
  const CatalogExam({
    required this.id,
    required this.agency,
    required this.role,
    required this.area,
    required this.subjects,
    this.level,
    this.boards = const [],
    this.lastNotice,
    this.essay,
    this.source,
    this.questions = const {},
    this.minimums = const {},
    this.minimumTotal,
    this.durationMinutes,
  });

  final String id;

  /// Órgão, ex.: "INSS".
  final String agency;

  /// Cargo, ex.: "Técnico do Seguro Social".
  final String role;

  /// Id de [CatalogArea].
  final String area;

  /// Ids de [CatalogSubject] que costumam cair.
  final List<String> subjects;
  final ExamLevel? level;

  /// Bancas dos últimos editais, da mais recente para a mais antiga.
  final List<String> boards;

  /// Ano do último edital conhecido.
  final int? lastNotice;

  /// Se o último edital teve redação ou discursiva.
  final bool? essay;

  /// URL oficial usada para conferir os dados.
  final String? source;

  /// Id da matéria → número de questões na prova. Vazio sem dado oficial.
  final Map<String, int> questions;

  /// Id da matéria → acertos mínimos eliminatórios.
  final Map<String, int> minimums;

  /// Acertos mínimos eliminatórios no total.
  final int? minimumTotal;

  /// Duração da prova em minutos.
  final int? durationMinutes;

  String get title => '$agency · $role';
  String? get latestBoard => boards.isEmpty ? null : boards.first;
}

class ExamCatalog {
  ExamCatalog({
    required this.version,
    required this.areas,
    required this.subjects,
    required this.exams,
  }) : _subjects = {for (final s in subjects) s.id: s};

  static final empty = ExamCatalog(
    version: 0,
    areas: const [],
    subjects: const [],
    exams: const [],
  );

  final int version;
  final List<CatalogArea> areas;
  final List<CatalogSubject> subjects;
  final List<CatalogExam> exams;
  final Map<String, CatalogSubject> _subjects;

  CatalogSubject? subject(String id) => _subjects[id];

  CatalogExam? exam(String id) => exams.where((e) => e.id == id).firstOrNull;

  /// Busca por órgão ou cargo, sem diferenciar acentos e maiúsculas.
  /// Todas as palavras da consulta precisam aparecer.
  List<CatalogExam> search(String query, {String? area, int limit = 30}) {
    final words = fold(query).split(' ').where((w) => w.isNotEmpty);
    return exams
        .where((e) => area == null || e.area == area)
        .where((e) {
          final text = fold('${e.agency} ${e.role}');
          return words.every(text.contains);
        })
        .take(limit)
        .toList();
  }

  factory ExamCatalog.fromJson(Map<String, Object?> json) {
    List<Map<String, Object?>> list(String key) =>
        (json[key] as List? ?? const []).cast<Map<String, Object?>>();
    List<String> strings(Object? value) =>
        (value as List? ?? const []).cast<String>();
    // Dados do edital são opcionais: valor inválido conta como ausente.
    int? positive(Object? value) => value is int && value > 0 ? value : null;
    Map<String, int> counts(Object? value) => Map.unmodifiable({
      if (value is Map)
        for (final entry in value.entries)
          if (entry.key case final String id) id: ?positive(entry.value),
    });
    return ExamCatalog(
      version: json['versao'] as int? ?? 0,
      areas: [
        for (final a in list('areas'))
          CatalogArea(a['id']! as String, a['nome']! as String),
      ],
      subjects: [
        for (final s in list('materias'))
          CatalogSubject(
            s['id']! as String,
            s['nome']! as String,
            strings(s['topicos']),
          ),
      ],
      exams: [
        for (final e in list('concursos'))
          CatalogExam(
            id: e['id']! as String,
            agency: e['orgao']! as String,
            role: e['cargo']! as String,
            area: e['area']! as String,
            subjects: strings(e['materias']),
            level: ExamLevel.parse(e['nivel']),
            boards: strings(e['bancas']),
            lastNotice: e['ultimoEdital'] as int?,
            essay: e['redacao'] as bool?,
            source: e['fonte'] as String?,
            questions: counts(e['questoes']),
            minimums: counts(e['minimos']),
            minimumTotal: positive(e['minimoTotal']),
            durationMinutes: positive(e['duracaoMin']),
          ),
      ],
    );
  }
}

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ã': 'a', 'ä': 'a', //
  'é': 'e', 'ê': 'e', 'è': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'õ': 'o', 'ö': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', 'ç': 'c', 'ñ': 'n',
};

/// Minúsculas, sem acentos e com espaços simples. Útil para comparar nomes.
String fold(String text) {
  final lower = text.toLowerCase();
  final buffer = StringBuffer();
  for (final rune in lower.runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_accents[char] ?? char);
  }
  return buffer.toString().replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();
}
