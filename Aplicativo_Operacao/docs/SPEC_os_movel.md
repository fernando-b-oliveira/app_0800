# SPEC — Módulo `os_movel` no Aplicativo Flutter (`app_ifs_flutter`)

Data: 23/11/2026 · Status: **Aguardando Aprovação do Plano (Fase 2)**

---

## 1. Problema
- Hoje o aplicativo Flutter (`C:\Projetos\Aplicativo_Operacao\Flutter`) possui apenas o módulo **Placas**.
- O usuário precisa incorporar todo o módulo **OS Dispositivo Móvel (`os_movel`)** validado na extensão dentro do aplicativo Flutter, mantendo **Placas** separado e selecionável por um **menu/seletor no topo do aplicativo (AppBar)**, e gerar o APK compilado.

---

## 2. Objetivo
Adicionar um seletor de módulos na AppBar do aplicativo Flutter (`📍 Placas` | `📱 OS Dispositivo Móvel`) mantendo o módulo de Placas isolado, e implementar nativamente em Dart o módulo completo **OS Dispositivo Móvel** conectado às APIs reais do IFS10 já validadas (`IfsClient` com cookies + `X-XSRF-TOKEN` + `If-Match`), compilando o APK atualizado em `dist/`.

---

## 3. Funcionalidades do Módulo `os_movel` no App Flutter
1. **Identificação do Técnico Logado:** `TechPortalTaskExecution.svc/GetUserDefaults()` + `MaintEngApp.svc/MaintPersonEmployeeSet`.
2. **Fila Móvel sem Duplicidade:** `TransferredTasksWorkAssignmentsHandling.svc/MobileWorkOrderSet` + `WorkAssignmentsHandling.svc/JtExecutionInstanceSet` (sem `Objstate ne`, agrupado por `WoNo` priorizando atribuição ativa).
3. **Abas:** `📱 Celular` (ativas até `WORKDONE`), `📋 Todas`, `✅ Fim`.
4. **Cards Minimizados + Setas `▲`/`▼`:** ordenação persistida por técnico em `SharedPreferences`.
5. **Botão Único Sequencial dos 4 Pontos + Editar/Excluir Horário:**
   - `1/4 Saí da MSGÁS` (`Accept` + `Travel` → `ONROUTE`)
   - `2/4 Cheguei no Local` (`Arrived` → `WAITINGATLOCATION`)
   - `3/4 Entendi o B.O.` (`StartWork` → `WORKSTARTED`)
   - `4/4 Saí do Local (Fim Atend.)` (registra horário e mantém na aba Celular)
   - Cada ponto batido permite editar (`HH:mm`) ou excluir.
6. **Formulário `0800` / `Acompanhamento`, Técnico Editável e `Não tem`:**
   - Todos os campos com checkbox `Não tem` + texto padrão gravado em `ErrDescrLo`.
7. **Fotos (Câmera / Galeria) na OS e na Tarefa:**
   - `image_picker` (`ImageSource.camera` / `ImageSource.gallery`) enviando via `POST MediaPanel.svc/CreateAndConnectMedia` + `PATCH MediaPanel.svc/MediaItemSet(ItemId=...)/MediaObject` (validado no IFS10).
8. **Tarefas da OS Minimizada (`ExpansionTile`) & Apontar Falha:**
   - Lista tarefas (`JtTaskSet`), anexa foto na tarefa, e oferece **`Abrir OS de Falha`** (`PrepareWorkOrderHandling.svc/ActiveSeparateSet` + vínculo de mídia) ou **`Só Sinalizar p/ Análise`** (`PATCH JtTaskSet/Remark`).
9. **Finalização Real (`WORKDONE`):**
   - Botão **`Finalizar OS (Serviço Concluído)`** grava `ErrDescrLo`, conclui atribuição, transiciona tarefas (`JtTask_StartWork` → `JtTask_WorkDone`) e OS (`ActiveSeparate_StartOrder` → `ActiveSeparate_WorkDone`).
