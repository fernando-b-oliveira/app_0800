# PLANO — Pontos Locais Editáveis, Sincronização de Horários Exatos no IFS10 e Redesign Visual Pro (v2.4.0)

Data: 24/11/2026 · Referência: [SPEC_os_movel_v2_4.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_os_movel_v2_4.md)

---

## 1. Arquitetura da Solução

```mermaid
flowchart TD
    A["Técnico abre OS no App (Minhas OS)"] --> B["Bate pontos em tempo real OU preenche/edita no Seletor de Hora"]
    B --> C["SharedPreferences (Rascunho Local Seguro - Zero chamada imediata ao IFS)"]
    C --> D["Edita / Limpa / Revisa horários livremente sem sujar aba Lançamento"]
    D --> E["Toca em 'Revisar Horários e Concluir OS'"]
    E --> F{"Validação Estrita (Campos + Horários + Outros)"}
    F -- "Pendências" --> G["Destaca campos faltantes + Modal explicativo"]
    F -- "100% Válido" --> H["Modal Final: Linha do Tempo dos Horários (com botão Ajustar) + Prévia ErrDescrLo"]
    H -- "Confirma Envio" --> I["OsMovelService.sincronizarHorariosEConcluirNoIFS"]
    I --> J["1. PATCH JtTaskSet (FixedStart, ActualStart, ActualFinish / ACOMP)"]
    J --> K["2. MaintEngApp: Accept -> CustomTravel -> CustomStartWork -> CustomCompleteWork"]
    K --> L["3. PATCH ErrDescrLo (CRLF 1 info/linha) + JtTask_WorkDone + ActiveSeparate_WorkDone"]
```

---

## 2. Etapa 0 — Limpeza Segura no IFS10 (Somente após Consentimento Explícito)
Usando a sessão autenticada no IFS10 (`MSPRD10`):
1. Cancelar a atribuição ativa da **OS `38235`** (`TaskSeq = 214264`, `ExecutionInstanceSeq = 1`) via `WorkAssignmentsHandling.svc/CancelWorkAssignmentWithoutSignOffReq` ou `MaintEngApp.svc/JtExecutionInstance_Cancel`.
2. Consultar causa válida de cancelamento (`PrepareWorkOrderHandling.svc/GetValidCancelCauses` / `GetUserCancelCause`) e cancelar as tarefas e as **3 OS de teste móvel (`38235`, `38221`, `37976`)** via `PrepareWorkOrderHandling.svc` (`CancelTask` / `ActiveSeparate_Cancel` / `ActiveSeparate_ActiveSeparateCancel` / `BulkCancelWo`).
3. Reconsultar `MobileWorkOrderSet?$filter=UserId eq 'FERNANDOA.ESTAGIO'` e `JtExecutionInstanceSet?$filter=ResourceSeq eq 319` comprovando **0 OS ativas** no celular de `FERNANDOA.ESTAGIO`, mantendo **100% intactas as 173 OS reais de produção**.

---

## 3. Arquivos que Serão Modificados / Criados

### Backup Prévio Obrigatório (`backup/`)
Antes de alterar qualquer arquivo `.dart` ou `pubspec.yaml`, salvar cópia em `backup/<arquivo>_2026-11-24_v2_4.<ext>`:
- `pubspec.yaml`
- `lib/main.dart`
- `lib/features/os_movel/domain/formatar_falha_campo.dart`
- `lib/features/os_movel/data/os_movel_service.dart`
- `lib/features/os_movel/presentation/os_movel_screen.dart`
- `lib/features/os_movel/presentation/os_movel_card.dart`
- `lib/features/os_movel/presentation/abrir_os_form.dart`
- `test/os_movel_test.dart`

### Camada de Domínio (`lib/features/os_movel/domain/formatar_falha_campo.dart`)
- Atualizar `proximoPontoSequencial(...)` para operar sobre os horários locais (`pontos` e `pontosNaoTem`) enquanto a OS não estiver finalizada/cancelada, permitindo bater, editar ou limpar qualquer um dos 4 pontos livremente mesmo que a OS tenha vindo com estado intermediário.
- Criar `converterDataHoraLocalParaIsoIfs(String dataYmd, String horaHm, {int diasExtras = 0})` convertendo `DateTime` local para UTC ISO-8601 sem milissegundos (`YYYY-MM-DDTHH:mm:ssZ`).
- Criar `resolverSequenciaCronologicaIso({required String dataYmd, String? horaChamada, String? saida, String? chegada, String? inicioAtend, String? fim})` que resolve automaticamente virada de meia-noite (`+1 dia` se o horário seguinte for menor que o anterior) e garante `AssignmentStart <= WorkStart <= WorkFinish` para o IFS10 não rejeitar intervalos negativos.
- Criar `montarPatchDatasTarefa(...)` gerando o payload exato de `JtTaskSet` (`FixedStart`, `ActualStart`, `ActualFinish`, e campos `ACOMP` / `WorkStageId` / `PriorityId` / `PlannedStart` / `PlannedFinish`) idêntico ao padrão da `Extensao_IFS2`.

### Camada de Dados (`lib/features/os_movel/data/os_movel_service.dart`)
- Adicionar `aplicarPatchDatasTarefaNoIFS(int taskSeq, Map<String, dynamic> patchData)` com cascata `WorkTaskHandling.svc/JtTaskSet` -> `MaintEngApp.svc/JtTaskSet` -> `PrepareWorkOrderHandling.svc/JtTaskSet` e fallback resiliente por blocos (classificação / planejado / realizado), espelhando `Extensao_IFS2/modulos/os/comum/ifs_api.js`.
- Adicionar `sincronizarHorariosEConcluirNoIFS(...)` recebendo um callback `aoProgresso(String etapa)` para feedback visual passo a passo:
  1. Aplica `PATCH` das datas reais na tarefa (`JtTaskSet`);
  2. Sincroniza os timestamps exatos na `JtExecutionInstanceSet` usando `MaintEngApp.svc`:
     - `JtExecutionInstance_Accept` (quando `ASSIGNED`)
     - `JtExecutionInstance_CustomTravel({"AssignmentStart": isoSaida})`
     - `JtExecutionInstance_CustomStartWork({"WorkStart": isoInicio, "AssignmentStart": isoSaida})`
     - `JtExecutionInstance_CustomCompleteWork({"WorkFinish": isoFim})`
     (com fallback seguro para `CompleteWorkAssignmentWithoutSignOffReq` / `JtExecutionInstance_Complete`);
  3. Atualiza `ErrDescrLo` (`\r\n` CRLF, 1 item por linha);
  4. Conclui tarefa (`JtTask_WorkDone` / `JtTask_EndWork`) e OS (`ActiveSeparate_WorkDone`).
- Atualizar `salvarRascunhoParcialNoIFS(...)` para também gravar opcionalmente o `PATCH` parcial de datas na `JtTaskSet` além do `ErrDescrLo`, sem transicionar estados da atribuição.

### Camada de Apresentação — Redesign Visual "Field Ops Pro"
1. **[lib/main.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/main.dart):**
   - Header gradiente azul-marinho profundo (`#061126` -> `#0F2547`) com badge de conexão IFS animado e nova **Barra de Módulos Rápida em Pílulas** (`📍 Placas` | `📱 OS Móvel` | `📊 Medidas RDS`) logo abaixo da AppBar para alternância em 1 toque (além do menu, mantendo persistência em `ultimo_modulo_ativo`).
2. **[lib/features/os_movel/presentation/os_movel_screen.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_screen.dart):**
   - Dashboard compacto de KPIs no topo (`No Celular`, `Rascunhos Ativos`, `Concluídas`), pílulas de filtro modernas, barra de busca com botão limpar e feedback passo a passo em modal elegante durante a sincronização final no IFS.
3. **[lib/features/os_movel/presentation/os_movel_card.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/os_movel_card.dart):**
   - **Batida de Ponto 100% Local & Reversível:** tocar no botão principal de ponto ou nos cards dos 4 pontos grava/edita instantaneamente no rascunho local com feedback tátil (`HapticFeedback.lightImpact()`) + SnackBar discreto `"Horário salvo no rascunho (editável até confirmar)"`.
   - **Selo de Segurança:** banner sutil `"🛡️ Pontos editáveis: bata na hora ou ajuste depois. Só grava no IFS ao confirmar."`
   - **Linha do Tempo Visual dos 4 Pontos + Botão `"⚡ Preencher / Revisar Todos"`:** permite bater em 1 toque, abrir o relógio para ajustar, limpar (`✕`) um ponto batido errado ou editar os 4 horários juntos em um sheet dedicado.
   - **Chips Visuais Modernos:** seletores táteis para `Local` (`CGR`, `TLG`, `CRB`), `Estágio` (`🟢 Sem Dano`, `🔴 Com Dano`) e seletor com ícones para as **9 ocorrências oficiais do `0800`** (mantendo alerta obrigatório de relato para `Outros`).
   - **Modal Final de Confirmação (`Revisar Horários e Concluir OS`):** exibe os horários exatos que irão para o IFS (com botão `"Editar Horários"` ali mesmo) + prévia formatada do `ErrDescrLo` antes do envio definitivo.
4. **[lib/features/os_movel/presentation/abrir_os_form.dart](file:///C:/Projetos/Aplicativo_Operacao/Flutter/lib/features/os_movel/presentation/abrir_os_form.dart):**
   - Refino visual alinhado ao tema "Field Ops Pro" (cards translúcidos, preview de diretriz com contador visual de 60 caracteres e destaque da criação antecipada com envio direto ao celular).
5. **[pubspec.yaml](file:///C:/Projetos/Aplicativo_Operacao/Flutter/pubspec.yaml) & [CHANGELOG.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/CHANGELOG.md):**
   - Atualizar versão para `2.4.0+5` (zero dependências externas extras necessárias — 100% Flutter nativo para máxima performance e zero conflito de build).

---

## 4. Estratégia de Testes e Validação
- Expandir `test/os_movel_test.dart` cobrindo:
  1. `converterDataHoraLocalParaIsoIfs` (formato UTC sem milissegundos `Z`);
  2. `resolverSequenciaCronologicaIso` (ordem normal, pontos `"Não tem"` / vazios e virada de meia-noite `23:40 -> 00:25`);
  3. `montarPatchDatasTarefa` para `0800`, `Acompanhamento` (`ACOMP` + `S_DANO`/`C_DANO`) e `Serviço Normal`;
  4. `proximoPontoSequencial` guiado por rascunho local (permitindo limpar e rebater ponto mesmo se `objstate` for `ONROUTE` ou `WAITINGATLOCATION`).
- Executar `flutter analyze --no-pub lib test` (meta: 0 erros) e `flutter test` (meta: 100% passando).
- Compilar APK Release com `JDK 17.0.21.102-hotspot` e publicar em `dist\MSGAS_Placas_Flutter.apk`.

---

## 5. Riscos e Mitigações
| Risco | Impacto | Mitigação |
|---|---|---|
| Apagar por engano OS reais abertas por `FERNANDOA.ESTAGIO` | Crítico | Filtrar estritamente pelas 3 OS da fila móvel (`38235`, `38221`, `37976`) e exigir confirmação explícita antes do cancelamento |
| IFS10 rejeitar `CustomStartWork` se `WorkStart < AssignmentStart` | Médio | `resolverSequenciaCronologicaIso` normaliza virada de meia-noite e garante `AssignmentStart <= WorkStart <= WorkFinish`, além de validar no UI caso o técnico digite ordem invertida acidental |
| Atribuição já estar em estado intermediário (`WAITINGATLOCATION` / `WORKSTARTED`) | Baixo | `sincronizarHorariosEConcluirNoIFS` consulta o `Objstate` fresco antes de disparar apenas as transições restantes até `CustomCompleteWork`, com fallback para `CompleteWorkAssignmentWithoutSignOffReq` |
