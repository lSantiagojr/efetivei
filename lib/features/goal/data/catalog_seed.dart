/// Matérias comuns a concursos, gravadas no primeiro uso do banco v2.
///
/// Os ids curtos (`pt`, `dc`...) são os mesmos das questões de demonstração
/// em `study/domain/catalog.dart`, para que continuem ligadas às matérias.
const catalogSeed = <(String, String, List<String>)>[
  (
    'pt',
    'Português',
    [
      'Crase',
      'Concordância verbal',
      'Regência',
      'Pontuação',
      'Interpretação de texto',
    ],
  ),
  (
    'mat',
    'Raciocínio lógico',
    ['Proposições', 'Porcentagem', 'Sequências', 'Silogismos'],
  ),
  (
    'inf',
    'Informática',
    [
      'Windows 11',
      'Planilhas',
      'Segurança da informação',
      'Correio eletrônico',
    ],
  ),
  (
    'dc',
    'Dir. Constitucional',
    [
      'Direitos fundamentais',
      'Organização do Estado',
      'Poder Judiciário',
      'Remédios constitucionais',
    ],
  ),
  (
    'da',
    'Dir. Administrativo',
    ['Atos administrativos', 'Licitações', 'Agentes públicos', 'Improbidade'],
  ),
  ('dpe', 'Dir. Penal', []),
  ('dppe', 'Dir. Processual Penal', []),
  ('dci', 'Dir. Civil', []),
  ('dpci', 'Dir. Processual Civil', []),
  ('mtm', 'Matemática', []),
  ('atu', 'Atualidades', []),
  ('eti', 'Ética no serviço público', []),
  ('adm', 'Administração pública', []),
  ('arq', 'Arquivologia', []),
  ('ing', 'Inglês', []),
  ('leg', 'Legislação específica', []),
];
