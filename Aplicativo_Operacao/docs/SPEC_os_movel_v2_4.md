# SPEC — Pontos Locais Editáveis, Sincronização de Horários Exatos no IFS10 e Redesign Visual Pro (v2.4.0)

Data: 24/11/2026 · Projeto: `C:\Projetos\Aplicativo_Operacao\Flutter`

---

## 1. Problema
1. **Batida de ponto imediata e irreversível no IFS10:** Na versão atual (`v2.3.0`), ao tocar nos botões de ponto (`1. Saída`, `2. Chegada`, `3. Início B.O.`, `4. Fim`), o aplicativo dispara imediatamente transições OData (`Travel`, `Arrived`, `StartWork`, `Complete`) no `JtExecutionInstanceSet` usando o relógio atual do servidor IFS. Se o técnico tocar por engano, esquecer de bater na hora exata ou precisar registrar os horários depois do atendimento (fluxo real de abertura prévia de OS `0800`), a aba **Lançamento** (`WorkOrderJournal`) e os *clockings* ficam travados com horários errados ou `"Viagem Iniciada"` pendurada.
2. **Falta de gravação dos horários reais confirmados nos campos oficiais da Tarefa e Execução:** As datas/horas editadas pelo técnico precisam alimentar diretamente os campos oficiais da Tarefa (`FixedStart`, `ActualStart`, `ActualFinish`, `PlannedStart`, `PlannedFinish` em `JtTaskSet`) e as ações com timestamp customizado do `MaintEngApp.svc` (`JtExecutionInstance_CustomTravel`, `JtExecutionInstance_CustomStartWork`, `JtExecutionInstance_CustomCompleteWork`).
3. **Limpeza segura da fila de testes de `FERNANDOA.ESTAGIO`:** O usuário solicitou apagar as OS vinculadas a `FERNANDOA.ESTAGIO` para realizar novos testes limpos. A auditoria no IFS10 (`MSPRD10`) revelou **176 OS** com `ReportedBy = 'FERNANDOA.ESTAGIO'`, sendo **173 solicitações reais de manutenção de estações/válvulas** (`CGR1-ERP`, `CGR2-ERS3`, `CGR3-JBS`, etc.) e **apenas 3 OS de teste vinculadas ao dispositivo móvel** (`ResourceSeq = 319` / `MobileWorkOrderSet`): **`38235`**, **`38221`** e **`37976`**.
4. **Evolução Visual e UX ("Field Ops Pro"):** O aplicativo precisa de um acabamento visual de alto nível, moderno, intuitivo e rápido para operação em campo sob sol/pressa, com troca direta de módulos em 1 toque, linha do tempo clara de horários editáveis, seletores visuais em chips e modal de revisão/confirmação de horários antes do envio definitivo ao IFS.

---

## 2. Objetivo
Dado uma OS aberta antecipadamente no IFS e enviada ao celular do técnico, permitir bater ou preencher os 4 pontos de horário de forma **100% local, editável e reversível** durante o atendimento, revisar/ajustar todos os horários antes da confirmação final e gravar os **timestamps exatos confirmados** no IFS10 (`JtTaskSet` + `CustomTravel`/`CustomStartWork`/`CustomCompleteWork` + `ErrDescrLo` + `WORKDONE`), entregando uma interface mobile premium ("Field Ops Pro") e limpando com segurança apenas as 3 OS de teste móvel de `FERNANDOA.ESTAGIO`.

---

## 3. Entradas e Saídas
- **Entradas:**
  - Toques em tempo real nos 4 pontos (`Saída`, `Chegada`, `Início B.O.`, `Fim`) **ou** preenchimento/edição manual via seletor de hora (`showTimePicker`) / painel rápido **"⚡ Preencher / Revisar Horários"**.
  - Dados de campo (`Data`, `0800`, `Acompanhamento`, `Relato`, `Fotos`), persistidos continuamente em `SharedPreferences` (`os_movel_rascunhos_<resourceId>`).
  - Confirmação explícita do usuário para cancelar/limpar apenas as 3 OS de teste móvel (`38235`, `38221`, `37976`).
- **Saídas:**
  - **No App (antes de confirmar):** Horários salvos apenas no rascunho local persistente, com edição livre, limpeza individual/total e zero chamadas prematuras às transições de estado do IFS.
  - **No IFS10 (ao confirmar e concluir OS):**
    - `PATCH` em `WorkTaskHandling.svc/JtTaskSet(TaskSeq=...)` (fallback `MaintEngApp.svc/JtTaskSet`) gravando `FixedStart`, `ActualStart`, `ActualFinish` (e `WorkTypeId: 'ACOMP'`, `WorkStageId`, `PriorityId: '2'`, `PlannedStart`, `PlannedFinish` quando Acompanhamento) em UTC ISO-8601 sem milissegundos (`YYYY-MM-DDTHH:mm:ssZ`).
    - Execução sequencial das ações com horário exato em `MaintEngApp.svc/JtExecutionInstanceSet(TaskSeq=...,ExecutionInstanceSeq=...)`:
      - `JtExecutionInstance_Accept`
      - `JtExecutionInstance_CustomTravel({"AssignmentStart": ...})`
      - `JtExecutionInstance_CustomStartWork({"WorkStart": ..., "AssignmentStart": ...})`
      - `JtExecutionInstance_CustomCompleteWork({"WorkFinish": ...})`
    - Gravação do `ErrDescrLo` formatado com 1 informação por linha (`\r\n` CRLF) + transição de tarefa e OS para `WORKDONE`.
  - **Fila de testes limpa no IFS10:** OS `38235`, `38221` e `37976` canceladas/removidas da fila móvel de `FERNANDOA.ESTAGIO` (`ResourceSeq = 319`), preservando intactas as 173 OS reais de produção.

---

## 4. Regras de Negócio

### 4.1. Preservação Integral das OS no IFS10
1. Conforme decisão explícita do usuário em 24/11/2026 (*"nao apaga nada nao so faz a melhoras que eu te pedi no app"*), **nenhuma OS será apagada ou cancelada via API no IFS10** nesta entrega.

### 4.2. Fluxo de Pontos Locais Editáveis (Zero Disparo Prematuro no IFS)
1. **Registro instantâneo local:** Ao tocar no botão de ação rápida (`1. Bater Saída`, `2. Bater Chegada`, `3. Iniciar B.O.`, `4. Bater Fim`) ou em **`Agora`** em qualquer ponto, o app grava `HH:mm` **apenas no rascunho local (`SharedPreferences`)** daquela OS — sem enviar `Travel`/`Arrived`/`StartWork`/`Complete` ao IFS naquele momento.
2. **Edição, correção e limpeza livres:** O técnico pode alterar qualquer horário quantas vezes precisar (toque no horário abre `showTimePicker`), marcar/desmarcar `"Não tem"`, ou limpar/redefinir um ponto batido por engano sem gerar lixo na aba `Lançamento` da OS.
3. **Sequenciamento guiado pelo rascunho local:** `proximoPontoSequencial` passa a calcular o próximo passo pendente (`saida` -> `chegada` -> `inicio_atend` -> `fim`) exclusivamente com base nos pontos preenchidos ou marcados como `"Não tem"` localmente enquanto a OS estiver ativa.
4. **Painel Rápido "⚡ Preencher / Revisar Horários":** Um botão dedicado abre um modal enxuto onde o técnico visualiza e edita de uma só vez a `Data`, `Hora da Chamada` (se `0800`) e os 4 pontos (`Saída`, `Chegada`, `Início B.O.`, `Fim`), com validação de coerência cronológica (ex.: aviso amigável caso `Fim < Início`, permitindo ajuste imediato ou virada de meia-noite).

### 4.3. Formatação OData IFS10 (Horário Local `MSPRD10`) e Gravação dos Horários Exatos
1. **Formatação ISO sem deslocamento indevido (`YYYY-MM-DDTHH:mm:00Z`):** No banco Oracle do `MSPRD10`, colunas `DATE` (`SENT_DATE`, `ACTUAL_START`, `ACTUAL_FINISH`, `FIXED_START`, `WORK_START`, `WORK_FINISH`) armazenam o horário civil local do site (`America/Campo_Grande`) e o provedor OData v4 serializa/recebe `Edm.DateTimeOffset` com sufixo literal `Z` sem conversão de fuso (ex.: `11:10` local = `2026-11-24T11:10:00Z`, conforme validado em `SentDate` da OS `38235` e em `Extensao_IFS2`). Caso um ponto posterior tenha horário menor que o anterior (atendimento que atravessou `00:00`, ex.: saída `23:40` e fim `00:25`), soma-se `+1 dia` automaticamente nos pontos após a virada de meia-noite.
2. **Mapeamento de Datas na Tarefa (`JtTaskSet`):**
   - **Se `0800` marcado:**
     - `FixedStart`: `Hora da Chamada` (se preenchida).
     - `ActualStart`: `Chegada no Local` (ou fallback `Início B.O.` / `Saída`).
     - `ActualFinish`: `Saída do Local / Fim`.
   - **Se `Acompanhamento` marcado:**
     - `WorkTypeId`: `'ACOMP'`, `WorkStageId`: `'S_DANO'` ou `'C_DANO'`, `PriorityId`: `'2'`.
     - `PlannedStart` e `ActualStart`: `Chegada no Local` (ou fallback `Início B.O.` / `Saída`).
     - `PlannedFinish` e `ActualFinish`: `Saída do Local / Fim`.
   - **Serviço Normal:**
     - `ActualStart`: `Início B.O.` (ou `Chegada` / `Saída`).
     - `ActualFinish`: `Saída do Local / Fim`.
3. **Mapeamento de Transições Exatas na Atribuição (`MaintEngApp.svc/JtExecutionInstanceSet`):**
   - Determina `isoSaida` (`saida` -> fallback `chegada` -> `inicio_atend` -> `fim`), `isoInicio` (`inicio_atend` -> fallback `chegada` -> `saida` -> `fim`) e `isoFim` (`fim` -> fallback `inicio_atend` -> `chegada`), garantindo `isoSaida <= isoInicio <= isoFim`.
   - Conforme o `Objstate` atual da atribuição no IFS:
     - Se `ASSIGNED`: executa `JtExecutionInstance_Accept` -> `JtExecutionInstance_CustomTravel(AssignmentStart: isoSaida)` -> `JtExecutionInstance_CustomStartWork(WorkStart: isoInicio, AssignmentStart: isoSaida)` -> `JtExecutionInstance_CustomCompleteWork(WorkFinish: isoFim)`.
     - Se `ACCEPTED`: executa `CustomTravel` -> `CustomStartWork` -> `CustomCompleteWork`.
     - Se `ONROUTE` ou `WAITINGATLOCATION`: executa `CustomStartWork` -> `CustomCompleteWork`.
     - Se `WORKSTARTED` ou `PENDINGCOMPLETION`: executa `CustomCompleteWork`.
     - Fallback resiliente: caso alguma etapa customizada seja recusada por estado intermediário específico, usa `CompleteWorkAssignmentWithoutSignOffReq` / `JtExecutionInstance_Complete` sem bloquear a conclusão.
4. **Gravação do `ErrDescrLo` e Conclusão (`WORKDONE`):**
   - Grava o `ErrDescrLo` com `\r\n` (1 informação por linha) e conclui a tarefa (`JtTask_WorkDone` / `JtTask_EndWork`) e a OS (`ActiveSeparate_WorkDone`).

### 4.4. Redesign Visual & UX ("Field Ops Pro" v2.4.0)
1. **Barra Superior de Troca Rápida de Módulos (1 toque):** Pílulas modernas logo abaixo da AppBar (`📍 Placas` | `📱 OS Móvel` | `📊 Medidas RDS`) com destaque luminoso no módulo ativo e persistência em `ultimo_modulo_ativo`.
2. **Cabeçalho Operacional e Cards de Alto Contraste:**
   - Painel compacto de resumo no topo de `Minhas OS` (contadores rápidos de `No Celular`, `Em Andamento` e `Concluídas` + barra de busca estilizada + botão de sincronização).
   - Cards com faixa lateral colorida por status, tipografia hierárquica limpa, chips de `OS #`, `Site/Local` e `Tipo`, além do selo **`🛡️ Horários salvos no aparelho · edite livremente antes de confirmar`**.
3. **Linha do Tempo Interativa de 4 Pontos + Seletores em Chips:**
   - Stepper visual conectado para os 4 pontos mostrando claramente se cada horário está `Pendente`, `Gravado Local (Editável)` ou `Não tem`, com toque direto para editar ou limpar.
   - Seletores em chips táteis para **`Local`** (`CGR`, `TLG`, `CRB`), **`Estágio`** (`🟢 Sem Dano`, `🔴 Com Dano`) e seletor visual com ícones para as **9 ocorrências oficiais do `0800`**.
4. **Modal Final de Confirmação de Horários & Prévia:** Antes de enviar ao IFS, exibe lado a lado/em blocos claros a **Linha do Tempo dos Horários que serão gravados no IFS** (com botão rápido `"Ajustar"` se o técnico notar algum erro de última hora) e a **Prévia exata do Relato (`ErrDescrLo`)**.

---

## 5. Casos de Aceite
| ID | Cenário / Entrada | Saída Esperada |
|---|---|---|
| CA-01 | Limpeza de OS de teste de `FERNANDOA.ESTAGIO` no IFS10 | Apenas as OS `38235`, `38221` e `37976` são canceladas/removidas da fila móvel (`0` ativas no celular); as 173 OS reais de produção permanecem intactas |
| CA-02 | Técnico toca em `Bater Saída` (`08:10`) e depois percebe que errou e altera para `08:00` ou limpa o ponto | Nenhuma chamada OData é disparada ao IFS durante a batida/edição; rascunho local persiste `08:00` em `SharedPreferences` |
| CA-03 | `converterDataHoraLocalParaIsoIfs('2026-11-24', '08:15')` (fuso `UTC-04:00`) | Retorna ISO UTC sem milissegundos (`'2026-11-24T12:15:00Z'` em `UTC-4`, respeitando `DateTime(...).toUtc()`) |
| CA-04 | Atendimento atravessa meia-noite (`Saída: 23:40`, `Chegada: 23:55`, `Início: 00:05`, `Fim: 00:35` na data base `2026-11-24`) | Pontos `00:05` e `00:35` recebem `+1 dia` automaticamente (`2026-11-25`), mantendo ordem cronológica válida `Saída <= Chegada <= Início <= Fim` |
| CA-05 | Geração do payload de datas de `JtTaskSet` para OS `0800` (`Chamada: 07:50`, `Chegada: 08:10`, `Fim: 08:45`) e `Acompanhamento` (`C_DANO`) | `FixedStart`, `ActualStart`, `ActualFinish` (e `WorkTypeId: 'ACOMP'`, `WorkStageId: 'C_DANO'`, `PriorityId: '2'`, `PlannedStart`, `PlannedFinish`) gerados em ISO UTC sem `.000Z` |
| CA-06 | Confirmação e finalização da OS em campo (`sincronizarHorariosEConcluirNoIFS`) | Valida campos obrigatórios -> exibe Modal de Confirmação com horários + prévia -> aplica `PATCH JtTaskSet`, `CustomTravel`, `CustomStartWork`, `CustomCompleteWork`, `ErrDescrLo` (`\r\n`) e `WORKDONE` |
| CA-07 | Troca de módulo pelas novas pílulas rápidas no topo (`Placas` / `OS Móvel` / `Medidas RDS`) | Alterna instantaneamente em 1 toque, salva `ultimo_modulo_ativo` e reabre no mesmo módulo ao reiniciar o app |
| CA-08 | Qualidade estática, suíte automatizada e build Release | `flutter analyze --no-pub lib test` sem erros, 100% dos testes passando em `flutter test` e APK `v2.4.0` gerado em `dist\MSGAS_Placas_Flutter.apk` |

---

## 6. Fora de Escopo
- Alteração, exclusão ou cancelamento de qualquer uma das 173 OS reais de manutenção de estações/válvulas em nome de `FERNANDOA.ESTAGIO`.
- Aprovação contábil/financeira final da OS (`FINISHED`), que permanece responsabilidade do supervisor pelo painel desktop no IFS.

---

## 7. Ambiente
- **SO:** Windows · **SDK Flutter:** `C:\Automacao\Ferramentas\flutter` · **Android SDK:** `C:\Automacao\Ferramentas\android-sdk`
- **JDK:** `C:\Program Files\Microsoft\jdk-17.0.21.102-hotspot`
- **Saída de Build:** `C:\Projetos\Aplicativo_Operacao\Flutter\dist\MSGAS_Placas_Flutter.apk` (`version: 2.4.0+5`)
