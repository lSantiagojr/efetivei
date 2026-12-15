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
  const CatalogSubject(
    this.id,
    this.name,
    this.topics, {
    this.kind,
    this.incidence = const {},
  });
  final String id, name;
  final List<String> topics;

  /// Tipo da matéria (`procedure`, `concept`, `law`, `news` ou `skill`).
  /// Nulo: o planejador infere pelo nome.
  final String? kind;

  /// Tópico → incidência na banca (`alta`, `media` ou `baixa`).
  final Map<String, String> incidence;
}

/// Bloco de questões da prova: o peso vale para o bloco e o mínimo, quando
/// existe, é o piso de todas as matérias dele.
class ExamBlock {
  const ExamBlock({
    required this.subjects,
    required this.questions,
    required this.pointsPerQuestion,
    required this.weight,
    this.minimumCorrect,
    this.name,
  });

  /// Nome da parte no edital, ex.: "Conhecimentos Gerais".
  final String? name;

  final List<String> subjects;
  final int questions;
  final num pointsPerQuestion, weight;
  final int? minimumCorrect;

  num get score => questions * pointsPerQuestion * weight;
}

/// Quanto a redação vale na nota: [points] é a nota máxima, antes do peso.
class ExamEssay {
  const ExamEssay({required this.weight, required this.points, this.minimum});
  final num weight, points;
  final num? minimum;

  num get score => weight * points;
}

/// Parte de cada matéria e da redação na nota, de 0 a 1. As matérias em
/// [estimated] têm um valor aproximado: o edital não separa por matéria.
typedef GradeShares = ({
  Map<String, double> subjects,
  Set<String> estimated,
  double? essay,
});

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
    this.estimatedQuestions = const {},
    this.minimums = const {},
    this.minimumTotal,
    this.durationMinutes,
    this.blocks = const [],
    this.essayScore,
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

  /// Divisão que o edital não informa, tirada de provas anteriores da banca.
  final Map<String, int> estimatedQuestions;

  /// Id da matéria → acertos mínimos eliminatórios.
  final Map<String, int> minimums;

  /// Acertos mínimos eliminatórios no total.
  final int? minimumTotal;

  /// Duração da prova em minutos.
  final int? durationMinutes;

  /// Blocos da prova objetiva. Vazio quando o edital não foi detalhado.
  final List<ExamBlock> blocks;

  /// Peso da redação na nota, quando informado.
  final ExamEssay? essayScore;

  /// Usa os [blocks]; sem eles, a proporção simples de [questions], que ignora
  /// pontos e pesos e por isso é sempre estimada.
  GradeShares get gradeShares {
    final subjects = <String, double>{};
    final estimated = <String>{};
    if (blocks.isEmpty) {
      final total = questions.values.fold<int>(0, (a, b) => a + b);
      for (final MapEntry(:key, :value) in questions.entries) {
        subjects[key] = value / total;
        estimated.add(key);
      }
      return (subjects: subjects, estimated: estimated, essay: null);
    }
    final total = blocks.fold<num>(
      essayScore?.score ?? 0,
      (sum, block) => sum + block.score,
    );
    for (final block in blocks) {
      var counts = [for (final id in block.subjects) questions[id]];
      final official = !counts.contains(null);
      if (!official) {
        counts = [for (final id in block.subjects) estimatedQuestions[id]];
      }
      final counted = !counts.contains(null);
      final sum = counted ? counts.fold<int>(0, (a, b) => a + b!) : 0;
      for (final (i, id) in block.subjects.indexed) {
        final part = counted ? counts[i]! / sum : 1 / block.subjects.length;
        subjects[id] = (subjects[id] ?? 0) + block.score / total * part;
        if (!official && block.subjects.length > 1) estimated.add(id);
      }
    }
    final essay = essayScore;
    return (
      subjects: subjects,
      estimated: estimated,
      essay: essay == null ? null : essay.score / total,
    );
  }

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
    num? amount(Object? value) =>
        value is num && value.isFinite && value > 0 ? value : null;
    ExamBlock? block(Object? value) {
      if (value is! Map) return null;
      final ids = value['materias'];
      final count = positive(value['questoes']);
      final points = amount(value['pontosPorQuestao']);
      final weight = amount(value['peso']);
      if (ids is! List ||
          ids.isEmpty ||
          ids.any((id) => id is! String) ||
          count == null ||
          points == null ||
          weight == null) {
        return null;
      }
      return ExamBlock(
        subjects: List.unmodifiable(ids.cast<String>()),
        questions: count,
        pointsPerQuestion: points,
        weight: weight,
        minimumCorrect: positive(value['minimoAcertos']),
        name: value['nome'] is String ? value['nome'] as String : null,
      );
    }

    // Um bloco inválido distorceria as partes: nesse caso nenhum vale.
    List<ExamBlock> examBlocks(Object? value) {
      final found = [
        for (final item in value is List ? value : []) block(item),
      ];
      return found.contains(null)
          ? const []
          : List.unmodifiable(found.cast<ExamBlock>());
    }

    ExamEssay? essayScore(Object? value) {
      if (value is! Map) return null;
      final weight = amount(value['peso']);
      final points = amount(value['pontos']);
      if (weight == null || points == null) return null;
      return ExamEssay(
        weight: weight,
        points: points,
        minimum: amount(value['minimo']),
      );
    }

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
            kind: s['tipo'] is String ? s['tipo'] as String : null,
            incidence: {
              if (s['incidencia'] case final Map<String, Object?> levels)
                for (final entry in levels.entries)
                  if (entry.value case final String level) entry.key: level,
            },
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
            // `redacao` é só sim/não ou o detalhe da nota.
            essay: e['redacao'] is Map ? true : e['redacao'] as bool?,
            essayScore: essayScore(e['redacao']),
            blocks: examBlocks(e['blocos']),
            source: e['fonte'] as String?,
            questions: counts(e['questoes']),
            estimatedQuestions: counts(e['questoesEstimadas']),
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
