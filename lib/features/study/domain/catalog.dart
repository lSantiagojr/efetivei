import 'dart:convert';

final Map<String, dynamic> catalog = jsonDecode(r'''{
 "SUBJ": {
  "pt": {
   "n": "Português"
  },
  "dc": {
   "n": "Dir. Constitucional"
  },
  "inf": {
   "n": "Informática"
  },
  "mat": {
   "n": "Raciocínio lógico"
  },
  "da": {
   "n": "Dir. Administrativo"
  }
 },
 "TOPICS": {
  "pt": [
   "Crase",
   "Concordância verbal",
   "Regência",
   "Pontuação",
   "Interpretação de texto"
  ],
  "dc": [
   "Direitos fundamentais",
   "Organização do Estado",
   "Poder Judiciário",
   "Remédios constitucionais"
  ],
  "inf": [
   "Windows 11",
   "Planilhas",
   "Segurança da informação",
   "Correio eletrônico"
  ],
  "mat": [
   "Proposições",
   "Porcentagem",
   "Sequências",
   "Silogismos"
  ],
  "da": [
   "Atos administrativos",
   "Licitações",
   "Agentes públicos",
   "Improbidade"
  ]
 },
 "QUESTIONS": [
  {
   "id": "q1",
   "s": "pt",
   "tp": "Crase",
   "src": "Questão inédita · nível médio",
   "e": "Assinale a alternativa em que o acento grave indicativo de crase está empregado corretamente.",
   "a": [
    "Entreguei o relatório à ele ontem.",
    "Refiro-me à pessoas que chegaram cedo.",
    "Chegamos à uma conclusão rápida.",
    "Assisti à peça de estreia no sábado.",
    "Começou à chover no fim da tarde."
   ],
   "ok": 3,
   "x": "\"Assistir\", no sentido de ver, exige a preposição \"a\", e \"peça\" admite o artigo \"a\". Nas demais há pronome pessoal, plural sem artigo, artigo indefinido e verbo: casos sem crase."
  },
  {
   "id": "q2",
   "s": "pt",
   "tp": "Crase",
   "src": "Questão inédita · nível médio",
   "e": "Em qual frase o acento grave foi usado corretamente?",
   "a": [
    "Vou à pé até o fórum.",
    "Ficaram cara à cara na audiência.",
    "O expediente vai das 9h às 18h.",
    "O termo foi escrito à lápis.",
    "A diretora dirigiu-se à todos os servidores."
   ],
   "ok": 2,
   "x": "Em intervalo de horário com \"das... às\" há crase. Não há crase antes de palavra masculina (pé, lápis), entre palavras repetidas (cara a cara) nem antes de pronome indefinido (todos)."
  },
  {
   "id": "q3",
   "s": "pt",
   "tp": "Crase",
   "src": "Questão inédita · nível médio",
   "e": "Em qual alternativa o acento grave é facultativo?",
   "a": [
    "Entreguei o processo à minha chefe.",
    "A reunião começou às 10h.",
    "Fez alusão à crise fiscal.",
    "Refiro-me à diretora do setor.",
    "Voltou à sala de audiências."
   ],
   "ok": 0,
   "x": "Antes de pronome possessivo feminino no singular o artigo é opcional, então a crase também é. Nas demais ela é obrigatória."
  },
  {
   "id": "q4",
   "s": "dc",
   "tp": "Organização dos Poderes",
   "src": "Questão inédita · nível médio",
   "e": "Segundo a Constituição Federal de 1988, são Poderes da União, independentes e harmônicos entre si:",
   "a": [
    "o Legislativo, o Executivo e o Judiciário.",
    "o Legislativo, o Executivo, o Judiciário e o Ministério Público.",
    "o Executivo, o Judiciário e o Tribunal de Contas.",
    "o Legislativo, o Executivo e a Defensoria Pública.",
    "apenas o Executivo e o Legislativo."
   ],
   "ok": 0,
   "x": "Art. 2º da CF/88. Ministério Público, Defensoria e Tribunais de Contas não são Poderes."
  },
  {
   "id": "q5",
   "s": "inf",
   "tp": "Windows 11",
   "src": "Questão inédita · nível médio",
   "e": "No Windows, qual atalho copia o item selecionado para a área de transferência?",
   "a": [
    "Ctrl + V",
    "Ctrl + X",
    "Ctrl + C",
    "Ctrl + Z",
    "Ctrl + A"
   ],
   "ok": 2,
   "x": "Ctrl + C copia; Ctrl + V cola; Ctrl + X recorta; Ctrl + Z desfaz; Ctrl + A seleciona tudo."
  },
  {
   "id": "q6",
   "s": "mat",
   "tp": "Silogismos",
   "src": "Questão inédita · nível médio",
   "e": "Se todo servidor é concursado e Ana é servidora, então:",
   "a": [
    "Ana pode não ser concursada.",
    "Ana é concursada.",
    "todo concursado é servidor.",
    "nenhum concursado é servidor.",
    "Ana não é servidora."
   ],
   "ok": 1,
   "x": "Se todos os servidores são concursados e Ana é servidora, Ana é concursada. A recíproca não é garantida."
  }
 ],
 "FLASH": [
  {
   "subject": "pt", "topic": "Crase",
   "f": "Há crase antes de palavra masculina?",
   "b": "Em regra, não. Exceção: quando a expressão \"à moda de\" está subentendida, como em \"bife à milanesa\"."
  },
  {
   "subject": "dc", "topic": "Remédios constitucionais",
   "f": "Art. 5º, LXXIII: qual remédio constitucional?",
   "b": "Ação popular, que pode ser proposta por qualquer cidadão."
  },
  {
   "subject": "da", "topic": "Princípios administrativos",
   "f": "Princípios do art. 37 da CF (LIMPE)",
   "b": "Legalidade, impessoalidade, moralidade, publicidade e eficiência."
  },
  {
   "subject": "dc", "topic": "Remédios constitucionais",
   "f": "Para que serve o habeas data?",
   "b": "Conhecer ou retificar informações sobre a própria pessoa em registros de entidades públicas."
  }
 ],
 "TEMAS": [
  {
   "t": "Os desafios do acesso à justiça digital no Brasil",
   "tx": [
    {
     "h": "Texto I",
     "p": "A tramitação eletrônica reduziu deslocamentos e encurtou prazos em muitos tribunais. Audiências por videoconferência viraram rotina e permitiram que partes em cidades distantes participassem sem custo de viagem."
    },
    {
     "h": "Texto II",
     "p": "Parte da população ainda não tem conexão estável nem aparelho adequado para acompanhar um processo on-line. Para essas pessoas, o balcão presencial continua sendo a principal porta de entrada do Judiciário."
    }
   ]
  },
  {
   "t": "Saúde mental e qualidade do serviço público",
   "tx": [
    {
     "h": "Texto I",
     "p": "Afastamentos por ansiedade e esgotamento cresceram entre servidores nos últimos anos. Equipes reduzidas e metas sem revisão aparecem entre as causas mais citadas."
    },
    {
     "h": "Texto II",
     "p": "Órgãos que adotaram escuta periódica e redistribuição de tarefas relatam menos afastamentos e atendimento mais rápido ao cidadão."
    }
   ]
  },
  {
   "t": "Mobilidade urbana e o direito à cidade",
   "tx": [
    {
     "h": "Texto I",
     "p": "Em grandes centros, o trabalhador da periferia pode passar mais de três horas por dia no transporte coletivo, tempo retirado do descanso, do estudo e da família."
    },
    {
     "h": "Texto II",
     "p": "Corredores exclusivos, integração tarifária e calçadas acessíveis são medidas de custo relativamente baixo que alteram a rotina de milhões de pessoas."
    }
   ]
  },
  {
   "t": "Desinformação e participação democrática",
   "tx": [
    {
     "h": "Texto I",
     "p": "Conteúdos falsos circulam mais rápido quando provocam medo ou indignação. A correção posterior raramente alcança o mesmo público da mensagem original."
    },
    {
     "h": "Texto II",
     "p": "Programas de educação midiática nas escolas ensinam a verificar fontes, datas e autoria antes de compartilhar uma informação."
    }
   ]
  }
 ],
 "TOOLS": [
  {
   "id": "treino",
   "n": "Treino",
   "d": "Questões por tópico",
   "i": "target"
  },
  {
   "id": "simulado",
   "n": "Simulado",
   "d": "Prova cronometrada",
   "i": "timer"
  },
  {
   "id": "flash",
   "n": "Flashcards",
   "d": "Revisão rápida",
   "i": "cards"
  },
  {
   "id": "redacao",
   "n": "Redação",
   "d": "Oficina e temas",
   "i": "pen"
  },
  {
   "id": "provas",
   "n": "Provas anteriores",
   "d": "Por ano e banca",
   "i": "doc"
  },
  {
   "id": "erros",
   "n": "Caderno de erros",
   "d": "Revisão guiada",
   "i": "alert"
  },
  {
   "id": "livre",
   "n": "Estudo livre",
   "d": "Cronômetro aberto",
   "i": "book"
  },
  {
   "id": "favs",
   "n": "Favoritas",
   "d": "Questões salvas",
   "i": "star"
  }
 ],
 "FRIENDS": [
  {
   "n": "Lucas Prado",
   "st": "Estudando Português · 25 min"
  },
  {
   "n": "Bia Fontes",
   "st": "Online"
  },
  {
   "n": "Jô Andrade",
   "st": "Em uma sala"
  },
  {
   "n": "Rafa Lima",
   "st": "Visto há 2 h"
  }
 ]
}''');
List<Map<String, dynamic>> entries(String key) =>
    (catalog[key] as List).cast<Map<String, dynamic>>();
