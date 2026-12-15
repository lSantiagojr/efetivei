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
 ]
}''');
List<Map<String, dynamic>> entries(String key) =>
    (catalog[key] as List).cast<Map<String, dynamic>>();
