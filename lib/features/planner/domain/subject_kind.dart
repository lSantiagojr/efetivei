/// Tipo de matéria e incidência dos tópicos: definem o método de cada bloco.
library;

import '../../catalog/domain/exam_catalog.dart' show fold;

enum SubjectKind {
  /// Cálculo e raciocínio: exemplo resolvido, completar, resolver sozinho.
  procedure,

  /// Teoria e autores: perguntar por quê e comparar.
  concept,

  /// Legislação: lei seca, questões da banca e cartões dos artigos.
  law,

  /// Atualidades: retrospectiva e questões.
  news,

  /// Habilidade (interpretação, redação): só prática com retorno.
  skill,
}

enum TopicIncidence {
  low(1),
  medium(2),
  high(3);

  const TopicIncidence(this.weight);
  final int weight;

  static TopicIncidence? parse(String text) => switch (fold(text)) {
    'alta' || 'high' => high,
    'media' || 'medium' => medium,
    'baixa' || 'low' => low,
    _ => null,
  };
}

const _kindWords = {
  SubjectKind.procedure: [
    'matematica',
    'raciocinio',
    'estatistica',
    'contabilidade',
    'mat',
    'mtm',
    'rl',
  ],
  SubjectKind.news: ['atualidades', 'atu'],
  SubjectKind.skill: [
    'portugues',
    'portuguesa',
    'interpretacao',
    'redacao',
    'ingles',
    'espanhol',
    'pt',
  ],
  SubjectKind.law: [
    'ldb',
    'eca',
    'bncc',
    'pne',
    'lei',
    'legislacao',
    'direito',
    'estatuto',
    'regimento',
    'constituicao',
    'lbi',
    'dir',
  ],
};

/// Tipo pelo nome ou id da matéria; sem pista, conceito.
SubjectKind inferKind(String nameOrId) => _inferred(nameOrId) ?? _concept;

const _concept = SubjectKind.concept;

SubjectKind? _inferred(String nameOrId) {
  final words = fold(nameOrId).split(' ').toSet();
  for (final MapEntry(:key, value: hints) in _kindWords.entries) {
    if (hints.any(words.contains)) return key;
  }
  return null;
}

/// Lei citada no nome do tópico ("LDB", "Lei 14.254/2021") muda o método só
/// daquele tópico numa matéria de conceito.
SubjectKind topicKind(SubjectKind subject, String topic) {
  if (subject != SubjectKind.concept) return subject;
  final words = fold(topic).split(' ');
  const laws = {'ldb', 'eca', 'bncc', 'pne', 'legislacao', 'estatuto'};
  return words.any(laws.contains) ? SubjectKind.law : subject;
}
