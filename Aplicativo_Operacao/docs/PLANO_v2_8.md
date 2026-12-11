# PLANO — MSGÁS Serviço de Campo v2.8.0+10

## Arquitetura
1. **Camada Nativa Kotlin (`MainActivity.kt` + `AndroidManifest.xml` + `file_paths.xml`):**
   - Canal `br.com.msgas.placas/cofre_dispositivo` com leitura/escrita GZIP atômica (`.tmp` -> `.bak.json.gz` -> `.json.gz`), permissão `MANAGE_EXTERNAL_STORAGE`/`WRITE_EXTERNAL_STORAGE`, backup manual SAF, exportação `.xlsx` OpenXML multi-abas nativa via `ZipOutputStream`, `FileProvider` para compartilhamento e troca dinâmica de 6 `<activity-alias>`.
2. **Ícones (`assets/icones/` + `res/mipmap-*/`):**
   - `msgas_chama`, `msgas_branco`, `ifs_roxo`, `ifs_msgas`, `campo_radar`, `rds_manometro`.
3. **Tema e Tipografia (`lib/core/theme/app_theme.dart`):**
   - `FieldOpsColors` (`ThemeExtension`) com variantes `dark` e `light`, aplicadas globalmente via `PlacasApp`.
4. **Cofre Unificado (`lib/core/storage/cofre_dispositivo_service.dart`):**
   - Singleton reativo (`preferenciasNotifier`, `versaoDadosNotifier`), sanitização compacta, merge sem perda e migração de dados legados.
5. **UI Reutilizável (`lib/core/widgets/historico_dispositivo_view.dart` + `lib/features/configuracoes/presentation/configuracoes_screen.dart`):**
   - Cards minimizados/expansíveis por módulo e Central Global de Configurações (Tema, Letra, Ícone, Excel, Cofre, Sessão).
6. **Integração nos 3 Módulos:**
   - `OS Móvel`, `Medidas RDS` e `Placas` migrados para o cofre do dispositivo, com 3ª aba `Histórico` em OS/RDS e cards expansíveis em Placas.

## Riscos e Mitigações
- **Restrição Android 11+ (Scoped Storage):** mitigada com `MANAGE_EXTERNAL_STORAGE` (APK corporativo) + fallback SAF manual.
- **Corrupção ao gravar arquivo ou XML no Excel:** mitigada com escrita atômica via `.tmp` + `.bak.json.gz` e escape estrito de XML/remoção de caracteres de controle.
- **Erro de loopback no Gradle Windows:** mitigado configurando `-Djava.net.preferIPv4Stack=true` em `gradle.properties` e `Executar-Compilar-Flutter.bat`.
