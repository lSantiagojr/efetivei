import '../../catalog/domain/exam_catalog.dart';
import 'text_input.dart';

/// Nível que o usuário declara numa matéria.
enum SubjectLevel {
  never('Nunca estudei'),
  hard('Difícil'),
  medium('Médio'),
  easy('Fácil');

  const SubjectLevel(this.label);
  final String label;

  static SubjectLevel parse(String value) =>
      values.firstWhere((l) => l.name == value, orElse: () => medium);
}

/// Bancas sugeridas no formulário. Qualquer outra entra como texto livre.
const commonBoards = ['FGV', 'Cebraspe', 'FCC', 'Vunesp', 'Cesgranrio'];

/// Rótulo usado quando o usuário ainda não informou a banca.
const generalBoard = 'Geral';

class SubjectOption {
  const SubjectOption(this.id, this.name, {this.custom = false});
  final String id, name;
  final bool custom;
}

class SubjectDraft {
  const SubjectDraft(this.name, this.topics, {this.catalogId});

  final String name;
  final List<String> topics;
  final String? catalogId;
  bool get custom => catalogId == null;
  bool get invalid =>
      catalogId == '' ||
      nameProblem(name, what: 'a matéria', max: 200) != null ||
      (custom && topics.length > 80) ||
      topics.any((t) => nameProblem(t, what: 'o tópico', max: 200) != null);

  SubjectOption option(Iterable<SubjectOption> existing) {
    final name = cleanText(this.name);
    if (catalogId case final id?) {
      // A semente antiga e o catálogo podem usar a mesma sigla.
      String canonical(String text) =>
          fold(text).replaceFirst(RegExp(r'^dir '), 'direito ');
      final found = existing.where((s) => s.id == id).firstOrNull;
      final key = found != null && canonical(found.name) != canonical(name)
          ? 'catalog:$id'
          : id;
      return SubjectOption(key, name);
    }
    return existing.where((s) => fold(s.name) == fold(name)).firstOrNull ??
        SubjectOption('draft:${fold(name)}', name, custom: true);
  }
}

/// Informação do objetivo de que uma ferramenta precisa.
enum GoalField {
  board('a banca'),
  examDate('a data da prova'),
  role('o cargo'),
  subjects('as matérias');

  const GoalField(this.label);
  final String label;
}

enum GoalOrigin { manual, catalog, general, edital }

class Goal {
  const Goal({
    this.id,
    this.source = GoalOrigin.manual,
    this.catalogExamId,
    this.area,
    this.essay,
    this.durationMinutes,
    this.noticeHash,
    required this.exam,
    this.role,
    this.board,
    this.examDate,
    this.noNotice = false,
    this.levels = const {},
    this.draftSubjects = const {},
  });

  final GoalOrigin source;
  final String? catalogExamId, area, noticeHash;
  final bool? essay;
  final int? durationMinutes;
  final String? id;
  final String exam;
  final String? role, board;
  final DateTime? examDate;

  /// "Ainda sem edital": a data foi respondida, só não existe.
  final bool noNotice;

  /// Matéria (id) → nível, na ordem em que foram escolhidas.
  final Map<String, SubjectLevel> levels;
  final Map<String, SubjectDraft> draftSubjects;

  String get title => role == null ? exam : '$exam · $role';
  String get boardLabel => board ?? generalBoard;

  /// Campos que faltam para uma ferramenta. "Sem edital" conta como resposta.
  List<GoalField> missing(Iterable<GoalField> needed) => [
    for (final f in needed)
      if (switch (f) {
        GoalField.board => board == null,
        GoalField.examDate => examDate == null && !noNotice,
        GoalField.role => role == null,
        GoalField.subjects => levels.isEmpty,
      })
        f,
  ];
}

/// Como o primeiro acesso terminou.
enum OnboardingOutcome { done, skipped }
