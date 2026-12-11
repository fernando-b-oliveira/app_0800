# TAREFAS — Plano Geral v3.2

Base: [`docs/SPEC_v3_2_rds_final.md`](SPEC_v3_2_rds_final.md) · [`docs/PLANO_v3_2_rds_final.md`](PLANO_v3_2_rds_final.md)

## Fase 1 — Domínio RDS, Sanidade e Idempotência
- [x] **T1.1** Criar `lib/features/medidas_rds/domain/validacao_rds.dart` (`ehParametroAceitaNegativo`, `ehParametroAcumulador`, `avaliarSanidadeMedidaRds`).
- [x] **T1.2** Atualizar `lib/features/medidas_rds/domain/estacoes_primordiais.dart` (`meterIdOverride`, `observacao`, `mesclarEdicaoLancamentoRds`).
- [x] **T1.3** Atualizar `lib/features/medidas_rds/data/medidas_rds_service.dart` (repassar `meterIdOverride` e `observacao`, abortar loop imediato em queda de rede/sessão).

## Fase 2 — `SyncEngine` Unificado + Modo Otimista "No Bolso"
- [x] **T2.1** Adicionar `SyncJobTipo.criarOs` (prio `1`) e `SyncJobTipo.rdsAvulso` (prio `25`) em `lib/core/sync/sync_job.dart` e propagação de `woNo`/`taskSeq` em `sync_engine.dart`.
- [x] **T2.2** Adicionar `buscarOsRecenteAntiDuplicidade` em `os_movel_service.dart` e criar `lib/core/sync/app_sync_runner.dart`.
- [x] **T2.3** Tornar **Ponto** e **Criação de OS** otimistas em `os_movel_card.dart`, `os_rota_card.dart`, `abrir_os_form.dart` e `os_movel_screen.dart`.

## Fase 3 — Continuidade "No Bolso" no Android & Segurança OWASP MASVS
- [x] **T3.1** Adicionar canal nativo leve de continuidade de fila em `MainActivity.kt` / `AndroidManifest.xml` (prints mantidos liberados).
- [x] **T3.2** Implementar cooldown de `30s` após `5` erros de PIN em `app_lock_service.dart` / `app_lock_screen.dart`.
- [x] **T3.3** Conectar `SyncEngine` único + auto-drenagem (`resumed`/`KeepAlive`) + auto-trava (`> 5 min` em background) + botão discreto de **Terminal** no topo (`AppShell`) e padronizar notificações curtas.

## Fase 4 — Usabilidade em Campo & Modularização RDS
- [x] **T4.1** Atualizar `station_measurement_form.dart` (`signed: true` SPC, `TextInputAction.next`, limpar `✕`, alvos `>= 48dp`, contraste, alertas de sanidade, `MeterId`, badge `"Já enviado"`).
- [x] **T4.2** Extrair `rds_station_selector.dart`, `rds_lancamentos_list.dart` e `rds_dialogs.dart`.
- [x] **T4.3** Refatorar `medidas_rds_screen.dart` (`< 900` linhas) com `SyncStatusBar`, filtro `TestPointId`, observação opcional, envio 1-toque e edição parcial idempotente.

## Fase 5 — Testes, Guardrails e Documentação
- [x] **T5.1** Cobrir `CA01`–`CA09` em `medidas_rds_test.dart`, `arquitetura_offline_v3_test.dart`, `app_lock_session_test.dart` e `widget_test.dart` (`360x640` a `1.3x`).
- [x] **T5.2** Atualizar catraca `ARQ-03` em `arquitetura_seguranca_guard_test.dart` e executar `Executar-Validar-Projeto.bat` (`0` issues + `100%` dos testes).
- [x] **T5.3** Atualizar `CHANGELOG.md` e `README.md`. *(APK permanece sem compilar até autorização.)*
- [x] **T6.1** Persistir `RdsConfigEstacao` (ordem personalizada + silenciados + extras) no `CofreDispositivoService` e implementar `aplicarPersonalizacaoParametrosRds`.
- [x] **T6.2** Criar `rds_param_config_sheet.dart` com trava obrigatória digitando `CONFIRMAR` para reordenar, silenciar/reativar, adicionar extras ou restaurar ordem oficial, integrando no `MedidasRdsScreen` e `OsRotaCard`.
- [x] **T6.3** Adicionar testes da trava `CONFIRMAR`, silenciamento e reordenação, e revalidar via `Executar-Validar-Projeto.bat`.
