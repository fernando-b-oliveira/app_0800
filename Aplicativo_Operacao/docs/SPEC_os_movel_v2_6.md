# SPEC — MSGÁS Serviço de Campo v2.6.0

## 1. Problema
1. O nome do aplicativo (`MSGÁS Placas`) não reflete o escopo atual de operação de campo.
2. A tentativa de gravar entradas manuais na aba `Lançamento` (`AddJournalEntry`) mostrou-se inflexível no IFS10; a gestão definiu que a aba `Lançamento` pode ser ignorada (mantendo o fluxo padrão com a hora do envio), priorizando 100% o preenchimento correto da `Descrição da Falha` (`ErrDescrLo`) ao marcar `Serviço Concluído` (`WORKDONE`).
3. Ao concluir uma OS, o aplicativo apagava o rascunho local (`_rascunhos.remove`), fazendo com que, ao abrir a OS na aba `Serv. Concl.`, os campos preenchidos pelo técnico sumissem.
4. OS históricas (`FINISHED`) retornadas via `JtExecutionInstance` sem registro em `ActiveSeparateSet` podiam ficar presas em `No Celular` com `woObjstate == ''`.

## 2. Objetivo
Renomear o aplicativo para **MSGÁS SERVIÇO DE CAMPO**, simplificar a conclusão `WORKDONE` focada na `Descrição da Falha` (`ErrDescrLo`) e datas da Tarefa (sem chamadas `AddJournalEntry`), preservar e reconstruir os dados preenchidos na aba `Serv. Concl.` em modo leitura, e corrigir o filtro de OS históricas.

## 3. Regras de Negócio
1. **Nome Oficial do App:** `MSGÁS SERVIÇO DE CAMPO` em `AndroidManifest.xml`, `MaterialApp.title` e tela inicial.
2. **Conclusão `WORKDONE` sem `AddJournalEntry`:** `sincronizarHorariosEConcluirNoIFS` grava datas/classificação na Tarefa, conclui a execução (`Travel` -> `Arrived` -> `StartWork` -> `CompleteWork` usando as horas confirmadas/envio), grava `ErrDescrLo` em CRLF e marca `WORKDONE` (nunca `FINISHED`).
3. **Preservação na Aba `Serv. Concl.`:** Não remover o rascunho local ao concluir (`onFinalizada`); além disso, quando não houver rascunho local, fazer parse automático de `ErrDescrLo` (`extrairRascunhoDeFalhaOriginal`) para exibir os horários, dados 0800/Acompanhamento e relato preenchidos. Cards em `Serv. Concl.` ficam em modo consulta (campos bloqueados para edição, sem botão de concluir, mantendo botão `Copiar`).
4. **Filtro de OS Históricas:** `listarAtribuicoesMoveis` consulta `HistoricalSeparateSet` como fallback para `woNos` ausentes de `ActiveSeparateSet`, e `filtrarAtribuicoesPorAba` trata `objstate == 'COMPLETED'` com `woObjstate == ''` como `concluidas`.

## 4. Casos de Aceite
| Caso | Entrada / Condição | Saída Esperada |
|---|---|---|
| CA01 | `AndroidManifest.xml` e `main.dart` | Nome exibido = `MSGÁS SERVIÇO DE CAMPO`. |
| CA02 | `os_movel_service.dart` | Sem chamadas `AddJournalEntry`, `ActiveSeparate_Finish` ou `JtTask_Finish`; mantém `WORKDONE` e `ErrDescrLo`. |
| CA03 | `extrairRascunhoDeFalhaOriginal` | Reconstrói horários, dados 0800, dados Acompanhamento e relato a partir de um `ErrDescrLo` salvo no IFS10. |
| CA04 | `onFinalizada` e `OsMovelCard` em `Serv. Concl.` | Rascunho é preservado e o card exibe os campos preenchidos em modo somente leitura com botão `Copiar`. |
| CA05 | `filtrarAtribuicoesPorAba` com OS histórica (`COMPLETED` + `woObjstate: ''`) | Classificada em `concluidas` (`Serv. Concl.`), nunca em `celular`/`todas`. |
| CA06 | `cancelarOsCriadaNoAppNoIFS` em OS transferida para móvel (`TransferredToMobile`) | Cancela atribuição móvel com motivo `'MOB'` antes de cancelar Tarefa (`CancelTask`) e OS (`BulkCancelWo`), evitando `ORA-20110: JtTask.CANCELTASKMOBILE`. |
