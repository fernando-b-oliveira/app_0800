# HANDOFF — App de Campo Flutter v3.8.0 → v3.9.0 (Troca de Lacre, Ponto MWO, Notas Livres, Posse)

> Para o Antigravity (e qualquer IA) continuar sem se perder. Sessão Claude de 04/12/2026.
> Pasta: `C:\Projetos\Aplicativo_Operacao\Flutter\` · Docs vivos: `SPEC.md` (CA-65..71), `PLANO.md`, `TAREFAS.md` (T8.x/T9.x), `CHANGELOG.md`.

---

## 0. Estado atual (leia primeiro)

| Item | Estado |
|---|---|
| Código | v**3.9.0+42** no `pubspec.yaml` — `flutter analyze` limpo, **224/224 testes OK** |
| Último APK **compilado** | **3.8.4+41** (`dist\MSGAS_Servico_de_Campo.apk` e `releases\v3.8.4+41`) |
| APK 3.9.0+42 | **NÃO compilado** — o build foi interrompido (sessão caiu). Rodar: `Executar-Compilar-Flutter.bat --nopause` |
| Git | **Nada commitado** desde `08132f5` (v3.6.0). Tudo abaixo está no working tree |
| Teste em campo pendente | OS **38475** / tarefa **214917** (RQJ-002) pronta para o Fernando refazer pelo celular |

---

## 1. Linha do tempo (o caminho que tomamos e por quê)

| Versão | O que foi | Por que mudou |
|---|---|---|
| 3.8.0+37 | Troca de lacre em campo (CA-65..69): botão **Trocar lacre**, gate **"Trocou lacre?"** na conclusão de caixa de válvula, fila offline `trocaLacre` | Pedido original (SDD aprovado) |
| 3.8.1+38 | Lacre também no **cartão da rota** (antes só Tela Focada) + chave **"Ponto automático no bolso"** no topo do Abrir OS | Fernando não achou o botão no cartão da rota; pediu o liga/desliga visível |
| 3.8.2+39 | Hotfix: **ORA-20110** no ponto (rotas MWO) e **ORA-20111** na baixa | Teste ao vivo falhou: atribuição baixada p/ móvel trava Travel/StartWork comuns; linha da requisição sem `TaskSeq` |
| 3.8.3+40 | Conclusão sempre via `CustomCompleteWork`; checklist do lacre relê o estado | 2º teste em campo: concluir ainda dava ORA-20110; checklist parava em "na fila" (**nunca foi compilado**) |
| 3.8.4+41 | Lacre **também nas Notas Livres da OS** + na nota da tarefa **por último**; fotos do lacre na tarefa **por último** | Fernando viu o lacre misturado com falhas na Triagem da extensão. Decisão final dele: **registrar nos dois lugares**, falhas primeiro, lacre no fim |
| 3.9.0+42 | **Posse do lacre** (CA-71): lacre de outro técnico → pergunta e transfere | Pedido: "se o lacre estiver com o GILMAR, pergunta e passa pra posse do FERNANDO, e registra em Notas Livres" |

> ⚠️ Idas e vindas na 3.8.4: primeiro tirei o lacre da nota da tarefa (só Notas Livres); o Fernando corrigiu: **tem que ficar na tarefa também**, só que **por último** (falhas e fotos de falha primeiro). O código final reflete isso.

---

## 2. Regras de negócio homologadas (valem agora)

1. **Onde aparece**: caixa de válvula (`MchType VAL-*`, ou descrição com "caixa"+"válvula") → conclusão **obrigatória** responder "Trocou lacre?". Demais OS: botão opcional.
2. **Sim** → tela: equipamento (⭐ quem tem lacre), lacre que saiu, 2 fotos (antigo/novo), tipo (1/2, 3/4, Âncora), número (1–8 dígitos).
   **Não** → foto do lacre atual + registro de conferência.
3. **Códigos** (iguais à extensão `lacres.js`): 1/2 `0413759264059LCG` · 3/4 `0413759264311LCG` · Âncora `0400860265000LCG` (lote "1").
4. **Local de baixa**: 1/2 e 3/4 → **RAFAEL** (fixo); Âncora → local do próprio técnico.
5. **Registro** (v3.8.4):
   - **Notas Livres da OS**: título `Lacre <nº>` (≤20), texto *"O lacre <antigo> constava em <válvula> (<equip>) e foi trocado pelo <cód>-<novo> (<tipo>). [O lacre estava na posse de X e foi transferido para Y.] Tarefa N. Técnico T em dd/mm/aaaa hh:mm (App de Campo)."* Próxima página livre; mesmo texto não duplica. Conferência sem troca → título `Lacre conferido`.
   - **Nota da tarefa (`InspectionNote`)**: falhas primeiro, linha `LACRE TROCA <equip> RET <antigo|SEM> INST <novo> (<tipo>)[ POSSE X->Y]` **no fim** (gravada na conclusão).
   - **Fotos do lacre**: guardadas no aparelho e enviadas à **tarefa só na conclusão**, depois das fotos de falha.
6. **Posse** (v3.9.0): ao confirmar o número, lê com quem está; se for de outro local → "Este lacre está na posse de X. Tirar da posse de X e passar para você?". Sim → etapa **Transferir** antes da baixa. Não → não deixa seguir com esse número. Sem sinal / sem permissão de leitura → não pergunta.
7. **Etapas** (ordem fixa, cada uma relê o IFS antes/depois — R5, nada de "204 falso"): `nota` → `transferir` → `baixa` → `instalar` → `descartar`.
   - **403** → etapa e seguintes = **"Aguardando escritório"** (não vai pra DLQ).
   - **ORA-xxxxx** → erro visível da etapa (não fica re-tentando).
   - **Sem rede** → `IfsError` offline, a fila re-tenta; etapa já confirmada é salva na hora (`aoAvancar`).
8. **Nada é apagado** no IFS pela troca (R6).

---

## 3. APIs IFS10 descobertas/validadas AO VIVO

Base: `https://erp.exemplo.com.br:48080/main/ifsapplications/projection/v1/` (mesmo servidor no Wi-Fi e no 4G — "projeção" = só o nome do endpoint).

| Uso | Chamada | Perfil técnico (FERNANDO) |
|---|---|---|
| Ponto Em Rota | `MaintEngApp.svc/…JtExecutionInstance_CustomTravel {AssignmentStart}` | ✅ |
| Chegou | `…JtExecutionInstance_Arrived` | ✅ |
| Iniciar | `…CustomStartWork {WorkStart, AssignmentStart}` | ✅ |
| Concluir | `…CustomCompleteWork {WorkFinish}` → tarefa WORKDONE | ✅ |
| Pausar/Continuar | `PauseStartedAssignment`/`ContinuePausedAssignment` | ⚠️ 204 **sem efeito** (não resolvido) |
| Travel/StartWork/Complete comuns em atribuição baixada p/ móvel | `WorkTaskHandling…` | ❌ ORA-20110 NOSTATUSCHGALLOWSTATUSLOCKED (por isso Custom primeiro, comum vira fallback) |
| Notas Livres | **`WorkOrderNotesHandling.svc/ActiveSeparateSet(WoNo=N)/WorkOrderNotesArray`** POST `{WoNo,PageNo,Title,Note}` | ✅ 201 |
| Notas Livres (caminho da extensão) | `PrepareWorkOrderHandling…/WorkOrderNotesArray` | ❌ 403 |
| Nota da tarefa | `ModifyInspectionNote` / PATCH `MaintEngApp JtTaskSet.InspectionNote` | ✅ |
| Requisição + linha | `MaintenanceMaterialRequisitionHandling` (linha **precisa de `TaskSeq`**) | ✅ |
| Baixar Manualmente | `ManualIssueAssistantHandling.svc/ManualIssueVirtualSet` | ❌ **403** |
| Instalar / Fora de operação | `ReportInWorkOrderHandling.svc/SetOk` · `EquipmentObjectNavigatorHandling.svc/SetOutofOperationSerial` | ⚠️ não testado no técnico |
| Posse do lacre | `PartSerialHandling.svc/PartSerialCatalogSet(PartNo,SerialNo).LatestTransaction` = "Recebido no local X" | ✅ leitura (login escritório); técnico a confirmar |
| Saldo por local | `InventoryPartInStockHandling.svc/InventoryPartInStockSet` (lacre = **quantidade por local**, sem serial no estoque) | ✅ |
| Transferir posse | `MoveInventoryPart.svc/InventoryPartInStockSet(<chave origem>)/NewPartLocArray` (mesma do `LACRE_TRANSFERIR` da extensão) | chave validada (GET 200); **POST real ainda não feito pelo app** |

**Liberações a pedir para o perfil técnico** (doc pronto: `docs\PERMISSOES_LACRE_TECNICO.html`): 1) ManualIssueAssistantHandling · 2) emissão do local RAFAEL · 3) SetOk · 4) SetOutofOperationSerial · 4b) MoveInventoryPart · 4c) PartSerialHandling (leitura). Sem elas o app funciona e deixa as etapas em "Aguardando escritório".

**Escritório (só login FERNANDOA)**: criar OS `PrepareWorkOrderHandling.svc/ActiveSeparateSet`; criar tarefa `WorkTaskHandling.svc/JtTaskSet` (**exige `OrganizationSite`/`OrganizationId`/`Company`/`WorkTypeId`**), PATCH conexão `EquipmentObject` + rowkey RQJ-002 `5BD60BDE0639A13BE050640A0E647B67`, `JtTask_Release`, `TransferToMobileWithTaskSeq {ResourceSeq:300, Sign:'FERNANDO'}`. Fechar: tarefa `JtTask_Report`→`JtTask_Finish`, depois OS `ActiveSeparate_Report`→`ActiveSeparate_Finish`. Cancelar OS exige tarefas canceladas; tarefa com custo **não cancela** (ORA CANCELTASKWITHCOSTS).

---

## 4. Arquivos (tudo no working tree)

**Novos — `lib/features/lacres/`**
- `domain/lacre_regras.dart` — tipos/códigos, `localEstoqueLacre`, `ehCaixaValvula`, `validarNumeroLacre`, linhas da nota da tarefa, textos de Notas Livres (`textoNotaLivreTroca/Conferido`, `tituloNotaLivre*`), `posseDoLacre`, `precisaTransferirPosse`, `mesclarLinhasLacreNaNota`.
- `domain/troca_lacre.dart` — `TrocaLacre` (campos `equipamentoNome`, `posseAnterior`), `EtapaLacre {nota, transferir, baixa, instalar, descartar}`, status por etapa, JSON retrocompatível (troca antiga sem posse = transferir já ok).
- `data/lacres_ifs_service.dart` — leituras, `gravarNotaLivre`, `registrarConferenciaNotaLivre`, `posseDoLacreNovo`, `executar()` com as etapas.
- `data/trocas_lacre_store.dart` — SharedPreferences: trocas (`lacres_trocas_v1`), conferências (`lacres_gate_v1`), **fotos pendentes** (`lacres_fotos_pendentes_v1`).
- `presentation/troca_lacre_sheet.dart` — tela da troca, diálogo de posse, `tirarFotoLacre` (guarda), `enfileirarFotosLacre` (na conclusão).
- `presentation/lacre_gate.dart` — "Trocou lacre?"; ao liberar, enfileira as fotos do lacre por último; "Não" enfileira nota livre de conferência.

**Alterados**
- `lib/core/sync/sync_job.dart` — `SyncJobTipo.trocaLacre` (prio 35). Fotos 40, concluir estação 50.
- `lib/app/app_sync_runner.dart` — executa `trocaLacre` (troca **ou** `payload.conferencia`).
- `lib/features/os_movel/data/os_clock_repository.dart` — ponto: Custom* primeiro, comum como fallback; conclusão sempre tenta `CustomCompleteWork`.
- `lib/features/os_movel/presentation/os_rota_card.dart` e `os_rota_estacao_screen.dart` — botão Trocar lacre, gate na conclusão, lacre no fim da nota.
- `lib/features/os_movel/presentation/abrir_os_form.dart` — chave "Ponto automático no bolso" no topo.
- Testes: `test/lacres_v3_8_test.dart` (novo, ~40 casos), `campo_pro_v3_5_test.dart` (CA-46), `campo_hotfix_v3_5_1_test.dart` (CA-55).
- Docs: `SPEC.md` (CA-65..71), `PLANO.md`, `TAREFAS.md`, `CHANGELOG.md`, `docs/PERMISSOES_LACRE_TECNICO.html`.

---

## 5. Dados de teste no IFS (produção) — situação em 04/12

| Item | Estado |
|---|---|
| OS 38475 / tarefa 214917 (RQJ-002, FERNANDO, no celular) | **Pronta para reteste** |
| RQJ-002 | só `0400860265000LCG-99990001` Em Operação (o 99990002 foi para Fora de Operação) |
| Lacres 99990003 e 99990004 | estoque FERNANDO (InInventory) — usar no reteste |
| Requisições 4066/4067 | Fechadas |
| OS 38473 | Finalizada (tarefas 214914/214915 FINISHED; nota de lacre da 214915 e nota livre de teste apagadas) |
| OS 38472 / tarefa 214913 | ⚠️ **ainda RELEASED** — não cancela (custo) nem finaliza (nunca iniciada). Precisa ação manual do escritório |
| Medições RDS de teste na RQJ-002 | 2 lotes ficaram (não removidos) |

Regras de segurança combinadas: senhas só o Fernando digita; lacres de teste na faixa 9999xxxx; não mexer em dados reais (ex.: OS 36936 só leitura); limpeza em produção só com confirmação; handoff antigo (OS 38462 / placa CGR-PRO-0481) só com confirmação.

---

## 6. Pendências (ordem sugerida)

1. **Compilar 3.9.0+42** e mandar ao Fernando (gate de testes roda dentro do .bat; G7 exige versionCode crescente).
2. Fernando refaz o teste no celular (OS 38475, sair 99990001, entrar Âncora 99990004) — conferir: Notas Livres, nota da tarefa (falhas → lacre), ordem das fotos, etapas.
3. Pedido de liberações (doc HTML) → depois validar baixa/SetOk/SetOutofOperation/Move **no perfil técnico**.
4. Primeiro uso real da transferência de posse (POST `NewPartLocArray`) — conferir saldo antes/depois.
5. Escritório resolver OS 38472; limpar lacres 9999xxxx e medições de teste quando o teste acabar.
6. Pausar/Continuar (204 sem efeito) — investigar.
7. **Commit** de tudo (nada commitado desde v3.6.0).
