# PLANO — Plano Geral v3.2 (RDS + Modo Otimista "No Bolso" + Usabilidade & Segurança)

Data: 01/12/2026 · Base: [`docs/SPEC_v3_2_rds_final.md`](SPEC_v3_2_rds_final.md) · Diretriz: [`docs/ARQUITETURA_E_SEGURANCA.md`](ARQUITETURA_E_SEGURANCA.md)

---

## 1. Arquitetura Geral da Solução

```
                   ┌──────────────────────────────────────────┐
                   │        AppShell (Estado Global)          │
                   │  - 1 único SyncEngine compartilhado      │
                   │  - Auto-drenagem (resumed / KeepAlive)   │
                   │  - Auto-trava por inatividade (> 5 min)  │
                   └──────────────┬───────────────────────────┘
                                  │
       ┌──────────────────────────┼──────────────────────────┐
       ▼                          ▼                          ▼
  OsMovelScreen             MedidasRdsScreen          MainActivity.kt (Android)
  - Criar OS Otimista       - SyncStatusBar topo      - Canal sync_bolso (serviço
  - Ponto Otimista          - rds_station_selector      curto em 1º plano quando
  - OsRotaCard / Estacao    - StationMeasurementForm    houver fila pendente)
    (Ponto Otimista)        - rds_lancamentos_list    - (Opcional) FLAG_SECURE
                            - rds_dialogs

                 ┌───────────────────────────────────────────┐
                 │      AppSyncRunner (Executor Único)       │
                 │  Prioridade 1: criarOs (anti-duplicidade) │
                 │  Prioridade 10: osMovelPonto / rotaPonto  │
                 │  Prioridade 20: rotaMedida                │
                 │  Prioridade 25: rdsAvulso                 │
                 │  Prioridade 30..60: nota / foto / concluir│
                 └───────────────────────────────────────────┘
```

---

## 2. Etapas e Arquivos

### Fase 1 — Domínio RDS, Sanidade e Idempotência
- **Novo:** `lib/features/medidas_rds/domain/validacao_rds.dart`
  - `ehParametroAceitaNegativo`, `ehParametroAcumulador`, `AlertaSanidadeRds`, `avaliarSanidadeMedidaRds`.
- **Editar:** `lib/features/medidas_rds/domain/estacoes_primordiais.dart`
  - `ValorParametroRds.meterIdOverride`, `LancamentoRdsOffline.observacao`, `mesclarEdicaoLancamentoRds`.
- **Editar:** `lib/features/medidas_rds/data/medidas_rds_service.dart`
  - Repassar `meterIdOverride` e `observacao` (`MeasurementNote: null` se vazia); interromper loop imediatamente em `IfsErrorKind.offline` / `sessionExpired`.

### Fase 2 — `SyncEngine` Unificado + Modo Otimista "No Bolso"
- **Editar:** `lib/core/sync/sync_job.dart`
  - Adicionar `SyncJobTipo.criarOs` (prioridade `1`) e `SyncJobTipo.rdsAvulso` (prioridade `25`).
- **Novo:** `lib/core/sync/app_sync_runner.dart`
  - Executar todos os tipos de job com **resolução de dependência `localSyncId -> (woNo, taskSeq)`** após `criarOs` e **checagem anti-duplicidade** antes de reenviar `criarOs` após timeout/queda de rede.
- **Editar:** `lib/core/sync/sync_engine.dart`
  - Permitir transformar/atualizar payload de jobs pendentes dependentes quando `criarOs` retornar o `WoNo`/`TaskSeq` reais, além de callback para notificar o Android nativo quando a fila entrar ou sair de `pendentesCount > 0`.
- **Editar:** `lib/features/os_movel/data/os_movel_service.dart`
  - Método auxiliar `buscarOsRecenteAntiDuplicidade(...)` para o `criarOs`.
- **Editar:** `lib/features/os_movel/presentation/os_movel_screen.dart`, `os_movel_card.dart`, `os_rota_card.dart`, `abrir_os_form.dart`
  - **Ponto Otimista:** grava local + enfileira no `SyncEngine` + libera UI em `< 50 ms` + dispara sync em background sem travar botão.
  - **Criação de OS Otimista:** insere card local imediato (`localSyncId`) liberado para uso e enfileira `criarOs` (com fallback seguro para recuperação/vínculo se houver erro `400`).

### Fase 3 — Continuidade "No Bolso" no Android + Segurança OWASP MASVS
- **Editar:** `android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt` e `android/app/src/main/AndroidManifest.xml`
  - Canal leve para manter janela de sincronização curta em background quando houver fila pendente (encerrando automaticamente ao zerar).
  - Prints de tela mantidos liberados (`FLAG_SECURE` não aplicado, conforme decisão do usuário).
- **Editar:** `lib/core/auth/app_lock_service.dart` e `lib/core/auth/app_lock_screen.dart`
  - Cooldown de `30s` após `5` erros seguidos de PIN offline.
- **Editar:** `lib/app/app_shell.dart`
  - Instanciar `SyncEngine` único global, injetar em `OsMovelScreen` e `MedidasRdsScreen`.
  - `WidgetsBindingObserver`: auto-drenar `SyncEngine` ao voltar para `resumed` (e quando `KeepAlive` confirmar sessão online) + auto-trava após `5 min` em segundo plano.

### Fase 4 — Usabilidade em Campo (`StationMeasurementForm`) e Modularização RDS
- **Editar:** `lib/features/medidas_rds/presentation/widgets/station_measurement_form.dart`
  - `signed: true` para SPC; `TextInputAction.next` encadeado; botão `✕` para limpar leitura; alvos `>= 48dp`; contraste reforçado; badge `"Já enviado"`; alertas inline de sanidade; campo/pill `MeterId` obrigatório.
- **Novos widgets (modularização `ARQ-03`):**
  - `lib/features/medidas_rds/presentation/widgets/rds_station_selector.dart`
  - `lib/features/medidas_rds/presentation/widgets/rds_lancamentos_list.dart`
  - `lib/features/medidas_rds/presentation/widgets/rds_dialogs.dart`
- **Editar:** `lib/features/medidas_rds/presentation/medidas_rds_screen.dart`
  - Reduzir para `< 900` linhas; `SyncStatusBar` no topo; filtro por `TestPointId`; observação opcional; ação 1-toque `Enviar para o IFS` / `Salvar na Fila Offline` + `Pré-salvar`; edição parcial sem duplicação.

### Fase 5 — Testes, Guardrails e Documentação
- Atualizar `test/medidas_rds_test.dart`, `test/arquitetura_offline_v3_test.dart`, `test/app_lock_session_test.dart`, `test/widget_test.dart` e `test/arquitetura_seguranca_guard_test.dart` (apertar catraca de `medidas_rds_screen.dart`).
- Rodar `Executar-Validar-Projeto.bat` (`0 issues` + `100%` dos testes).
- Atualizar `CHANGELOG.md` e `README.md`. *(APK permanece sem compilar até autorização.)*

---

## 3. Riscos e Mitigações

| Risco | Impacto | Mitigação |
|---|---|---|
| Criação de OS duplicada se rede cair após `POST` bem-sucedido | Alto | `buscarOsRecenteAntiDuplicidade` consulta OSs dos últimos 5 min (`MchCode` + `ErrDescr`) antes de reenviar `criarOs` |
| Jobs dependentes (`osMovelPonto`, `fotoOs`) rodarem antes de existir `WoNo` real | Alto | `SyncJobTipo.criarOs` tem prioridade `1`; `AppSyncRunner` aborta/aguarda dependentes se `woNo <= 0` e atualiza o payload assim que `criarOs` conclui |
| Android matar processo no bolso antes de concluir envio | Médio | Persistência cifrada imediata antes do HTTP + serviço curto Android + auto-drenagem garantida no próximo `resumed`/rede |
| Regressão na `OsMovelCard` / `OsRotaCard` | Alto | Manter assinatura retrocompatível e rodar toda a suíte `os_movel_test.dart` + `arquitetura_offline_v3_test.dart` |
| Estouro visual em telas `360x640` a `1.3x` | Médio | Teste de widget obrigatório validando zero `RenderFlex overflow` |
