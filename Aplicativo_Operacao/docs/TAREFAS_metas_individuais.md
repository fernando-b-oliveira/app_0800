# TAREFAS — Módulo "Minhas Metas"

- [x] **T1 — Domínio (`metas_regras.dart`):** Implementar constantes (`kOrgsMeta`, `kSemViagemPalavras`, `kTarefasExcecaoMeta`, `kFaixasMeta`), modelos e cálculos puros com paridade integral ao `regras.js`.
- [x] **T2 — Dados & Cache (`metas_service.dart`):** Implementar consulta paginada ao `WorkTaskClockingsHandling.svc/JtTaskClockingSet` travada no `EmployeeId` do usuário autenticado (com fallback sem `$expand`/org) e cache local isolado por usuário+ano.
- [x] **T3 — UI Visual Mobile-First (`metas_graficos_widgets.dart` + `metas_screen.dart`):** Criar Hero Gauge circular animado, KPIs 2×2, 2 anéis de diagnóstico, gráfico de barras mensal interativo (Jan–Dez) com toque no mês e lista de Pontos de Atenção.
- [x] **T4 — Integração (`app_shell.dart`):** Adicionar `'metas'` (`Minhas Metas`) como 4º módulo no seletor do topo em `AppShell`.
- [x] **T5 — Testes & Validação (`metas_individuais_test.dart`):** Cobrir `CA-M01..CA-M05`, atualizar `SPEC.md` / `CHANGELOG.md` e validar `flutter analyze` + suíte completa + meta-auditoria.
