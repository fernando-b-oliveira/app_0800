# SPEC — Módulo OS Dispositivo Móvel v2.5.0 (`app_ifs_flutter`)

## 1. Problema
Após testes em campo na versão 2.4.0 (OS `38221` e `38235`), foram identificados pontos críticos de fluxo, governança e UX:
1. O fallback `ActiveSeparate_Finish` / `JtTask_Finish` encerrava definitivamente a OS como **Concluído (`FINISHED`)** diretamente pelo celular, impedindo a revisão gerencial no IFS Desktop antes do encerramento final.
2. A conclusão em campo disparava transições redundantes de estado (`Serviço Concluído -> Iniciado -> Serviço Concluído`), poluindo a aba **Lançamento (`WorkOrderJournal`)** sem registrar os 4 pontos individuais com os horários exatos preenchidos pelo técnico.
3. A nomenclatura `B.O.` na interface e na `Descrição da Falha` (`ErrDescrLo`) era inadequada para registro oficial, e o campo `Local / Regional` era desnecessário no preenchimento de campo.
4. A barra superior fixa de pílulas (`Placas | OS Móvel | Medidas RDS`) deixava o topo carregado visualmente.
5. Faltavam edição segura da diretriz (`ErrDescr`) e cancelamento controlado **exclusivamente** para OS criadas pelo próprio dispositivo no app, além de bloqueio contra criação/renomeação de OS contendo a palavra `"teste"` em produção.

## 2. Objetivo
Dado um atendimento em campo no aplicativo móvel MSGÁS, permitir que o técnico escolha/edite os 4 horários livremente, registre os 4 pontos limpos com suas horas exatas na aba `Lançamento` e a `Descrição da Falha` formatada no envio único final, marcando a OS apenas como **Serviço Concluído (`WORKDONE`)** e removendo-a do painel ativo do técnico, com topo limpo e controle exclusivo de edição/cancelamento para OS criadas no dispositivo.

## 3. Entradas e Saídas
- **Entradas:**
  - Horários locais editáveis (`0. Chamada 0800`, `1. Saída da MSGÁS`, `2. Chegada no Local`, `3. Início do Diagnóstico`, `4. Finalização / Saída do Local`) e data base (`YYYY-MM-DD`).
  - Formulário `0800` (sem `Local / Regional`) e/ou `Acompanhamento`, além do relato de atendimento.
  - Ações do card: Editar Diretriz (máx. 60 caracteres) e Cancelar OS (somente para `woNo` registrados como criados pelo dispositivo no `SharedPreferences`).
- **Saídas no IFS10:**
  - `POST MaintEngApp.svc/AddJournalEntry` (até 4 entradas limpas, 1 por ponto preenchido, com `DateTimeStamp` = hora local confirmada sem milissegundos).
  - `PATCH JtTaskSet` (`FixedStart`, `ActualStart`, `ActualFinish`, `PlannedStart`, `PlannedFinish`, `WorkTypeId`, `WorkStageId`, `PriorityId`).
  - `PATCH ActiveSeparateSet(WoNo=...)` (`ErrDescrLo` em CRLF, 1 item por linha; `ErrDescr` na edição de diretriz).
  - Transição máxima para **Serviço Concluído (`WORKDONE`)** — removendo a OS das abas `No Celular` e `Ativas`.

## 4. Regras de Negócio
1. **Status Máximo em Campo (`WORKDONE`):** O app **nunca** deve invocar `ActiveSeparate_Finish` ou `JtTask_Finish`. Deve avançar no máximo até `WORKDONE` (`Serviço Concluído`), retirando a OS imediatamente da fila ativa do técnico.
2. **Envio Único para Lançamento:** Durante o atendimento, os 4 pontos ficam apenas no rascunho local. Na confirmação final, o app grava de uma só vez os 4 pontos no `WorkOrderJournal` via `MaintEngApp.svc/AddJournalEntry` com `DateTimeStamp` exato, checando estados antes de transicionar Tarefa/OS para evitar vai-e-volta no `Lançamento`.
3. **Nomenclatura `Diagnóstico`:** Toda menção visível a `B.O.` deve ser substituída por `Diagnóstico` (`3. Diagnóstico` / `3. Início do Diagnóstico` / `Início do Diagnóstico:`), mantendo a chave interna `inicioBo` para compatibilidade com rascunhos salvos.
4. **Remoção de `Local / Regional`:** Não exibir nem validar `Local / Regional` (`CGR/TLG/CRB`) na seção 0800 e não emitir a linha `Local:` em `ErrDescrLo` (o `Contract`/site da OS continua automático internamente).
5. **Topo Limpo:** Remover as pílulas fixas do `AppBar`; alternar entre `Placas`, `OS Dispositivo Móvel` e `Medidas RDS` exclusivamente via menu dropdown no título do `AppBar`, com badges de pendências dentro do menu.
6. **Governança de OS Criadas no Dispositivo:** Persistir `os_movel_criadas_app_<RESOURCE_ID>` em `SharedPreferences`. Somente OS criadas no app habilitam os botões **Editar Diretriz** (`PATCH ErrDescr`) e **Cancelar OS** (`ActiveSeparate_Cancel` / `JtTask_Cancel` / `JtExecutionInstance_Cancel` / `BulkCancelWo`). OS enviadas pelo escritório ficam protegidas.
7. **Bloqueio de `"teste"` na Diretriz:** Impedir abertura ou alteração de diretriz que contenha a palavra `"teste"` / `"testes"` (case-insensitive, word boundary `\btestes?\b`) no aplicativo.

## 5. Casos de Aceite
| Caso | Entrada / Condição | Saída Esperada |
|---|---|---|
| CA01 | Código de `os_movel_service.dart` | Sem `ActiveSeparate_Finish` e `JtTask_Finish`; possui `AddJournalEntry`, `JtTaskWorkDone`, `ActiveSeparate_WorkDone`, `atualizarDiretrizOsNoIFS` e `cancelarOsCriadaNoAppNoIFS`. |
| CA02 | `montarEntradasLancamentoPontos` com 4 pontos + virada de meia-noite | Gera 4 entradas na ordem `1..4` com `DateTimeStamp` local sem ms (somando +1 dia após `00:00`) e omite pontos marcados como `Não tem`. |
| CA03 | `validarDiretrizOs("0800 - Teste")` vs `"Cheiro de gás - Rua X"` | Bloqueia qualquer diretriz com `\btestes?\b`; aceita diretriz real válida. |
| CA04 | `montarTextoFalhaCampo` e `validarFinalizacaoOsCampo` | Sem `Local:` na `ErrDescrLo`, sem exigência de `0800_local`, e com `Início do Diagnóstico:` sem `B.O.`. |
| CA05 | Topo da `AppBar` em `main.dart` | Sem `_pilulaModuloRapido` nem `bottom: PreferredSize`; troca de módulo apenas no `PopupMenuButton` com badges. |
| CA06 | Card de OS criada no app vs enviada pelo escritório | `Editar Diretriz` e `Cancelar OS` exibidos apenas quando `criadaNoApp == true` e OS não finalizada. |
| CA07 | Conclusão em campo (`WORKDONE`) | Card atualiza `woObjstate = 'WORKDONE'`, sai imediatamente de `No Celular`/`Ativas` e aparece em `Serv. Concl.`. |

## 6. Fora de Escopo
- Criar ou cancelar registros reais no ambiente `MSPRD10` durante a bateria automatizada de validação.
- Alterar fluxos de medição das estações em `Medidas RDS` (exceto remover a barra fixa superior em `main.dart`).

## 7. Ambiente
- Windows + Flutter (`C:\Automacao\Ferramentas\flutter\bin\flutter.bat`) + JDK 17.0.21 + Android SDK (`C:\Automacao\Ferramentas\android-sdk`).
