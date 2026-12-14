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
| `study_regime.dart` | Regimes por prazo e por tempo diário, numa tabela |
| `study_allocation.dart` | Minutos de cada matéria na semana (programação dinâmica) |
| `study_scheduler.dart` | Encaixe guloso dos blocos em cada dia: a solução inicial |
| `study_search.dart` | Busca local determinística que só aceita trocas melhores |
| `plan_audit.dart` | Regras duras e nota de 0 a 100, usada pela busca e pelos testes |
| `study_method.dart` | Durações, limites, retomadas e textos dos motivos |

- **Prazo até a prova:** emergência (até 10 dias: foca no que mais rende, sem
  simulado completo, com aviso), curto (até 42: simulado a cada 14 dias),
  padrão (até 120: simulado a cada 14 dias a partir do 29º) e longo ou sem data
  (simulado mensal, redação quinzenal nas 8 primeiras semanas). Cada regime tem
  um alvo de teoria, questões, correção, memória, redação e prova cronometrada.
- **Tempo do dia:** até 45 min, um bloco e uma revisão curta; até 150 min, três
  atividades; acima, cinco. Teto de 6 h por dia e 120 min por matéria.
- **Peso na nota:** `CatalogExam.gradeShares` usa `blocos` (questões × pontos ×
  peso) e `redacao`. Sem blocos, usa a proporção de `questoes`, marcada como
  estimada.
- **Domínio:** `(acertos + 20·p0) / (respostas + 20)`, com p0 pelo nível
  declarado. No app, contam as respostas das últimas quatro semanas praticadas.
- **Fatia da matéria:** maximiza `Σ valor·(1 − e^(−x/τ))`, em que o valor é o
  peso vezes o que falta dominar, mais o risco de ficar abaixo do mínimo
  eliminatório. A fatia muda no máximo 5 pontos de uma semana para a outra.
- **Tópicos:** matéria difícil ou nova começa pela teoria. Matéria leve abre os
  tópicos antes de repetir. Todo tópico novo volta em 1 a 3 dias; o de matéria
  que vale 30% ou mais volta de novo em 5 a 8 dias.
- **Reta final:** quem decide a nota vira treino sem consulta. Nos dois últimos
  dias não há teoria e a véspera só tem revisão leve.
- **Viabilidade:** se o conteúdo não visto não cabe até a prova, o plano avisa
  quantas horas faltam (`contentDeficit`).

| Atividade | Minutos |
| --- | --- |
| Revisão e cartões | 10 a 15 |
| Questões | 25 a 35 (até 60 em dias de mais de 4 h) |
| Teoria | 25 a 60 |
| Redação / reescrita | 50 a 60 (40 se nenhum dia comporta) / 20 a 25 |
| Correção do simulado / refação | 20 a 45 / 30 a 45 |
| Mini-simulado (emergência) | 60 a 90 |

Desativar `spacedReview` desliga revisões por erros e cartões; a revisão manual
continua. No pedido de **somente revisar**, sem material o tempo fica livre.

Os testes rodam um banco de alunos sintéticos e gravam as notas em
`build/personas.md`.

### Simulados e redação

Usam a chave `wholeExamKey`, pois são da prova toda. Há um diagnóstico no começo
quando a prova completa passa de 120 min. Os completos são corrigidos na sessão
seguinte e refeitos de 2 a 4 dias depois. A reescrita da redação vem com dois
erros escolhidos para corrigir, e os temas não se repetem enquanto houver
inédito; se não derem até a prova, o plano avisa (`fewEssayThemes`).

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
