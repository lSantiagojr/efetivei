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
`study_calendar.dart`.

- **Tempo do dia:** cerca de 15% ficam de folga (passos de 5 min). O teto é de
  6 h; acima disso o plano avisa.
- **Matérias por dia:** 1 até 40 min, 2 até 100, 3 ou 4 até 240 e 4 a 6 acima.
- **Blocos:** um por matéria, de 25 a 90 min. Até 120 min por matéria no dia;
  acima de 90 vira duas partes separadas. Revisões e cartões têm de 10 a 25 min
  e ocupam até 30% do dia.
- **Domínio:** `(acertos + 20·p0) / (respostas + 20)`, com p0 de 0,35 (nunca
  estudei), 0,45 (difícil), 0,55 (médio) ou 0,75 (fácil).
- **Prioridade:** `peso × max(0,85 − domínio; 0,05)`. O peso é a parte das
  questões da prova, quando o catálogo informa. Matéria com mínimo eliminatório
  não fica abaixo da média.
- **Rodízio:** frequência proporcional à prioridade, teto semanal de 30% (maior
  com menos de quatro matérias), evitando repetir o dia anterior. Matéria parada
  há N dias passa na frente (N = 15% dos dias até a prova, entre 2 e 14; 7 sem
  data). É o melhor possível: com muitas matérias e pouco tempo, N pode estourar.

| Fase (teoria/questões/revisão) | Quando |
| --- | --- |
| 50/35/15 | domínio médio abaixo de 0,5 e prova a mais de 42 dias ou sem data |
| 30/50/20 | domínio médio a partir de 0,5 ou prova em até 42 dias |
| 10/60/30 | reta final, até 28 dias |

O foco em questões usa 10/70/20 e o foco reta final, 0/65/35. Na reta final,
matéria fraca e de peso pequeno não é aberta; nos dois últimos dias não há
teoria. Cada bloco guarda um motivo (`reason`), mostrado ao aluno.

Desativar `spacedReview` desliga revisões por erros e cartões; a revisão manual
continua. No pedido de **somente revisar**, sem material o tempo fica livre.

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
`history` os blocos anteriores para alternar matérias e assuntos.

Cada janela aceita até um simulado e uma redação. Simulados dependem de uma
prova completa com duração conhecida. O adaptador local ainda não fornece
provas completas. Uma redação só entra se o objetivo indicar essa etapa e
houver tema e tempo. O padrão inicial de 30 minutos pode ser ajustado.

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
