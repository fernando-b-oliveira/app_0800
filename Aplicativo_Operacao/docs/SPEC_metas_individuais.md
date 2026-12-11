# SPEC — Módulo "Minhas Metas" (Metas Individuais do Técnico)

## 1. Problema
Atualmente o técnico de campo não possui visibilidade no aplicativo móvel sobre o seu desempenho nas metas de apontamento (**Metas2026_MSGAS**). O módulo `Metas do Ano` existe apenas na extensão desktop para gestão, com múltiplos filtros (site, setor, técnico) e visual pouco adaptado a telas de celular.

## 2. Objetivo
Dado o usuário técnico autenticado no IFS10 (`EmployeeId` / `resourceId`), exibir no aplicativo Flutter exclusivamente as suas próprias metas de apontamento de OSs (viagens e serviços), filtráveis apenas por **ano** e **período/data**, com painel visual mobile-first e cache offline.

## 3. Entradas e Saídas
- **Entrada (IFS10 OData — somente leitura):**
  - `WorkTaskClockingsHandling.svc/JtTaskClockingSet`
  - `$select=ClockingSeq,TaskSeq,ClockingType,ClockingCategory,EmployeeId,StartTime,StopTime,WorkHours,Site,TaskDescription,OrganizationId`
  - `$expand=TaskSeqRef($select=WorkTypeId)`
  - `$filter=EmployeeId eq '<EMPLOYEE_ID>' and StartTime ge <ANO>-01-01T00:00:00Z and StartTime lt <ANO+1>-01-01T00:00:00Z and ClockingType eq IfsApp.WorkTaskClockingsHandling.JtTaskClockingType'ClockedOut'`
  - Validação ao vivo confirmada para o perfil `MSG_TEC_AURENA` (`FERNANDO`): **HTTP 200 OK** com `$expand`.
- **Fallback:** Caso `OrganizationId` não venha ou falhe, filtrar localmente; caso `$expand` falhe, consultar sem `$expand`.
- **Cache Local (`CofreDispositivoService` / arquivo local por usuário+ano):** Armazena o último snapshot para leitura offline com selo de atualização (`dd/MM HH:mm`).
- **Saída (UI Flutter):** Dashboard visual individual **Minhas Metas** (somente os dados do próprio técnico logado, sem exibir dados de outros técnicos).

## 4. Regras de Negócio (Paridade exata com `Extensao_IFS2_Distribuicao/modulos/metas/comum/regras.js`)
1. **Escopo de Usuário (Segurança/Privacidade):** Filtrar estritamente pelo `EmployeeId` do técnico logado (`tecnico.resourceId` / `GetUserDefaults.EmployeeId`). Não permitir trocar ou visualizar metas de outros técnicos.
2. **Organizações válidas (`kOrgsMeta`):** `['MCGR', 'OCGR', 'TLG']`.
3. **Atividades "In Loco" (`kRegexSemViagem`):** Descrições contendo (case-insensitive): `Caf`, `sobreavi`, `Patru`, `Calibrar esta`, `Sipat`, `Calibrar torr`, `Preparar esta`, `Consolida`, `Palestra`, `EQS`, `recarga de tanque`, `Treinamento`, `test`, `oficina` não exigem viagem.
4. **Lista de exceção (`kTarefasExcecaoMeta`):** Tarefas conhecidas que bugaram no IFS10 (mesma lista de `TAREFAS_EXCECAO` do módulo de metas) contam sempre como válidas.
5. **Classificação por apontamento:**
   - `foraDoTempo`: `!excecao && ((ehViagem && !(horas <= 8) && !inLoco) || (ehServico && !(horas <= 8)))` → motivo `"Viagem longa"` ou `"Serviço longo"`.
   - `semViagem`: `!excecao && ehServico && !tarefasComViagem.contains(taskSeq) && !inLoco` → motivo `"Serviço sem viagem"`.
   - `valido`: `(ehViagem || ehServico) && !foraDoTempo && !semViagem`.
6. **Fórmula do Alcance da Meta:**
   - `pctMeta = viagensOk / (viagensOk + viagensErro + servicosErro) * 100`
   - `pctViagens = viagensOk / (viagensOk + viagensErro) * 100`
   - `pctServicos = servicosOk / (servicosOk + servicosErro) * 100`
7. **Faixas de Meta:**
   - `>= 80%`: **Acima da meta** (`#16A34A` / verde forte)
   - `>= 75%`: **Meta alcançada** (`#22C55E` / verde)
   - `>= 70%`: **Meta mínima** (`#F59E0B` / âmbar)
   - `< 70%`: **Abaixo da mínima** (`#EF4444` / vermelho)

## 5. Casos de Aceite
| ID | Cenário | Saída Esperada |
|---|---|---|
| **CA-M01** | Consulta IFS10 filtrada por técnico | URL contém `EmployeeId eq '<USER>'`, `ClockedOut`, e intervalo do ano selecionado; registros de outro `EmployeeId` são descartados |
| **CA-M02** | Cálculo paritário de Viagem OK, Serviço sem Viagem e > 8h | Aplica `SEM_VIAGEM`, `TAREFAS_EXCECAO`, `ORGS_META` e calcula `pctMeta`, `pctViagens`, `pctServicos` com exatidão |
| **CA-M03** | Filtros simplificados no celular | Exibe apenas **Ano** + **Período** (Ano inteiro, Mês atual, Trimestre, Personalizado De/Até), sem dropdown de técnico/site/setor |
| **CA-M04** | Cache offline e isolamento por usuário | Ao ficar offline exibe último cache do próprio usuário; ao trocar usuário não vaza cache do técnico anterior |
| **CA-M05** | Layout mobile sem overflow | Renderiza Gauge/Anéis, KPIs, Gráfico mensal e Lista de apontamentos com erro em tela `360x640` a `1.3x` com zero overflow |

## 6. Fora de Escopo
- Visualização comparativa de outros técnicos, ranking da equipe ou exportação `.xlsx`.
- Qualquer escrita/alteração de apontamentos no IFS10 a partir desta tela (100% leitura).
