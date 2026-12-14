# Planejamento offline

## O que o perfil define

O aluno informa os minutos disponíveis de segunda a domingo. Zero reserva o dia
para descanso. Uma semana inteira com zeros pausa o estudo. O limite de 1.440
minutos valida a duração de um dia e não representa uma meta. A data da prova
fica livre, inclusive quando a prova ocorre à tarde. O chamador deve fornecer
datas civis no calendário do aluno.

`StudyStrategy` guarda o modo de agenda, o foco e as opções de intercalar e
espaçar. Só essas preferências e a versão entram no JSON da estratégia.
Horários, tentativas e dados da conta ficam de fora. Esse JSON ainda não é
um cronograma completo.

## Como a semana é montada

Cada arquivo de `domain/` faz uma coisa:

| Arquivo | Papel |
| --- | --- |
| `subject_kind.dart` | Tipo da matéria (cálculo, conceito, lei, atualidades, habilidade) e incidência |
| `study_regime.dart` | Prazo, tempo por dia, feriados, véspera e dias sem conteúdo novo |
| `study_allocation.dart` | Prioridade dos temas e fatia de cada matéria |
| `study_scheduler.dart` | Marca simulados e redações e preenche cada dia |
| `study_search.dart` | Checagem final: refaz o plano com mais peso a quem ficou de fora |
| `plan_audit.dart` | Regras duras, critérios finais e nota de 0 a 100 |
| `study_method.dart` | Parâmetros numéricos e textos dos motivos |

Os números são escolhas iniciais e ficam em `study_method.dart` e
`study_regime.dart`.

- **Prioridade:** valor da questão × questões esperadas × lacuna × facilidade ×
  incidência. A lacuna parte de 0,7 (fraco), 0,5 (médio) ou 0,25 (bom) e se
  aproxima do erro medido. Toda matéria tem ao menos 3% do tempo e nenhuma
  passa de 50%; quem vale metade da nota fica com 40% a 50%.
- **Mínimo eliminatório:** a parte projetada abaixo do mínimo mais 10 pontos
  ganha tempo antes e tem dois contatos com questões por semana.
- **Retomada:** 1 a 2 dias depois do primeiro contato e, então, a cada 10% a 25%
  dos dias que faltam, com teto de 7 ou 14 dias. Retomar é lembrar: questões,
  cartões ou escrita de memória.
- **Método:** segue o tipo da matéria. Base fraca abre com teoria e questões;
  os demais começam pelas questões e leem só o que errarem. Lei citada no nome
  do tópico muda o método daquele tópico.
- **Simulados:** diagnóstico nos 3 primeiros dias, completos a cada 10 a 14 dias
  (o último 7 a 10 antes), mini-simulado semanal, nenhum nos 2 últimos dias. Se o
  dia não comporta a prova inteira, entra só a objetiva. A correção leva 40% do
  tempo da prova e os erros são refeitos depois.
- **Redação:** uma por semana quando vale 10% ou mais, com estudo da grade antes
  da primeira, correção até o dia seguinte e reescrita do pior parágrafo.
- **Emergência (até 10 dias):** diagnóstico curto, um parcial, cinco temas novos
  da matéria mais pesada antes das retomadas e um bloco opcional na folga.
- **Checagem final:** critério que continue falhando sai como aviso
  (`unmetGoal`) na prévia.

| Atividade | Minutos |
| --- | --- |
| Revisão e cartões | 10 a 15 (caderno de erros até 60) |
| Questões (cerca de 30% é correção) | 20 a 60 |
| Teoria | 20 a 45 (lei seca até 30) |
| Redação | 40 a 60 |
| Grade (`rubric`) / correção (`grading`) / reescrita (`rewrite`) | 20 a 45 / 20 a 30 / 20 a 30 |
| Estratégia de prova (`strategy`) | 15 a 20 |

Até 45 min por dia entram dois blocos; o teto é de 6 h, com 120 min por matéria.

Desativar `spacedReview` desliga revisões por erros e cartões; a revisão manual
continua. No pedido de **somente revisar**, sem material o tempo fica livre.

Os testes rodam um banco de alunos sintéticos e gravam as notas em
`build/personas.md`.

### O que o aplicativo ainda não fornece

- Resultado de diagnóstico e de simulado: o plano usa só as respostas do banco.
  Depois de um simulado, o aluno reorganiza a semana por "Ajustar semana".
- Tipo do erro (não sabia, confundiu, desatenção): vale só a taxa de acerto.
- Tema de redação de atualidades marcado no acervo: sem isso não há alternância.
- Incidência e tipo de matéria no `catalogo.json`: os campos `incidencia` e
  `tipo` são opcionais; sem eles, incidência igual e tipo inferido pelo nome.

## Evidências e escolhas de produto

- [Dunlosky e colaboradores, 2013](https://pubmed.ncbi.nlm.nih.gov/26173288/)
  encontraram suporte amplo para prática de recuperação e estudo distribuído.
  Uma revisão pode começar com uma tentativa de lembrar antes de consultar a resposta.
- [Cepeda e colaboradores, 2008](https://pubmed.ncbi.nlm.nih.gov/19076480/)
  observaram que o intervalo de revisão depende do horizonte de retenção.
  O planejador deve considerar a distância até a prova.
- [Brunmair e Richter, 2019](https://pubmed.ncbi.nlm.nih.gov/31556629/)
  encontraram efeitos diferentes conforme o material. Intercalar fica opcional.

Os percentuais são escolhas iniciais para o piloto. Esses estudos não definem
a divisão ideal para cada nível de um candidato a concurso.

## Calendário de sete dias

`localInventory` cruza as matérias do objetivo com o catálogo e o banco local.
O chamador pode restringir os assuntos pelo programa, informar pesos, indicar
o perfil do cargo e vincular matérias personalizadas. O vínculo usa nomes
normalizados e equivalências explícitas. Quando uma matéria do edital reúne
duas disciplinas, o bloco guarda a chave de origem para abrir o treino certo.
Teoria significa leitura por conta própria.
Uma questão errada na tentativa mais recente torna o tópico elegível para
revisão. Ainda não há cálculo individual da data ideal de repetição.

`generateStudyCalendar` aceita até sete datas civis consecutivas. A data UTC
representa apenas o dia do calendário. Use os componentes ano, mês e dia
diretamente. O início de cada bloco é relativo à janela diária de estudo.
Para recalcular, envie as reservas concluídas e fixadas. O gerador preserva
essas reservas, informa conflitos e não transfere pendências automaticamente.
No ciclo, passe o cursor devolvido para desempatar a ordem das matérias, e em
`history` os blocos de **todas** as semanas salvas: é dele que saem os tópicos
vistos, o último simulado e a redação a reescrever.

Simulados dependem de uma prova completa com duração conhecida. O adaptador
local ainda não fornece provas completas, então no app eles não aparecem. A
redação só entra se o objetivo indicar essa etapa e houver tema e tempo.

## Sugestões locais

O histórico do banco fornece uma observação por resposta. A sessão guarda
até 4.000 registros recentes de votos em cartões e estudo livre, com descarte
dos anteriores aos últimos 28 dias na próxima gravação. A análise sempre
filtra as datas. Os totais antigos não geram observações retroativas.

O painel agrupa atividade, matéria e assunto. Os padrões iniciais do piloto
exigem 15 tentativas em três datas. Até 70% sugere prática, a partir de 85%
sugere manutenção. Para comparar dias ou turnos, cada grupo precisa passar
pelo filtro e a diferença precisa atingir 15 pontos percentuais. Tentativas
podem incluir repetições do mesmo item. O resultado é uma sugestão para o
aluno experimentar, sem atribuir causalidade ou alterar a agenda.

Simulados e redações ainda não alimentam o painel com eventos reais.

## Uso no aplicativo

Hoje e Plano compartilham o mesmo calendário. O aluno escolhe a disponibilidade
e o método, confere sete dias e aplica a prévia. A primeira sugestão é de 45
minutos de segunda a sexta. A criação da próxima semana reaproveita a rotina,
desliga a opção temporária de só revisar e preserva as semanas anteriores.

Para concluir, fixar ou adiar, toque no bloco. Iniciar uma ferramenta sozinho
não comprova a conclusão. O progresso soma os minutos planejados dos blocos
marcados como concluídos. Ao adiar, o app procura espaço na janela atual e
pode propor uma troca de mesma duração se os dias estiverem cheios. A prévia
requer confirmação. A troca automática não desloca blocos fixados ou concluídos.

O histórico local fica nas preferências do Drift, vinculado à identificação
do objetivo, concurso, cargo e edital. A ação de gravação verifica a revisão
antes de substituir a janela. O formato interno não é o de troca. Para exportar e importar
semanas, use `plan_exchange.dart` (modelo sem dados pessoais).
