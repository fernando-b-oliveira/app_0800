# TAREFAS — MSGÁS Serviço de Campo v2.8.0+10

- [x] Passo 1: Criar backups datados `_2026-11-25_v2_8` e documentação SDD (`SPEC_v2_8.md`, `PLANO_v2_8.md`, `TAREFAS_v2_8.md`)
- [x] Passo 2: Gerar os 6 ícones do app (`mipmap-*` e `assets/icones/`) e atualizar `pubspec.yaml`
- [x] Passo 3: Implementar camada nativa Android (`AndroidManifest.xml`, `file_paths.xml`, `MainActivity.kt`)
- [x] Passo 4: Criar `lib/core/theme/app_theme.dart` (`FieldOpsColors`, `AppTheme.dark()`, `AppTheme.light()`)
- [x] Passo 5: Criar `lib/core/storage/cofre_dispositivo_service.dart` (cofre compacto, merge, migração, preferências)
- [x] Passo 6: Atualizar `ifs_client.dart`, `ifs_login_webview.dart` e `os_movel_service.dart` para autoria da sessão
- [x] Passo 7: Criar `lib/core/widgets/historico_dispositivo_view.dart` (histórico minimizado/expansível)
- [x] Passo 8: Criar `lib/features/configuracoes/presentation/configuracoes_screen.dart` (Tema, Fonte, Ícones, Excel, Cofre)
- [x] Passo 9: Integrar cofre, histórico e tema claro/escuro nos 3 módulos (`os_movel`, `medidas_rds`, `placas` / `main.dart`)
- [x] Passo 10: Criar `test/cofre_dispositivo_test.dart`, atualizar `CHANGELOG.md`, validar testes/analyze, corrigir Gradle e compilar APK
