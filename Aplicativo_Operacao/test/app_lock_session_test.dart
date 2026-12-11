import 'dart:io';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app_ifs_flutter/app/app_sync_runner.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/network/session_keep_alive.dart';
import 'package:app_ifs_flutter/core/platform/energia_notificacao_service.dart';
import 'package:app_ifs_flutter/core/security/app_lock_service.dart';
import 'package:app_ifs_flutter/core/storage/cofre_dispositivo_service.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_movel_service.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_repository.dart';
import 'package:app_ifs_flutter/features/os_movel/data/os_offline_sync_orchestrator.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/formatar_falha_campo.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_linker.dart';
import 'package:app_ifs_flutter/features/os_movel/domain/os_offline_models.dart';
import 'package:app_ifs_flutter/features/placas/presentation/ifs_login_webview.dart';
import 'helpers/fake_ifs_gateway.dart';

class _MemLockBridge implements AppLockBridge {
  final Map<String, String> dados = {};
  bool bioDisp = true;
  bool bioSucesso = true;

  @override
  Future<bool> salvarSegredo(String chave, String valor) async {
    dados[chave] = valor;
    return true;
  }

  @override
  Future<String?> lerSegredo(String chave) async => dados[chave];

  @override
  Future<bool> removerSegredo(String chave) async {
    dados.remove(chave);
    return true;
  }

  @override
  Future<bool> biometriaDisponivel() async => bioDisp;

  @override
  Future<bool> autenticarDispositivo({required String titulo, required String subtitulo}) async => bioSucesso;
}

class _FakeEnergiaBridge implements EnergiaNotificacaoBridge {
  bool bateriaSemRestricao = false;
  bool notificacoesPermitidas = true;
  int sdkInt = 34;
  int solicitacoesBateria = 0;
  int solicitacoesNotif = 0;
  final List<Map<String, dynamic>> notificacoes = [];
  VoidCallback? redeListener;

  @override
  Future<Map<String, dynamic>> obterStatus() async => {
        'bateriaSemRestricao': bateriaSemRestricao,
        'notificacoesPermitidas': notificacoesPermitidas,
        'sdkInt': sdkInt,
      };

  @override
  Future<bool> solicitarBateriaSemRestricao() async {
    solicitacoesBateria++;
    return true;
  }

  @override
  Future<bool> solicitarPermissaoNotificacoes({required bool abrirConfigSeNegado}) async {
    solicitacoesNotif++;
    return notificacoesPermitidas;
  }

  @override
  Future<bool> abrirConfigNotificacoes() async => true;

  @override
  Future<bool> mostrarNotificacaoLocal({
    required int id,
    required String titulo,
    required String corpo,
    String? subTexto,
    required bool prioridadeAlta,
  }) async {
    notificacoes.add({
      'id': id,
      'titulo': titulo,
      'corpo': corpo,
      'subTexto': subTexto,
      'prioridadeAlta': prioridadeAlta,
    });
    return true;
  }

  @override
  void registrarListenerRede(VoidCallback onRedeDisponivel) {
    redeListener = onRedeDisponivel;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  group('v3.1 — Acesso Rápido (Biometria + PIN Livre), Keep-Alive & Whitelist WebView', () {
    test('CA01 & CA02: PIN livre aceita qualquer texto >= 4 chars e rejeita < 4', () async {
      final bridge = _MemLockBridge();
      final lock = AppLockService(bridge: bridge);

      expect(AppLockService.validarNovoPin('123'), isNotNull);
      expect(AppLockService.validarNovoPin('a@1'), isNotNull);
      expect(AppLockService.validarNovoPin('msg@2026'), isNull);

      final cfg = await lock.configurar(
        usuario: 'fernando',
        pinLivre: 'msg@2026',
        biometriaAtiva: true,
      );
      expect(cfg.usuario, 'FERNANDO');
      expect(cfg.temPin, isTrue);
      // Nunca guarda o PIN em texto puro no cofre
      expect(bridge.dados.values.join().contains('msg@2026'), isFalse);

      expect(await lock.verificarPin('msg@2026'), ResultadoVerificacaoPin.ok);
      expect(await lock.verificarPin('errado'), ResultadoVerificacaoPin.invalido);
    });

    test('CA03: Vínculo único por aparelho — trocar de usuário revoga vínculo anterior automaticamente', () async {
      final bridge = _MemLockBridge();
      final lock = AppLockService(bridge: bridge);

      await lock.configurar(usuario: 'FERNANDO', pinLivre: 'f1234', biometriaAtiva: true);
      expect((await lock.carregar())?.usuario, 'FERNANDO');

      final revogouMesmo = await lock.garantirUsuarioUnico('FERNANDO');
      expect(revogouMesmo, isFalse);
      expect((await lock.carregar())?.usuario, 'FERNANDO');

      final revogouOutro = await lock.garantirUsuarioUnico('ADEMIR');
      expect(revogouOutro, isTrue);
      expect(await lock.carregar(), isNull);
    });

    test('CA04: Bloqueia após 5 tentativas erradas de PIN e desbloqueia com biometria válida', () async {
      final bridge = _MemLockBridge();
      final lock = AppLockService(bridge: bridge);
      await lock.configurar(usuario: 'FERNANDO', pinLivre: 'ok@99', biometriaAtiva: true);

      for (var i = 0; i < 4; i++) {
        expect(await lock.verificarPin('nope'), ResultadoVerificacaoPin.invalido);
      }
      expect(await lock.verificarPin('nope'), ResultadoVerificacaoPin.bloqueado);
      expect(await lock.verificarPin('ok@99'), ResultadoVerificacaoPin.bloqueado);

      // Biometria válida destrava e zera contador
      expect(await lock.autenticarBiometria(), isTrue);
      expect(await lock.verificarPin('ok@99'), ResultadoVerificacaoPin.ok);
    });

    test('CA07 & CA08: SessionKeepAlive renova sessão online e não quebra em queda de rede', () async {
      var pings = 0;
      final kaOk = SessionKeepAlive(
        deveExecutar: () => true,
        onPingSessao: () async {
          pings++;
          return true;
        },
      );
      expect(await kaOk.executarAgora(), isTrue);
      expect(pings, 1);

      final kaOff = SessionKeepAlive(
        deveExecutar: () => true,
        onPingSessao: () async {
          throw const IfsError(kind: IfsErrorKind.offline, status: 0, message: 'SocketException');
        },
      );
      expect(await kaOff.executarAgora(), isFalse);
    });

    test('CA11: Whitelist de URLs corporativas no IfsLoginWebView bloqueia domínios externos', () {
      expect(ehUrlCorporativaIfsPermitida('https://erp.exemplo.com.br:48080/main/ifsapplications/web/'), isTrue);
      expect(ehUrlCorporativaIfsPermitida('https://login.microsoftonline.com/common/oauth2'), isTrue);
      expect(ehUrlCorporativaIfsPermitida('http://erp.exemplo.com.br:48080/'), isFalse);
      expect(ehUrlCorporativaIfsPermitida('https://evil.example.com/phish'), isFalse);
      expect(ehUrlCorporativaIfsPermitida('file:///etc/passwd'), isFalse);
    });
  });

  group('v3.1 — Vincular OS Offline a OS Real (Pontos só na Descrição) & Tela Abrir OS', () {
    test('CA13: AbrirOsForm só exibe modo OS Offline quando widget.modoOffline == true', () {
      final src = File('lib/features/os_movel/presentation/abrir_os_form.dart').readAsStringSync();
      expect(src.contains('final seraOffline = widget.modoOffline;'), isTrue);
    });

    test('CA14: mesclarOsOfflineNoRascunhoReal transfere campos e marca pontosEditadosManual=true (só na Descrição)', () {
      const off = OsOfflineRegistro(
        localId: 'OFF-LINK-01',
        criadoEmIso: '2026-12-01T08:00:00',
        atualizadoEmIso: '2026-12-01T08:30:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        diretriz: '0800 - Cheiro de gás',
        workTypeId: '0800',
        orgCode: 'OCGR',
        site: 'CGR',
        tecnico: TecnicoMovel(
          site: 'CGR',
          orgCode: 'OCGR',
          company: 'MSGAS',
          employeeId: 'FERNANDO',
          resourceId: 'FERNANDO',
          resourceSeq: 300,
        ),
        dados0800: {'data': '2026-12-01', 'cliente': 'Cliente Teste', 'ocorrencia': 'Cheiro de Gás'},
        pontos: {'saida': '08:05', 'chegada': '08:20', 'inicioBo': '08:25', 'fim': '09:00'},
        relatoCampo: 'Inspecionado ramal sem vazamento ativo.',
        tarefas: [
          TarefaOfflineLocal(localId: 'TAR_1', orderNo: 10, description: 'Inspecionar', falhasPainel: ['Válvula dura']),
        ],
      );

      final rasc = <String, dynamic>{};
      final res = mesclarOsOfflineNoRascunhoReal(
        offline: off,
        rascunhoDestino: rasc,
        woNoDestino: 38950,
        taskSeqDestino: 215000,
      );

      expect(res.woNoDestino, 38950);
      expect(res.qtdPontosTransferidos, 4);
      expect(res.qtdFalhasTransferidas, 1);
      final editados = rasc['pontosEditadosManual'] as Map<String, bool>;
      expect(editados['saida'], isTrue);
      expect(editados['chegada'], isTrue);
      expect(editados['inicioBo'], isTrue);
      expect(editados['fim'], isTrue);

      final texto = montarTextoFalhaCampo(
        tecnicoNome: 'FERNANDO',
        pontos: rasc['pontos'] as Map<String, String>,
        pontosEditadosManual: editados,
        is0800: rasc['is0800'] == true,
        isAcomp: rasc['isAcomp'] == true,
        dados0800: rasc['dados0800'] as Map<String, dynamic>,
        dadosAcomp: rasc['dadosAcomp'] as Map<String, dynamic>,
        relatoCampo: rasc['relatoCampo'].toString(),
      );
      expect(texto.contains('08:05'), isTrue);
      expect(texto.contains('09:00'), isTrue);
      expect(texto.contains('Lançamento'), isTrue);
    });

    test('CA15: vincularESincronizarEmOsReal pula criação de OS nova e grava direto na OS real #38950', () async {
      final chamadas = <String>[];
      final fake = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, endpoint, corpo) {
          chamadas.add('$metodo $endpoint');
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 3};
        },
      );
      final repo = OsOfflineRepository();
      final orch = OsOfflineSyncOrchestrator(
        osService: OsMovelService(ifs: fake),
        repo: repo,
      );

      const off = OsOfflineRegistro(
        localId: 'OFF-LINK-02',
        criadoEmIso: '2026-12-01T08:00:00',
        atualizadoEmIso: '2026-12-01T08:30:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        diretriz: '0800 - Cheiro de gás',
        workTypeId: '0800',
        orgCode: 'OCGR',
        site: 'CGR',
        tecnico: TecnicoMovel(
          site: 'CGR',
          orgCode: 'OCGR',
          company: 'MSGAS',
          employeeId: 'FERNANDO',
          resourceId: 'FERNANDO',
          resourceSeq: 300,
        ),
        pontos: {'saida': '08:05', 'chegada': '08:20', 'inicioBo': '08:25', 'fim': '09:00'},
        relatoCampo: 'Atendimento concluído sem vazamento.',
      );
      final osReal = OrdemMovelItem(
        chave: '38950',
        woNo: 38950,
        taskSeq: 215000,
        executionInstanceSeq: 1,
        objstate: 'ASSIGNED',
        woObjstate: 'RELEASED',
        enviadaParaCelular: true,
        titulo: '0800 - Cheiro de gás (Programador)',
        falhaOriginal: '',
        mchCode: '',
        mchDesc: '',
        site: 'CGR',
        orgCode: 'OCGR',
      );

      final res = await orch.vincularESincronizarEmOsReal(
        registro: off,
        osDestino: osReal,
        concluirEmWorkdone: false,
      );

      expect(res.sincronizada, isTrue);
      expect(res.remoteWoNo, 38950);
      // Nunca pode ter criado OS nova!
      expect(chamadas.any((c) => c.contains('NewWorkSet') || c.startsWith('POST MaintEngApp.svc/ActiveSeparateSet')), isFalse);
      // Gravou ErrDescrLo na OS 38950
      expect(chamadas.any((c) => c.startsWith('PATCH ') && c.contains('ActiveSeparateSet(WoNo=38950)')), isTrue);
    });
  });

  group('Segundo plano econômico, Bateria sem restrição & Notificação ao abrir OS', () {
    test('SessionKeepAlive pausa ticks em segundo plano sem pendências e retoma se houver fila ou resumed', () {
      var pendencias = false;
      final ka = SessionKeepAlive(
        deveExecutar: () => true,
        temPendenciasEmSegundoPlano: () => pendencias,
        onPingSessao: () async => true,
      );

      expect(ka.emPrimeiroPlano, isTrue);
      expect(ka.deveExecutarTickPeriodico(), isTrue);

      ka.didChangeAppLifecycleState(AppLifecycleState.paused);
      expect(ka.emPrimeiroPlano, isFalse);
      expect(ka.deveExecutarTickPeriodico(), isFalse);

      pendencias = true;
      expect(ka.deveExecutarTickPeriodico(), isTrue);

      pendencias = false;
      ka.didChangeAppLifecycleState(AppLifecycleState.resumed);
      expect(ka.emPrimeiroPlano, isTrue);
      expect(ka.deveExecutarTickPeriodico(), isTrue);
    });

    test('EnergiaNotificacaoService atualiza banner, tick e notificação nativa ao confirmar OS no IFS10', () async {
      final bridge = _FakeEnergiaBridge();
      final svc = EnergiaNotificacaoService.comBridge(bridge);

      await svc.notificarOsAbertaNoIfs(
        woNo: 38375,
        diretriz: '0800 - Cheiro de Gás',
        veioDoSegundoPlano: true,
      );

      final aviso = svc.avisoTopoNotifier.value;
      expect(aviso, isNotNull);
      expect(aviso!.titulo, 'OS #38375 aberta no IFS10');
      expect(aviso.subtitulo, contains('0800 - Cheiro de Gás'));
      expect(aviso.woNo, 38375);
      expect(aviso.erro, isFalse);
      expect(svc.osConfirmadaNoIfsTick.value, 1);
      expect(svc.ultimoWoConfirmado, 38375);
      expect(bridge.notificacoes.single['titulo'], contains('OS #38375 aberta no IFS10'));

      svc.dispensarAvisoTopo();
      expect(svc.avisoTopoNotifier.value, isNull);
    });

    test('AppSyncRunner confirma OS #38500 no IFS10, dispara notificação no topo e limpa OS provisória', () async {
      SharedPreferences.setMockInitialValues({});
      CofreDispositivoService().resetarParaTestes();

      final bridge = _FakeEnergiaBridge();
      final notifSvc = EnergiaNotificacaoService.comBridge(bridge);
      final fake = FakeIfsGateway(
        usuarioSessao: 'FERNANDO',
        onHttp: (metodo, endpoint, corpo) {
          if (endpoint.contains('CreateNewWork')) {
            return {
              'ok': true,
              'status': 200,
              'json': {'WoNo': 38500, 'TaskSeq': 215100, 'ExecutionInstanceSeq': 1},
              'erro': '',
              'ms': 3,
            };
          }
          if (endpoint.contains('NewWorkSet')) {
            return {'ok': true, 'status': 200, 'json': {'Objkey': 'OBJ-1'}, 'erro': '', 'ms': 2};
          }
          return {'ok': true, 'status': 200, 'json': {'value': const []}, 'erro': '', 'ms': 2};
        },
      );

      final repo = OsOfflineRepository();
      const regOff = OsOfflineRegistro(
        localId: 'OFF-SYNC-01',
        criadoEmIso: '2026-12-01T10:00:00',
        atualizadoEmIso: '2026-12-01T10:00:00',
        modoAbertura: ModoAberturaOs.chamado0800,
        diretriz: '0800 - Cheiro de Gás Rua X',
        site: 'CGR',
        orgCode: 'OCGR',
        workTypeId: '0800',
        tecnico: TecnicoMovel(
          site: 'CGR',
          orgCode: 'OCGR',
          company: 'MSGAS',
          employeeId: 'FERNANDO',
          resourceId: 'FERNANDO',
          resourceSeq: 300,
        ),
      );
      await repo.salvarOuAtualizar(regOff);

      final jobs = <SyncJob>[
        const SyncJob(
          id: 'CRIAR_OFF-SYNC-01',
          idempotencyKey: 'CRIAROS_OFF-SYNC-01',
          tipo: SyncJobTipo.criarOs,
          chaveAlvo: 'OFF-SYNC-01',
          descricaoHumana: 'Criar OS · 0800 - Cheiro de Gás Rua X',
          payload: {
            'localId': 'OFF-SYNC-01',
            'tecnico': {
              'employeeId': 'FERNANDO',
              'resourceId': 'FERNANDO',
              'resourceSeq': 300,
              'company': 'MSGAS',
              'site': 'CGR',
              'orgCode': 'OCGR',
            },
            'diretriz': '0800 - Cheiro de Gás Rua X',
            'workTypeId': '0800',
            'orgCode': 'OCGR',
            'site': 'CGR',
            'errDescrLo': 'Chamado aberto em campo',
            'tarefasDescricao': ['Inspecionar ponto'],
            'enviarParaMeuCelular': true,
            'modo0800': true,
            'modoAcompEmergencial': false,
          },
          criadoEmIso: '2026-12-01T10:00:00',
        ),
      ];

      final runner = AppSyncRunner(
        osService: OsMovelService(ifs: fake),
        cofre: CofreDispositivoService(),
        offlineRepo: repo,
        notificacaoService: notifSvc,
      );
      late final SyncEngine engine;
      engine = SyncEngine(
        carregarJobs: () async => List<SyncJob>.from(jobs),
        salvarJobs: (novos) async {
          jobs
            ..clear()
            ..addAll(novos);
        },
        executarJob: (job) => runner.executar(job, engine),
      );

      final res = await engine.sincronizarPendentes();
      expect(res.okCount, 1);
      expect(res.erroCount, 0);
      expect(await repo.listar(), isEmpty);
      expect(
        CofreDispositivoService().listarHistorico().any((e) => e.tipo == 'OS_CRIADA' && e.referencia == 'OS #38500'),
        isTrue,
      );
      expect(notifSvc.ultimoWoConfirmado, 38500);
      expect(bridge.notificacoes.any((n) => (n['titulo'] as String).contains('OS #38500 aberta no IFS10')), isTrue);
      notifSvc.dispensarAvisoTopo();
    });

    test('Contrato Android/Kotlin/AppShell: permissões de bateria/notificação, canal e zero polling de 22s', () {
      final manifest = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(manifest.contains('android.permission.REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'), isTrue);
      expect(manifest.contains('android.permission.POST_NOTIFICATIONS'), isTrue);

      final helper = File(
        'android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/DevicePowerNotificationHelper.kt',
      );
      expect(helper.existsSync(), isTrue);
      final helperSrc = helper.readAsStringSync();
      expect(helperSrc.contains('ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS'), isTrue);
      expect(helperSrc.contains('NotificationChannel'), isTrue);
      expect(helperSrc.contains('registerDefaultNetworkCallback'), isTrue);

      final mainAct = File(
        'android/app/src/main/kotlin/br/com/msgas/app_ifs_flutter/MainActivity.kt',
      ).readAsStringSync();
      expect(mainAct.contains('obterStatusEnergiaENotificacoes'), isTrue);
      expect(mainAct.contains('solicitarBateriaSemRestricao'), isTrue);
      expect(mainAct.contains('solicitarPermissaoNotificacoes'), isTrue);
      expect(mainAct.contains('mostrarNotificacaoLocal'), isTrue);

      final shellSrc = File('lib/app/app_shell.dart').readAsStringSync();
      expect(shellSrc.contains('Duration(seconds: 22)'), isFalse);
    });
  });
}
