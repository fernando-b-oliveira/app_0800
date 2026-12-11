# Plano de Manutenção — App MSGÁS Operação (`v3.10.6`)

**Data:** 10/12/2026  
**Escopo:** Hotfix de Campo `BUG-031` a `BUG-034` (`CA-75` a `CA-78`) + Prevenção de Regressão e Saneamento no IFS10

---

## 1. Diagnóstico Forense (Evidências Reais do IFS10 em 10/12/2026)

A inspeção direta na base de produção (`erp.exemplo.com.br`) sobre a conta do técnico **FERNANDO** (`ResourceSeq: 319`, `Site: CGR`, OS `#36706` — *"Inspeção Caixas de Válvula-Segredo 3"*, `Objstate: STARTED`) confirmou a causa raiz de cada relato de campo:

| Bug | Sintoma reportado em campo | Evidência forense encontrada no IFS10 / App |
| :--- | :--- | :--- |
| **`BUG-031`** (`CA-75`) | Retomar viagem após pausa iniciava o serviço automaticamente (`WORKSTARTED`) | 1) `estadosAtivos` em `os_movel_consulta_part.dart` omitia `'ONHOLD'`; 2) se `estadoAntesPausa` estivesse vazio, `os_clock_repository.dart` tentava `ContinuePausedAssignment` antes de `ContinueTravelAssignment`; 3) quando `ContinueTravelAssignment` falhava (404/trava MWO) e caía em `emRota()`, `emRota()` só aceitava `ASSIGNED`/`ACCEPTED` (ignorando `ONHOLD`); 4) `PauseTravelAssignment` sem validação pós-HTTP podia manter `ONROUTE`. Na tarefa `210459`, `JtTaskClockingSet` mostrou apenas `Work` (`ClockingSeq 53007`, `09:57:26Z → 10:03:54Z`) sem `Travel` clocking. |
| **`BUG-032`** (`CA-76`) | Faltava ícone/ação de cancelamento para OS e tarefa de trabalho | `OsMovelCard` restringia `Cancelar OS` a `if (criadaNoApp && osAtiva)`, escondendo a ação em OSs/rotas criadas no desktop IFS10 (`#36706`); `OsRotaCard` e `OsRotaEstacaoScreen` não possuíam botão de cancelar OS nem cancelar tarefa. Validado no IFS10 que `MaintEngApp.svc/CancelTaskCauseSet` e `TechPortalTaskExecution.svc/CancelAssignmentSet` retornam os 9 motivos válidos (`MOB`, `SNS`, `ENO`, `GED`, `SNR`, `FPG`, `ERRO_CAD`, `REPROG`, `EME`). |
| **`BUG-033`** (`CA-77`) | Lacre obrigatório em caixa com tampa de 60 cm (que não usa lacre) | Na tarefa `210459` (`RCHS-062-02` — *"R. CARLOS HENRIQUE SPLENGER próx. R. Jaraucu (110 mm/Tampa 60 cm)"*), `EquipmentObjectSet` retornou `MchType = VAL-ENT` e **0 filhos** (`[]`). Como `LacreGate` olhava apenas `VAL-*`, exigia foto de lacre em 6 das 11 caixas da OS `#36706` (todas `Tampa 60 cm`). |
| **`BUG-034`** (`CA-78`) | Foto aleatória travou a tela, apagou apontamentos, voltou à tela inicial e gerou falha de registro percebida | 5 fatores combinados: (1) `tirarFotoLacre` usava `ImagePicker` sem `suprimirProximoPip()`, disparando PiP/troca de foco; (2) `enfileirarFotosLacre` bloqueava a UI com `.timeout(45s)`; (3) `OsRotaEstacaoScreen._concluir` executava `Navigator.pop(context, true)` mesmo quando a conclusão falhava; (4) `scoreRascunhoOs` em `cofre_merge.dart` retornava `0` para OSs de rota, podendo sobrescrever rascunho preenchido ao retomar do segundo plano; (5) `_controllerPara` não ressincronizava controllers ao voltar da tela focada. *Nota forense:* apesar do erro de UI na `210459`, as 8 medições (`ST`, `%LEL`, `CADEA`, `ENCO`, `LIMP`, `MANOB`, `PLTAG`, `PROB`), a nota livre do lacre, a `InspectionNote`, as 9 mídias (`43123..43131`) e o estado `WORKDONE` acabaram gravados no IFS10. |

---

## 2. Matriz de Correções Aplicadas (`v3.10.6`)

| Bug / CA | Camadas modificadas | Solução técnica implementada |
| :--- | :--- | :--- |
| **`BUG-031` / `CA-75`** | `os_ifs_transport.dart`, `os_clock_repository.dart`, `os_movel_consulta_part.dart`, `os_rota_card_cancel_part.dart`, `os_rota_card_estacoes_part.dart`, `os_rota_estacao_screen.dart` | • Adicionado `'ONHOLD'` em `estadosAtivos`.<br>• `lerDadosExecucao` consulta `Objstate` e `WorkStart` para inferir viagem vs. serviço quando `estadoAntesPausa` estiver vazio.<br>• `emRota()` aceita `ONHOLD`/`PENDING`; `pausar` valida estado real pós-POST com fallback `JtExecutionInstance_Pending`; `retomar` de viagem nunca chama `ContinuePausedAssignment` nem `iniciar()`.<br>• Botões distinguem **`Retomar Viagem`** (azul) de **`Retomar Serviço`** (verde). |
| **`BUG-032` / `CA-76`** | `os_movel_models.dart`, `os_cancel_repository.dart`, `os_movel_service.dart`, `os_movel_dialogs.dart`, `os_movel_card.dart`, `os_rota_card.dart`, `os_rota_card_cancel_part.dart`, `os_rota_card_estacoes_part.dart`, `os_rota_estacao_screen.dart` | • Novo `OsCancelRepository` consulta motivos oficiais (`CancelTaskCauseSet` / `CancelAssignmentSet`, fallback `kMotivosCancelamentoOficiais`).<br>• Diálogo com seleção de motivo + justificativa opcional.<br>• Botão **`Cancelar OS`** liberado para qualquer OS ativa (mantendo `Editar Diretriz` restrita a `criadaNoApp`); botão **`Cancelar`** adicionado em cada tarefa da rota (card e tela focada), cancelando atribuição móvel + `JtTask` sem apagar histórico. |
| **`BUG-033` / `CA-77`** | `lacre_regras.dart`, `lacres_ifs_service.dart`, `lacre_gate.dart` | • `ehCaixaValvulaSemLacre` e `caixaValvulaExigeLacre` dispensam o gate quando a descrição/nome indica `Tampa 60 cm` / `60 cm` / `sem lacre` e não há lacre filho `*LCG` ativo no IFS10.<br>• Diálogo **`🔒 Trocou lacre?`** ganhou opção explícita **`Não possui lacre`**, concluindo com nota padronizada e sem exigir foto. |
| **`BUG-034` / `CA-78`** | `MainActivity.kt`, `modo_foco_bridge.dart`, `modo_foco_controller.dart`, `cofre_merge.dart`, `os_movel_screen.dart`, `os_rota_card.dart`, `os_rota_card_operacoes_part.dart`, `os_rota_estacao_screen.dart`, `troca_lacre_sheet.dart`, `bloco_falha_tarefa_painel.dart`, `os_movel_card_acoes_part.dart`, `os_offline_card.dart` | • `suprimirProximoPip()` nativo antes de abrir câmera/galeria em todos os pontos.<br>• `tirarFotoLacre` prioriza canal nativo `tirarFotoCameraNativa` (fallback `ImagePicker`).<br>• `enfileirarFotosLacre` dispara sync via `unawaited(...)` sem travar 45s.<br>• `scoreRascunhoOs` pontua campos de rota; `_restaurarRascunhosDoMapa` preserva rascunho de maior score; rascunho é salvo antes de abrir modais/câmera.<br>• `_enviarEConcluirEstacao` e `onConcluirTarefa` retornam `Future<bool>`: tela focada só fecha (`Navigator.pop`) se concluir com sucesso; `_sincronizarControllersComRascunho` mantém os campos em sincronia. |

---

## 3. Plano de Manutenção Preventiva e Saneamento

### 3.1. Ações Imediatas Pré-Compilação e Pós-Deploy
1. **Revisão e Compilação:** Após aprovação deste plano pelo gestor/responsável, executar `Executar-Compilar-Flutter.bat` para gerar o APK `v3.10.6` ofuscado (`--obfuscate`) e distribuir ao aparelho de campo.
2. **Saneamento pontual da OS `#36706` (opcional no IFS10):**
   - Tarefa `210459` (`RCHS-062-02`) já consta `WORKDONE` com as 8 medições, 9 mídias e nota de brita suja gravadas; apenas a nota livre automática `"Lacre de RCHS-062-02 conferido sem troca..."` foi gerada pela foto aleatória — pode ser mantida para rastreabilidade ou desconsiderada na triagem.

### 3.2. Manutenção Preventiva Contínua (Semanal / Mensal)
1. **Auditoria de apontamentos de viagem vs. serviço (`Minhas Metas` / `Painel Mestre`):**
   - Acompanhar semanalmente o índice de `Serviços sem viagem` e `Viagens/Serviços > 8h` em `JtTaskClockingSet`. Qualquer nova ocorrência de `ONHOLD → WORKSTARTED` indevido será detectada imediatamente pela ausência de `Travel` clocking após evento `ONHOLD` em `WorkOrderJournalTimelineSet`.
2. **Saneamento cadastral de caixas `Tampa 60 cm` no IFS10:**
   - Embora o app já trate por regex (`Tampa 60 cm`, `60 cm`, `sem lacre`) + verificação de filhos `*LCG`, recomenda-se padronizar no cadastro `EquipmentObject` do IFS10 o sufixo `(Tampa 60 cm)` nas caixas sem dispositivo de lacre, evitando falsos positivos futuros.
3. **Monitoramento da fila offline (`CofreDispositivo` + `SyncEngine`):**
   - Orientar o técnico a verificar o selo de pendências no topo antes de encerrar o turno; como fotos de lacre agora sobem em segundo plano sem bloquear a UI, eventuais falhas de rede permanecem visíveis na barra de sincronização com retry automático.
4. **Regressão automatizada obrigatória (`ARQ-02` / `ARQ-03` / `CA-75..CA-78`):**
   - Toda alteração futura em `os_clock_repository.dart`, `os_cancel_repository.dart`, `lacre_gate.dart` ou `os_rota_estacao_screen.dart` deve passar integralmente por `flutter analyze`, `flutter test -j 2` e `test/meta_auditoria_e_mutacao_test.dart` antes da compilação.

---

## 4. Roteiro de Homologação em Campo (`v3.10.6`)

1. **Teste 1 — Pausar em viagem e retomar (`CA-75`):** Em uma tarefa de rota `ACCEPTED`, bater **Em Rota**, depois **Pausar**. Confirmar que a tarefa continua visível na lista (`PAUSADO`) e exibe o botão **`Retomar Viagem`**. Tocar em **`Retomar Viagem`** e confirmar no app e no IFS10 (`JtExecutionInstance` / `Clocking`) que o status voltou para `ONROUTE` (sem iniciar serviço).
2. **Teste 2 — Cancelar tarefa e cancelar OS (`CA-76`):** Em uma tarefa de teste, tocar em **`Cancelar`**, escolher um motivo oficial (ex.: `REPROG`), informar justificativa e confirmar; validar no IFS10 que a tarefa foi cancelada sem apagar a OS. Em uma OS de teste criada no desktop IFS10, expandir e tocar em **`Cancelar OS`**, escolher motivo e confirmar.
3. **Teste 3 — Caixa tampa 60 cm sem lacre (`CA-77`):** Concluir uma tarefa de caixa com `"Tampa 60 cm"` (sem lacre filho no IFS10) e confirmar que **não** solicita foto de lacre. Em uma caixa comum (`VAL-*` sem `60 cm`), verificar que o diálogo exibe a opção **`Não possui lacre`** e conclui sem exigir foto.
4. **Teste 4 — Foto de lacre e resiliência em erro (`CA-78`):** Na caixa com lacre, escolher **`Não (foto do atual)`**, tirar a foto pela câmera e verificar que o app retorna à tarefa sem entrar em PiP e sem apagar medições ou falhas digitadas. Simular erro de conclusão (ex.: valor inválido) e validar que a tela permanece aberta com todos os apontamentos preservados.
