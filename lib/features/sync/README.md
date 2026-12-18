# Sincronização dos estudos

A sincronização é optativa e usa o escopo Google `drive.appdata`. Os arquivos
ficam no `appDataFolder` da conta Google confirmada. A autorização é independente
da permissão usada para materiais. Desligar interrompe as trocas e mantém os
arquivos já enviados. Ao trocar de conta, o app pede consentimento antes de
baixar ou enviar dados da nova conta.

## Lote v1

Cada publicação é um lote JSON UTF-8 imutável, chamado
`efetivei-sync-<sha256 dos bytes em hexadecimal>.json`. O envelope contém
`schemaVersion` (inteiro `1`), `ownerGoogleSub` (texto) e `records` (lista).
O lote abaixo registra a remoção de uma favorita.

```json
{
  "schemaVersion": 1,
  "ownerGoogleSub": "123456789012345678901",
  "records": [
    {
      "table": "bookmarks",
      "id": "31040d50-9ff2-4c3a-a36f-a0be47b8b9f3",
      "updated_at": 1797435600000,
      "deleted_at": 1797435600000,
      "data": {"created_at": 1797435500}
    }
  ]
}
```

O registro tem o UUID original (`bookmarks` usa o UUID da questão). IDs
estáveis de matérias podem ser chaves de catálogo. Preferências usam a chave
única `name` e respostas de simulado usam `(mock_id, position)` para reconciliar
UUIDs atribuídos independentemente. `updated_at` e `deleted_at` são inteiros em
milissegundos desde a época Unix. `deleted_at` é nulo para registros ativos e
igual a `updated_at` para remoções. Em `data`, as datas do SQLite como
`created_at` e `exam_date` usam segundos, e booleanos usam inteiros 0 e 1.

As colunas permitidas estão em `data/sync_projection.dart`. O lote contém
favoritas, respostas (incluindo modo e chute), planos, simulados, objetivo e
suas matérias, matérias/tópicos adicionados, preferências e metadados dos
materiais do Drive que têm o mesmo `ownerGoogleSub`. O catálogo embutido, o
conteúdo de questões anuladas, os PDFs e as filas e chaves internas ficam
fora do formato. Questões são referenciadas pelo UUID. Questões anuladas são
reconstruídas pela prova e posição usando o catálogo local.

## Aplicação e reenvio

O cliente valida todos os lotes encontrados antes de abrir a transação de
junta. Qualquer versão futura ou conteúdo inválido cancela a junta. O maior
`updated_at` vence. Em empate, vence uma remoção, depois a maior representação
JSON canônica em ordem lexical por unidade UTF-16, com chaves de `data`
ordenadas. Um relógio local
atrasado gera a próxima data acima das revisões conhecidas pelo aparelho.
Edições independentes de aparelhos que ainda não se viram seguem as datas
declaradas. O objetivo ativo de maior revisão fica ativo no banco local.
Referências a questões ausentes do catálogo local ficam na réplica até que
o catálogo necessário esteja disponível.

A transação também salva a réplica e o estado observado em preferências
internas do banco v7. Depois, envia apenas revisões que o Drive ainda não
mostrou. Um arquivo incompleto só fica visível ao finalizar o upload. Se o
cliente perder a resposta do Drive, o reenvio do mesmo lote reaproveita o ID
reservado. A junta por registro também tolera arquivos repetidos. O histórico
é aditivo e não há compactação nesta versão.
O transporte recusa lotes acima de 64 MiB.
