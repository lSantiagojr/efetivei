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

As regras puras ficam em `study_method.dart`; o calendário, em
`study_calendar.dart` (tipos e API) e `study_scheduler.dart` (distribuição).

- **Tempo do dia:** cerca de 15% ficam de folga (passos de 5 min). O teto é de
  6 h; acima disso o plano avisa. Até 120 min disponíveis entram no máximo 3
  atividades, acima disso 5. As durações esticam dentro da faixa do tipo para
  preencher o dia.
- **Peso na nota:** `CatalogExam.gradeShares` usa `blocos` (questões × pontos ×
  peso) e `redacao` (peso × pontos). Sem blocos, usa a proporção de `questoes`,
  marcada como estimada.
- **Domínio:** `(acertos + 20·p0) / (respostas + 20)`, com p0 de 0,35 (nunca
  estudei), 0,45 (difícil), 0,55 (médio) ou 0,75 (fácil).
- **Fatia de cada matéria:** proporcional a `peso × max(0,85 − domínio; 0,05)`,
  com teto de 30% (maior com menos de quatro matérias) ou 50% se ela vale metade
  da nota, e nunca acima de 2,5× a parte dela entre as objetivas. Difícil com
  mínimo eliminatório não fica atrás de matéria nunca estudada. Matéria parada
  há N dias (15% dos dias até a prova, entre 5 e 14; 7 sem data) ganha um contato.
- **Semana a semana:** com respostas registradas, a fatia fica a até 5 pontos da
  que a matéria teve nos 7 dias anteriores, sem cobrar atraso antigo. O limite
  vale para a fatia calculada; blocos inteiros podem passar um pouco dele. O
  modelo não guarda resultado de simulado, então ele não entra na conta.
- **Tópicos:** seguem a ordem do acervo. Difícil ou nunca estudada começa pela
  teoria (exemplo resolvido e prática); média começa pelas questões; fácil fica
  nas questões. Revisão e cartões só depois de um estudo em dia anterior. Revisão
  manual e **somente revisar** são pedidos do aluno e não passam por essa trava.
- **Retomadas:** todo tópico novo volta em 1 a 3 dias (1 a 2 com domínio abaixo
  de 45%), com questões ou, sem elas, cartões ou revisão. Um tópico só é aberto
  se houver vaga para essa volta. A segunda volta, de 7 a 10 dias, entra quando
  cabe; na matéria que decide a nota, abrir tópico vem antes.
- **Matéria que decide a nota** (30% ou mais e acima da média): abre todos os tópicos antes da reta
  final dela (um terço da preparação, entre 14 e 28 dias) e, nela, só tem casos
  inéditos sem consulta e revisão da teoria dos erros. O que não couber vira o
  aviso `uncoveredTopic`.

| Atividade | Minutos |
| --- | --- |
| Revisão e cartões | 10 a 15 |
| Questões | 25 a 35 |
| Teoria | 25 a 60 (nova ou difícil, a mais de 14 dias da prova: 40 a 60) |
| Redação / reescrita | 50 a 60 (40 se nenhum dia comporta) / 20 a 25 |
| Correção do simulado / refação | 20 a 45 / 30 a 45 |

A proporção de teoria, questões e revisão da fase (`activityMix`) decide a
revisão extra da reta final e o que fazer quando os tópicos já foram vistos. A
28 dias da prova, matéria fraca e de peso pequeno não é aberta; nos dois últimos
dias não há teoria, e na véspera só revisão leve de até 60 min. Cada bloco guarda
um motivo (`reason`), mostrado ao aluno.

Desativar `spacedReview` desliga revisões por erros e cartões; a revisão manual
continua. No pedido de **somente revisar**, sem material o tempo fica livre.

### Simulados e redação

Usam a chave `wholeExamKey`, pois são da prova toda. Há um diagnóstico de até
120 min no começo (quando a prova completa passa disso). Os completos vêm a cada
duas semanas, contando de trás para frente até a janela de 7 a 13 dias antes da
prova, e só entram se couberem em 40% de uma semana normal. A sessão seguinte é
para pontuar e separar erros e chutes; de 2 a 4 dias depois do simulado completo,
eles são refeitos sem olhar a solução. Há uma redação por semana, no dia de mais
tempo, e a reescrita na semana seguinte. Os temas não se repetem enquanto houver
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
