import 'dart:io';
import 'package:flutter_test/flutter_test.dart';

/// Guardrails executáveis da Diretriz Oficial (`docs/ARQUITETURA_E_SEGURANCA.md`).
/// Falha automaticamente o build (`Executar-Validar-Projeto.bat`) em caso de violação.
void main() {
  group('Guardrails de Segurança (SEC-01..SEC-08)', () {
    test('SEC-01 & SEC-02: AndroidManifest bloqueia backup, cleartext e referencia network_security_config', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('android:allowBackup="false"'), isTrue);
      expect(manifest.contains('android:fullBackupContent="false"'), isTrue);
      expect(manifest.contains('android:networkSecurityConfig="@xml/network_security_config"'), isTrue);
      expect(manifest.contains('usesCleartextTraffic="true"'), isFalse);

      final netCfg = File('android/app/src/main/res/xml/network_security_config.xml');
      expect(netCfg.existsSync(), isTrue);
      expect(netCfg.readAsStringSync().contains('cleartextTrafficPermitted="false"'), isTrue);
    });

    test('SEC-01: IfsClient não usa badCertificateCallback wildcard irrestrito', () {
      final ifsSrc = File('lib/core/network/ifs_client.dart').readAsStringSync();
      expect(ifsSrc.contains('validarCertificadoIfs'), isTrue);
      expect(RegExp(r'badCertificateCallback\s*=\s*\([^)]*\)\s*=>\s*true\s*;').hasMatch(ifsSrc), isFalse);
    });

    test('SEC-04: build.gradle proíbe fallback de release para debug e ativa R8/ProGuard', () {
      final gradle = File('android/app/build.gradle').readAsStringSync();
      expect(gradle.contains('signingConfigs.debug'), isFalse);
      expect(gradle.contains('minifyEnabled true'), isTrue);
      expect(gradle.contains('shrinkResources true'), isTrue);
      expect(File('android/app/proguard-rules.pro').existsSync(), isTrue);
    });

    test('SEC-05: IfsLoginWebView valida whitelist de domínios e bloqueia acesso a arquivos locais', () {
      final wv = File('lib/features/placas/presentation/ifs_login_webview.dart').readAsStringSync();
      expect(wv.contains('ehUrlCorporativaIfsPermitida'), isTrue);
      expect(wv.contains('allowFileAccess: false'), isTrue);
      expect(wv.contains('allowUniversalAccessFromFileURLs: false'), isTrue);
    });

    test('SEC-07: Zero credenciais/chaves privadas hardcoded em lib/ e android/src', () {
      final alvos = <File>[
        ...Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
        ...Directory('android/app/src').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.kt')),
      ];
      final rxSegredo = RegExp(r'(BEGIN PRIVATE KEY|Authorization:\s*Basic\s+[A-Za-z0-9+/=]{8,}|storePassword\s*=\s*"[^"]+")');
      final violacoes = <String>[];
      for (final f in alvos) {
        if (rxSegredo.hasMatch(f.readAsStringSync())) {
          violacoes.add(f.path);
        }
      }
      expect(violacoes, isEmpty, reason: 'Possível segredo hardcoded detectado em: $violacoes');
    });

    test('SEC-08: Endpoints proibidos do IFS10 nunca aparecem em lib/', () {
      final libFiles = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      final rxSelectRep = RegExp(r'ReportInWorkOrderHandling\.svc/ActiveSeparateSet[^\n;]*\$select');
      for (final f in libFiles) {
        final txt = f.readAsStringSync();
        expect(txt.contains('ActiveSeparate_Finish'), isFalse, reason: 'ActiveSeparate_Finish proibido em ${f.path}');
        expect(txt.contains('JtTask_Finish'), isFalse, reason: 'JtTask_Finish proibido em ${f.path}');
        expect(txt.contains('AddJournalEntry'), isFalse, reason: 'AddJournalEntry proibido em ${f.path}');
        expect(rxSelectRep.hasMatch(txt), isFalse, reason: '\$select proibido em ReportInWorkOrderHandling.svc/ActiveSeparateSet em ${f.path}');
      }
    });
  });

  group('Guardrails de Arquitetura (ARQ-01..ARQ-09)', () {
    test('ARQ-01: lib/core/ nunca importa lib/features/', () {
      final coreFiles = Directory('lib/core').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      final violacoes = <String>[
        for (final f in coreFiles)
          if (f.readAsStringSync().contains('features/')) f.path,
      ];
      expect(violacoes, isEmpty, reason: 'lib/core/ importou features/: $violacoes');
    });

    test('ARQ-02: Zero catch (_) silencioso e zero print() solto em lib/', () {
      final libFiles = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      final rxCatch = RegExp(r'catch\s*\(\s*_');
      final rxPrint = RegExp(r'(^|[^\w.])print\s*\(');
      final violacoesCatch = <String>[];
      final violacoesPrint = <String>[];
      for (final f in libFiles) {
        final txt = f.readAsStringSync();
        if (rxCatch.hasMatch(txt)) violacoesCatch.add(f.path);
        if (rxPrint.hasMatch(txt)) violacoesPrint.add(f.path);
      }
      expect(violacoesCatch, isEmpty, reason: 'catch (_) encontrado em: $violacoesCatch');
      expect(violacoesPrint, isEmpty, reason: 'print() encontrado em: $violacoesPrint');
    });

    test('ARQ-03: Teto anti-monólito (ratchet) em main.dart e módulos fatiados', () {
      int linhas(String path) => File(path).readAsLinesSync().length;
      expect(linhas('lib/main.dart'), lessThanOrEqualTo(120));
      expect(linhas('lib/features/placas/presentation/placas_screen.dart'), lessThanOrEqualTo(1100));
      expect(linhas('lib/features/os_movel/presentation/os_movel_card.dart'), lessThanOrEqualTo(1300));
      expect(linhas('lib/features/os_movel/presentation/os_rota_card.dart'), lessThanOrEqualTo(750));
      expect(linhas('lib/features/medidas_rds/presentation/medidas_rds_screen.dart'), lessThanOrEqualTo(650));
      expect(linhas('lib/features/medidas_rds/presentation/widgets/medidas_rds_envio_part.dart'), lessThanOrEqualTo(330));
      expect(linhas('lib/features/medidas_rds/presentation/widgets/medidas_rds_coletar_part.dart'), lessThanOrEqualTo(550));
      expect(linhas('lib/features/medidas_rds/data/medidas_rds_service.dart'), lessThanOrEqualTo(750));
      expect(linhas('lib/features/medidas_rds/data/medidas_rds_catalogo_part.dart'), lessThanOrEqualTo(650));
      expect(linhas('lib/features/os_movel/presentation/os_movel_screen.dart'), lessThanOrEqualTo(780));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_movel_vincular_offline_part.dart'), lessThanOrEqualTo(220));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_movel_lista_part.dart'), lessThanOrEqualTo(480));
      expect(linhas('lib/features/os_movel/data/os_clock_repository.dart'), lessThanOrEqualTo(800));
      expect(linhas('lib/features/os_movel/data/os_clock_conclusao_part.dart'), lessThanOrEqualTo(480));
      expect(linhas('lib/features/os_movel/data/os_movel_service.dart'), lessThanOrEqualTo(820));
      expect(linhas('lib/features/os_movel/domain/formatar_falha_campo.dart'), lessThanOrEqualTo(1220));
      expect(linhas('lib/core/storage/cofre_dispositivo_service.dart'), lessThanOrEqualTo(1280));
      expect(linhas('lib/features/placas/data/placas_service.dart'), lessThanOrEqualTo(920));

      expect(linhas('lib/core/storage/cofre_models.dart'), lessThanOrEqualTo(280));
      expect(linhas('lib/core/storage/cofre_merge.dart'), lessThanOrEqualTo(360));
      expect(linhas('lib/features/os_movel/domain/os_movel_models.dart'), lessThanOrEqualTo(580));
      expect(linhas('lib/features/os_movel/domain/os_horarios_regras.dart'), lessThanOrEqualTo(360));
      expect(linhas('lib/features/os_movel/data/os_movel_consulta_part.dart'), lessThanOrEqualTo(380));
      expect(linhas('lib/features/os_movel/data/os_movel_abertura_part.dart'), lessThanOrEqualTo(650));
      expect(linhas('lib/features/os_movel/data/os_cancel_repository.dart'), lessThanOrEqualTo(420));
      expect(linhas('lib/features/os_movel/data/os_document_repository.dart'), lessThanOrEqualTo(250));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_movel_card_acoes_part.dart'), lessThanOrEqualTo(1100));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_movel_card_campos_part.dart'), lessThanOrEqualTo(500));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_pdf_anexo_dialog.dart'), lessThanOrEqualTo(280));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_rota_card_cancel_part.dart'), lessThanOrEqualTo(120));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_rota_card_operacoes_part.dart'), lessThanOrEqualTo(700));
      expect(linhas('lib/features/os_movel/presentation/widgets/os_rota_card_estacoes_part.dart'), lessThanOrEqualTo(700));
      expect(linhas('lib/features/placas/data/placas_os_part.dart'), lessThanOrEqualTo(320));
      expect(linhas('lib/features/placas/data/placas_lixeira_midia_part.dart'), lessThanOrEqualTo(400));
      expect(linhas('lib/features/placas/presentation/widgets/placas_modais_part.dart'), lessThanOrEqualTo(650));
      expect(linhas('lib/features/placas/presentation/widgets/placas_conferir_tab.dart'), lessThanOrEqualTo(570));
      expect(linhas('lib/features/metas/domain/metas_regras.dart'), lessThanOrEqualTo(480));
      expect(linhas('lib/features/metas/data/metas_service.dart'), lessThanOrEqualTo(250));
      expect(linhas('lib/features/metas/presentation/metas_screen.dart'), lessThanOrEqualTo(600));
      expect(linhas('lib/features/metas/presentation/widgets/metas_data_input.dart'), lessThanOrEqualTo(150));
      expect(linhas('lib/features/metas/presentation/widgets/meta_hero_gauge_card.dart'), lessThanOrEqualTo(300));
      expect(linhas('lib/features/metas/presentation/widgets/meta_kpi_e_diagnostico_widgets.dart'), lessThanOrEqualTo(350));
      expect(linhas('lib/features/metas/presentation/widgets/meta_grafico_mensal_card.dart'), lessThanOrEqualTo(200));
      expect(linhas('lib/features/metas/presentation/widgets/metas_erros_lista_card.dart'), lessThanOrEqualTo(180));
    });

    test('ARQ-05: Constituição e validador pré-build existem na pasta do projeto', () {
      expect(File('docs/ARQUITETURA_E_SEGURANCA.md').existsSync(), isTrue);
      expect(File('Executar-Validar-Projeto.bat').existsSync(), isTrue);
      final compBat = File('Executar-Compilar-Flutter.bat').readAsStringSync();
      expect(compBat.contains('Executar-Validar-Projeto.bat'), isTrue);
      expect(compBat.contains('--obfuscate'), isTrue);
    });

    test('ARQ-06: Zero mojibake UTF-8/Windows-1252, controles C1 ou \\uFFFD em lib/, test/, assets/, kotlin e xml', () {
      final padroesCorrompidos = <String>[
        '\u00C3\u00A7',
        '\u00C3\u00A3',
        '\u00C3\u00A1',
        '\u00C3\u00A9',
        '\u00C3\u00AD',
        '\u00C3\u00B3',
        '\u00C3\u00BA',
        '\u00C3\u00AA',
        '\u00C3\u00B4',
        '\u00C3\u00B5',
        '\u00C3\u0087',
        '\u00C3\u0083',
        '\u00C3\u009A',
        '\u00C3\u0161',
        '\u00C3\u0178',
        '\u00C3\u2030',
        '\u00C3\u201C',
        '\u00C3\u201A',
        '\u00C3\u20AC',
        '\u00C2\u00B1',
        '\u00C2\u00B7',
        '\u00C2\u00BA',
        '\u00E2\u009A',
        '\u00E2\u0161',
        '\u00E2\u009C',
        '\u00E2\u0080\u00A2',
        '\u00E2\u0080\u0094',
        '\u00E2\u0086',
        '\u00F0\u009F',
        '\u00F0\u0178',
        '\u00EF\u00B8',
        '\uFFFD',
      ];
      final rxControlesC1 = RegExp(r'[\u0080-\u009F]');
      final arquivos = <File>[
        ...Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
        ...Directory('test').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
        ...Directory('android/app/src/main/kotlin')
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.kt')),
        if (Directory('assets').existsSync())
          ...Directory('assets').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.json')),
        if (Directory('android/app/src/main/res').existsSync())
          ...Directory('android/app/src/main/res')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.xml')),
      ];
      final violacoes = <String>[];
      for (final f in arquivos) {
        final txt = f.readAsStringSync();
        var marcou = false;
        for (final pat in padroesCorrompidos) {
          if (txt.contains(pat)) {
            violacoes.add('${f.path} ($pat)');
            marcou = true;
            break;
          }
        }
        if (!marcou && rxControlesC1.hasMatch(txt)) {
          violacoes.add('${f.path} (controle C1 0x80-0x9F)');
        }
      }
      expect(violacoes, isEmpty, reason: 'Mojibake UTF-8/Windows-1252 detectado em: $violacoes');
    });

    test('ARQ-07: Paridade 100% de MethodChannel entre Dart (lib/) e MainActivity.kt', () {
      final mainKt = File('android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt').readAsStringSync();
      final rxInvoke = RegExp(r"invokeMethod(?:<[^>]+>)?\(\s*'([A-Za-z0-9_]+)'");
      final libFiles = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      final faltantes = <String>[];
      for (final f in libFiles) {
        final txt = f.readAsStringSync();
        for (final m in rxInvoke.allMatches(txt)) {
          final nome = m.group(1)!;
          if (!mainKt.contains('"$nome" ->')) {
            faltantes.add('${f.path}: $nome');
          }
        }
      }
      expect(faltantes, isEmpty, reason: 'MethodChannel sem handler em MainActivity.kt: $faltantes');
    });

    test('ARQ-08: Compatibilidade MSG_TEC_AURENA em Placas/RDS e zero HTTP cru na UI de Placas', () {
      final placasSvc = [
        File('lib/features/placas/data/placas_service.dart').readAsStringSync(),
        File('lib/features/placas/data/placas_os_part.dart').readAsStringSync(),
        File('lib/features/placas/data/placas_lixeira_midia_part.dart').readAsStringSync(),
      ].join('\n');
      expect(placasSvc.contains('MaintEngApp.svc/MapPositionSet'), isTrue);
      expect(placasSvc.contains('MaintEngApp.svc/EquipmentObjectSet'), isTrue);
      expect(placasSvc.contains('TechPortalTaskExecution.svc/NewWorkSet'), isTrue);
      expect(placasSvc.contains('ReportInWorkOrderHandling.svc/ActiveSeparateSet'), isTrue);
      expect(placasSvc.contains("'WorkOrder'"), isTrue);

      final rdsSvc = [
        File('lib/features/medidas_rds/data/medidas_rds_service.dart').readAsStringSync(),
        File('lib/features/medidas_rds/data/medidas_rds_catalogo_part.dart').readAsStringSync(),
      ].join('\n');
      expect(rdsSvc.contains('MaintEngApp.svc/EquipmentObjectSet'), isTrue);

      final placasScreen = File('lib/features/placas/presentation/placas_screen.dart').readAsStringSync();
      final placasTabs = File('lib/features/placas/presentation/widgets/placas_acoes_tabs.dart').readAsStringSync();
      final placasModais = File('lib/features/placas/presentation/widgets/placas_modais_part.dart').readAsStringSync();
      final placasConferir = File('lib/features/placas/presentation/widgets/placas_conferir_tab.dart').readAsStringSync();
      expect(placasScreen.contains('IfsClient().httpIfs('), isFalse);
      expect(placasTabs.contains('IfsClient().httpIfs('), isFalse);
      expect(placasModais.contains('IfsClient().httpIfs('), isFalse);
      expect(placasConferir.contains('IfsClient().httpIfs('), isFalse);
    });

    test('ARQ-09: Governança AGENTS.md e suíte de regressão acumulativa presentes', () {
      final agentsFile = File('AGENTS.md');
      expect(agentsFile.existsSync(), isTrue);
      final agentsTxt = agentsFile.readAsStringSync();
      expect(agentsTxt.contains('docs/ARQUITETURA_E_SEGURANCA.md'), isTrue);
      expect(agentsTxt.contains('Regressão Acumulativa'), isTrue);
      expect(agentsTxt.contains('BUG-001'), isTrue);
      expect(File('test/placas_regressao_test.dart').existsSync(), isTrue);
    });

    test('ARQ-13: Escrita na outbox é serializada exclusivamente via SyncEngine com SerialAsyncLock', () {
      final engineSrc = File('lib/core/sync/sync_engine.dart').readAsStringSync();
      expect(engineSrc.contains('SerialAsyncLock'), isTrue);
      expect(engineSrc.contains('_lock.run'), isTrue);

      final libFiles = Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'));
      const permitidosSalvarBrutos = {
        'lib/core/storage/cofre_dispositivo_service.dart',
        'lib/app/app_shell.dart',
        'lib/features/os_movel/presentation/os_movel_screen.dart',
      };
      final violacoes = <String>[];
      for (final f in libFiles) {
        final norm = f.path.replaceAll('\\', '/');
        final txt = f.readAsStringSync();
        if (txt.contains('salvarJobs(') && norm != 'lib/core/sync/sync_engine.dart') {
          violacoes.add('$norm (salvarJobs direto)');
        }
        if (txt.contains('salvarSyncJobsBrutos(') && !permitidosSalvarBrutos.contains(norm)) {
          violacoes.add('$norm (salvarSyncJobsBrutos fora dos adapters)');
        }
      }
      expect(violacoes, isEmpty, reason: 'Bypass da SyncEngine detectado em: $violacoes');
    });

    test('ARQ-14: Todos os SyncJobTipo declaram estrategiaReconciliacao e construtor exige idempotencyKey', () {
      final jobSrc = File('lib/core/sync/sync_job.dart').readAsStringSync();
      expect(jobSrc.contains('SyncJobEstrategiaReconciliacao get estrategiaReconciliacao'), isTrue);
      expect(jobSrc.contains('required this.idempotencyKey'), isTrue);
      expect(jobSrc.contains('SyncJobStatus.emExecucao') || jobSrc.contains('emExecucao'), isTrue);

      final rxTipo = RegExp(r'case SyncJobTipo\.([A-Za-z0-9_]+):');
      final casosMapeados = rxTipo.allMatches(jobSrc).map((m) => m.group(1)!).toSet();
      const tiposEsperados = {
        'criarOs',
        'rotaPonto',
        'osMovelPonto',
        'rotaMedida',
        'rdsAvulso',
        'notaInspecaoTarefa',
        'fotoOs',
        'fotoTarefa',
        'rotaConcluirEstacao',
        'osMovelConcluir',
      };
      expect(casosMapeados.containsAll(tiposEsperados), isTrue);
    });
  });
}
