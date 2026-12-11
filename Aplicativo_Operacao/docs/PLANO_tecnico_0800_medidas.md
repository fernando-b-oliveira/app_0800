# PLANO — Correção Login Técnico, Abertura OS 0800/Genérica e Medidas RDS Offline

Data: 24/11/2026 · Base: [SPEC_tecnico_0800_medidas.md](file:///C:/Projetos/Aplicativo_Operacao/Flutter/docs/SPEC_tecnico_0800_medidas.md)

---

## Arquitetura e Arquivos

### Modificados
1. `lib/core/network/ifs_client.dart`
   - `verificarSessaoDetalhada()`: sondagem em cascata (`MaintEngApp.svc/GetUserDefaults()` -> `TechPortalTaskExecution.svc/GetUserDefaults()` -> `ClientContext.svc/CompanyContexts?$top=1`), além de semear XSRF via `MaintEngApp.svc` se necessário.
2. `lib/features/placas/presentation/ifs_login_webview.dart`
   - Detecção automática de sessão válida após redirect OIDC mesmo se Aurena Web renderizar `"No access"`, preservando os marcadores de URL/User-Agent exigidos pelos testes.
3. `lib/features/os_movel/domain/formatar_falha_campo.dart`
   - Helpers puros e testáveis para formatação de diretriz `0800`/genérica e montagem de tarefas (`formatarDiretrizNovaOs`, `montarPayloadNovaOs`, `montarPayloadNovaTarefa`).
4. `lib/features/os_movel/data/os_movel_service.dart`
   - `_reqCascata(...)` compatível com `MSG_TEC_AURENA` e `FND_ADMIN`.
   - Atualização de leitura/escrita/mídia (`MaintEngApp.svc` + `TechPortalTaskExecution.svc` + `WorkTaskHandling.svc` com fallbacks).
   - Novo método `criarNovaOsComTarefas(...)`.
5. `lib/features/os_movel/presentation/os_movel_screen.dart`
   - Suporte à sub-aba `0` (`Minhas OS`) e `1` (`Abrir OS`), alternância automática pós-criação e recarga imediata.
6. `lib/main.dart`
   - Adição do módulo `'medidas_rds'` no `PopupMenuButton` do `AppBar`.
   - `BottomNavigationBar` de 2 abas no `os_movel` (`Minhas OS` | `Abrir OS`) e no `medidas_rds` (`Coletar` | `Lançamentos` com badge de pendentes).
7. `test/os_movel_test.dart`
   - Novos testes para cascata de sessão e montagem de OS `0800`/tarefas preservando integralmente os 4 testes existentes.
8. `CHANGELOG.md`
   - Registro da versão com as três entregas.

### Criados
1. `lib/features/os_movel/presentation/abrir_os_form.dart`
   - Tela mobile-first de abertura de OS (`0800` padrão + `Genérica`), diretriz, tipo de serviço, lista dinâmica de tarefas de trabalho e toggle *"Já abrir no meu celular"*.
2. `lib/features/medidas_rds/domain/estacoes_primordiais.dart`
   - Catálogo das 6 estações primordiais (`CGR1-ERP`, `CGR2-ERS4`, `CGR2-ERS1`, `CGR2-ERS2`, `CGR1-UO`, `CGR2-ERS3`), aliases de códigos e modelos JSON de pré-salvamento offline.
3. `lib/features/medidas_rds/data/medidas_rds_service.dart`
   - Persistência offline em `SharedPreferences` e sincronização OData v4 em cascata (`MaintEngApp.svc` -> `TechPortalMeasurementHandling.svc` -> `MeasurementsForObjectHandling.svc`) com retomada parcial.
4. `lib/features/medidas_rds/presentation/medidas_rds_screen.dart`
   - Aba `Coletar` (data/hora editáveis no topo, dropdown de estação, campos numéricos / botões de válvula/estado + `"Não tem"`, botão `Pré-salvar`) e Aba `Lançamentos` (`Editar`, `Excluir`, `Enviar ao IFS`, `Enviar Todos`).
5. `test/medidas_rds_test.dart`
   - Suíte unitária das 6 estações primordiais, aliases, `"Não tem"`, retomada parcial e JSON offline.

---

## Riscos e Mitigações
- **Projeções bloqueadas em `MSG_TEC_AURENA`:** todas as operações usam cascata tentando primeiro as projeções confirmadas via `PermissionSetHandling.svc` (`MaintEngApp`, `TechPortalTaskExecution`, `TechPortalMeasurementHandling`, `WorkTaskHandling`).
- **Mudança parcial de pacotes ou quebra de teste antigo:** zero novos pacotes no `pubspec.yaml`; assinaturas públicas existentes preservadas.
