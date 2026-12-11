import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../app/app_sync_runner.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/platform/energia_notificacao_service.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/session_reauth_sheet.dart';
import '../../../core/ui/sync_status_bar.dart';
import '../../../core/widgets/historico_dispositivo_view.dart';
import '../../medidas_rds/data/medidas_rds_service.dart';
import '../data/os_movel_service.dart';
import '../data/os_offline_repository.dart';
import '../data/os_offline_sync_orchestrator.dart';
import '../data/os_queue_repository.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_draft_models.dart';
import '../domain/os_offline_linker.dart';
import '../domain/os_offline_models.dart';
import 'abrir_os_form.dart';
import 'os_movel_card.dart';
import 'os_offline_card.dart';
import 'os_rota_card.dart';

part 'widgets/os_movel_vincular_offline_part.dart';
part 'widgets/os_movel_lista_part.dart';

class OsMovelScreen extends StatefulWidget {
  final int subAba; // 0: Minhas OS, 1: Abrir OS, 2: Histórico
  final bool modoOffline;
  final SyncEngine? syncEngine;
  final VoidCallback? onVoltarMinhasOs;
  final VoidCallback? onSolicitarLogin;

  const OsMovelScreen({
    super.key,
    this.subAba = 0,
    this.modoOffline = false,
    this.syncEngine,
    this.onVoltarMinhasOs,
    this.onSolicitarLogin,
  });

  @override
  State<OsMovelScreen> createState() => _OsMovelScreenState();
}

class _OsMovelScreenState extends State<OsMovelScreen> {
  final OsMovelService _service = OsMovelService();
  final MedidasRdsService _rdsService = MedidasRdsService();
  final CofreDispositivoService _cofre = CofreDispositivoService();
  final OsQueueRepository _queueRepo = OsQueueRepository();
  final OsOfflineRepository _offlineRepo = OsOfflineRepository();
  late final OsOfflineSyncOrchestrator _orchestrator = OsOfflineSyncOrchestrator(
    osService: _service,
    repo: _offlineRepo,
    rdsService: _rdsService,
    cofre: _cofre,
  );
  late final AppSyncRunner _syncRunner = AppSyncRunner(
    osService: _service,
    rdsService: _rdsService,
    cofre: _cofre,
    offlineRepo: _offlineRepo,
  );
  late final SyncEngine _syncEngine = widget.syncEngine ??
      SyncEngine(
        carregarJobs: () async {
          final list = await _cofre.lerSyncJobsBrutos();
          return list.map(SyncJob.fromJson).toList();
        },
        salvarJobs: (jobs) async {
          await _cofre.salvarSyncJobsBrutos(jobs.map((e) => e.toJson()).toList());
        },
        executarJob: (job) => _syncRunner.executar(job, _syncEngine),
      );

  final TextEditingController _buscaCtrl = TextEditingController();
  bool _carregando = true;
  String? _erro;
  String _aba = 'celular';
  String _aberta = '';
  String _filtroTexto = '';
  TecnicoMovel? _tecnico;
  List<OrdemMovelItem> _itens = [];
  List<OsOfflineRegistro> _osOffline = [];
  List<String> _ordem = [];
  Set<int> _wosCriadasNoApp = {};
  final Map<String, Map<String, dynamic>> _rascunhos = {};
  Timer? _debounceSalvar;

  bool _exibindoCacheOffline = false;
  bool _sessaoExpirada = false;
  bool _sincronizandoTudo = false;
  String? _syncingOfflineId;
  String? _cacheAtualizadoIso;

  @override
  void initState() {
    super.initState();
    _cofre.versaoDadosNotifier.addListener(_onCofreAtualizado);
    EnergiaNotificacaoService().osConfirmadaNoIfsTick.addListener(_onOsConfirmadaNoIfs);
    _carregar();
  }

  @override
  void didUpdateWidget(covariant OsMovelScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.modoOffline && !widget.modoOffline) {
      _carregar();
    }
  }

  @override
  void dispose() {
    EnergiaNotificacaoService().osConfirmadaNoIfsTick.removeListener(_onOsConfirmadaNoIfs);
    _cofre.versaoDadosNotifier.removeListener(_onCofreAtualizado);
    _debounceSalvar?.cancel();
    _buscaCtrl.dispose();
    super.dispose();
  }

  void _onOsConfirmadaNoIfs() {
    if (!mounted) return;
    final wo = EnergiaNotificacaoService().ultimoWoConfirmado;
    if (wo != null && wo > 0 && _aberta.startsWith('OFF')) {
      setState(() => _aberta = '$wo');
    }
    unawaited(_carregar());
  }

  void _onCofreAtualizado() {
    if (!mounted) return;
    final criadasCofre = _cofre.osCriadasApp;
    final ordemCofre = _cofre.osOrdem;
    if (criadasCofre.length != _wosCriadasNoApp.length ||
        ordemCofre.length != _ordem.length) {
      setState(() {
        _wosCriadasNoApp = criadasCofre;
        _ordem = ordemCofre;
      });
    }
  }

  Future<void> _registrarWoCriadaNoApp(int woNo) async {
    if (woNo <= 0) return;
    _wosCriadasNoApp.add(woNo);
    await _cofre.registrarOsCriadaNoApp(woNo);
  }

  Set<int> _wosEmRetornoBase() {
    final out = <int>{};
    for (final e in _rascunhos.entries) {
      final wo = int.tryParse(e.key) ?? 0;
      final ret = e.value['retornoBase'];
      if (wo > 0 && ret is Map && ret['ativo'] == true) {
        out.add(wo);
      }
    }
    return out;
  }

  void _aplicarConclusoesPendentesLocais(List<OrdemMovelItem> lista) {
    final wosRetorno = _wosEmRetornoBase();
    final wosConcluidas = <int>{};
    final tasksRotaConcluidas = <int, Set<int>>{};
    for (final job in _syncEngine.state.value.jobs) {
      if (job.status == SyncJobStatus.erroRegra) continue;
      if (job.tipo == SyncJobTipo.osMovelConcluir) {
        final itemMap = job.payload['item'];
        final rawWo = (itemMap is Map ? itemMap['woNo'] : null) ??
            job.payload['woNo'] ??
            job.chaveAlvo.replaceFirst('WO_', '');
        final woNo = int.tryParse('$rawWo') ?? 0;
        if (woNo > 0) wosConcluidas.add(woNo);
      } else if (job.tipo == SyncJobTipo.rotaConcluirEstacao) {
        final woNo = int.tryParse('${job.payload['woNo'] ?? job.chaveAlvo.replaceFirst('WO_', '')}') ?? 0;
        final taskSeq = int.tryParse('${job.payload['taskSeq'] ?? 0}') ?? 0;
        if (woNo > 0 && taskSeq > 0) {
          tasksRotaConcluidas.putIfAbsent(woNo, () => <int>{}).add(taskSeq);
        }
      }
    }
    if (wosConcluidas.isEmpty && tasksRotaConcluidas.isEmpty) return;
    for (final it in lista) {
      final tasksOff = tasksRotaConcluidas[it.woNo];
      final rotaTodaConcluida = tasksOff != null &&
          it.atribuicoes.isNotEmpty &&
          it.atribuicoes.every(
            (a) => kEstadosFinaisExec.contains(a.objstate.trim().toUpperCase()) || tasksOff.contains(a.taskSeq),
          );
      if ((wosConcluidas.contains(it.woNo) || rotaTodaConcluida) &&
          !wosRetorno.contains(it.woNo)) {
        it.woObjstate = 'WORKDONE';
        it.objstate = 'COMPLETED';
      }
    }
  }

  Future<void> _carregar({bool forcarDetalhes = false}) async {
    if (_itens.isEmpty) {
      setState(() {
        _carregando = true;
        _erro = null;
      });
    } else {
      _erro = null;
    }
    try {
      await _cofre.inicializarERestaurar();
      await _syncEngine.inicializar();
      final ordemSalva = _cofre.osOrdem;
      final criadasSet = _cofre.osCriadasApp;
      _restaurarRascunhosDoMapa(_cofre.osRascunhos);
      final offList = await _offlineRepo.listar();
      final usuarioSessao = IfsClient().usuarioSessao.trim().toUpperCase();

      if (widget.modoOffline || !IfsClient().temCookies) {
        final snap = await _queueRepo.lerUltimoSnapshot(usuarioEsperado: usuarioSessao);
        final cacheOrdens = List<OrdemMovelItem>.from(snap?.ordens ?? const <OrdemMovelItem>[]);
        _aplicarConclusoesPendentesLocais(cacheOrdens);
        if (!mounted) return;
        setState(() {
          _tecnico = snap?.tecnico ?? _tecnico ?? _queueRepo.criarTecnicoFallbackLocal();
          _itens = cacheOrdens;
          _cacheAtualizadoIso = snap?.atualizadoEmIso;
          _osOffline = offList;
          _ordem = ordemSalva;
          _wosCriadasNoApp = criadasSet;
          _exibindoCacheOffline = true;
          _sessaoExpirada = false;
          _carregando = false;
        });
        return;
      }

      final snapInicial = await _queueRepo.lerUltimoSnapshot(usuarioEsperado: usuarioSessao);
      if (snapInicial != null && _itens.isEmpty && snapInicial.ordens.isNotEmpty && mounted) {
        final preOrdens = List<OrdemMovelItem>.from(snapInicial.ordens);
        _aplicarConclusoesPendentesLocais(preOrdens);
        setState(() {
          _tecnico = snapInicial.tecnico;
          _itens = preOrdens;
          _cacheAtualizadoIso = snapInicial.atualizadoEmIso;
          _osOffline = offList;
          _ordem = ordemSalva;
          _wosCriadasNoApp = criadasSet;
          _carregando = false;
        });
      }

      final tec = await _service.identificarTecnicoLogado(forcarRefresh: forcarDetalhes);
      final lista = await _service.listarAtribuicoesMoveis(
        tec,
        cacheAnterior: snapInicial?.ordens ?? _itens,
        ignorarCacheDelta: forcarDetalhes,
      );
      _aplicarConclusoesPendentesLocais(lista);
      await _queueRepo.salvarSnapshot(tecnico: tec, ordens: lista);

      final trocouUsuario = _tecnico != null &&
          _tecnico!.resourceId.trim().toUpperCase() != tec.resourceId.trim().toUpperCase() &&
          _tecnico!.employeeId.trim().toUpperCase() != tec.employeeId.trim().toUpperCase();
      if (!mounted) return;
      if (trocouUsuario || (_aberta.isNotEmpty && !lista.any((o) => o.chave == _aberta))) {
        _aberta = '';
      }
      setState(() {
        _tecnico = tec;
        _ordem = ordemSalva;
        _wosCriadasNoApp = criadasSet;
        _itens = lista;
        _osOffline = offList;
        _exibindoCacheOffline = false;
        _sessaoExpirada = false;
        _cacheAtualizadoIso = DateTime.now().toIso8601String();
        if (_aberta.isEmpty && lista.length == 1 && offList.isEmpty) {
          _aberta = lista.first.chave;
          _carregarTarefas(lista.first);
        }
        _carregando = false;
      });
    } catch (e) {
      final cls = e is IfsError ? e : classificarErroIfs(status: 0, erro: e.toString());
      AppLogger.i.warn('OsMovelScreen', 'Usando cache local após erro no IFS', erro: cls.message);
      final usuarioSessao = IfsClient().usuarioSessao.trim().toUpperCase();
      final snap = await _queueRepo.lerUltimoSnapshot(usuarioEsperado: usuarioSessao);
      final offList = await _offlineRepo.listar();
      final itensMesmoUsuario = usuarioSessao.isEmpty ||
          _tecnico == null ||
          _tecnico!.resourceId.trim().toUpperCase() == usuarioSessao ||
          _tecnico!.employeeId.trim().toUpperCase() == usuarioSessao;
      final cacheOrdens = List<OrdemMovelItem>.from(
        snap?.ordens ?? (itensMesmoUsuario ? _itens : const <OrdemMovelItem>[]),
      );
      _aplicarConclusoesPendentesLocais(cacheOrdens);
      if (!mounted) return;
      setState(() {
        _tecnico = snap?.tecnico ?? _tecnico ?? _queueRepo.criarTecnicoFallbackLocal();
        _itens = cacheOrdens;
        _cacheAtualizadoIso = snap?.atualizadoEmIso;
        _osOffline = offList;
        _ordem = _cofre.osOrdem;
        _wosCriadasNoApp = _cofre.osCriadasApp;
        _exibindoCacheOffline = true;
        _sessaoExpirada = cls.kind == IfsErrorKind.sessionExpired;
        _erro = null; // Nunca trava a tela quando cair servidor/login!
        _carregando = false;
      });
    }
  }

  Future<void> _reconectarOuAutenticar() async {
    await IfsClient().restaurarSessaoPersistida();
    final chk = await IfsClient().verificarSessaoDetalhada();
    if (!mounted) return;
    if (chk['estado'] == 'ok') {
      _msg('✅ Sessão restaurada! Atualizando OS...');
      await _carregar();
      return;
    }
    final res = await exibirSheetReautenticacaoIfs(
      context,
      gateway: IfsClient(),
      usuarioSugerido: _tecnico?.resourceId ?? _cofre.obterUsuarioSessaoAtual(),
      onAbrirTelaOficial: widget.onSolicitarLogin,
    );
    if (res == true && mounted) {
      await _carregar();
    }
  }

  Future<void> _sincronizarTudo({String? apenasOfflineId}) async {
    if (_sincronizandoTudo) return;

    var sessaoOk = IfsClient().temCookies;
    if (sessaoOk) {
      final chk = await IfsClient().verificarSessaoDetalhada();
      sessaoOk = chk['estado'] == 'ok';
    }
    if (!sessaoOk && mounted) {
      final res = await exibirSheetReautenticacaoIfs(
        context,
        gateway: IfsClient(),
        usuarioSugerido: _tecnico?.resourceId ?? _cofre.obterUsuarioSessaoAtual(),
        onAbrirTelaOficial: widget.onSolicitarLogin,
      );
      if (res != true) {
        _msg('Conecte-se ao IFS10 para sincronizar suas OS pendentes.');
        return;
      }
    }

    setState(() {
      _sincronizandoTudo = true;
      _syncingOfflineId = apenasOfflineId;
    });

    var okOff = 0;
    var falhaMsg = '';
    var parouPorSessao = false;
    var parouPorRede = false;

    try {
      final tecOnline = await _service.identificarTecnicoLogado();
      final alvos = apenasOfflineId != null
          ? _osOffline.where((o) => o.localId == apenasOfflineId).toList()
          : List<OsOfflineRegistro>.from(_osOffline);

      for (final off in alvos) {
        if (mounted) setState(() => _syncingOfflineId = off.localId);
        final res = await _orchestrator.sincronizarUma(
          off,
          tecnicoOnline: tecOnline,
          aoAtualizarProgresso: (atualizado) {
            if (!mounted) return;
            final idx = _osOffline.indexWhere((x) => x.localId == atualizado.localId);
            if (idx >= 0) {
              setState(() => _osOffline[idx] = atualizado);
            }
          },
        );
        if (res.sincronizada) {
          okOff++;
          final woCriada = res.remoteWoNo ?? 0;
          if (woCriada > 0) {
            await _syncEngine.removerPorAlvo(off.localId);
            unawaited(
              EnergiaNotificacaoService().notificarOsAbertaNoIfs(
                woNo: woCriada,
                diretriz: off.diretriz,
                veioDoSegundoPlano: false,
              ),
            );
          }
        } else {
          falhaMsg = res.mensagem;
          parouPorSessao = res.interrompidaSessao;
          parouPorRede = res.interrompidaRede;
          if (parouPorSessao || parouPorRede) break;
        }
      }

      var okJobs = 0;
      if (apenasOfflineId == null && !parouPorSessao && !parouPorRede) {
        final batch = await _syncEngine.sincronizarPendentes();
        okJobs = batch.okCount;
        if (batch.erros.isNotEmpty && falhaMsg.isEmpty) {
          falhaMsg = batch.erros.first;
        }
        parouPorSessao = parouPorSessao || batch.interrompidoPorSessao;
      }

      await _carregar();
      if (!mounted) return;
      if (falhaMsg.isNotEmpty) {
        _msg('⚠️ $falhaMsg');
      } else {
        _msg('✅ Sincronização concluída ($okOff OS Offline, $okJobs ação(ões))!');
      }
      if (parouPorSessao) {
        setState(() => _sessaoExpirada = true);
      }
    } catch (e) {
      if (mounted) {
        _msg('❌ Falha na sincronização: ${limparPrefixoException(e.toString())}');
      }
    } finally {
      if (mounted) {
        setState(() {
          _sincronizandoTudo = false;
          _syncingOfflineId = null;
        });
      }
    }
  }

  void _restaurarRascunhosDoMapa(Map<String, Map<String, dynamic>> decoded) {
    for (final entry in decoded.entries) {
      final restaurado = OsDraft.fromMap(entry.value).toRuntimeMap();
      final atual = _rascunhos[entry.key];
      if (atual != null && scoreRascunhoOs(atual) > scoreRascunhoOs(restaurado)) {
        continue;
      }
      _rascunhos[entry.key] = restaurado;
    }
  }

  void _agendarSalvarRascunhos() {
    _debounceSalvar?.cancel();
    _debounceSalvar = Timer(const Duration(milliseconds: 300), _salvarRascunhosAgora);
  }

  Future<void> _salvarRascunhosAgora() async {
    try {
      final agora = DateTime.now();
      final serializavel = <String, Map<String, dynamic>>{
        for (final entry in _rascunhos.entries)
          entry.key: OsDraft.fromMap(entry.value).toStorageJson(atualizadoEm: agora),
      };
      await _cofre.salvarOsRascunhos(serializavel, imediato: true);
    } catch (e) {
      AppLogger.i.warn('OsMovelScreen', 'Falha ao persistir rascunhos locais', erro: e);
    }
  }

  Map<String, dynamic> _garantirCamposRotaNoRascunho(Map<String, dynamic> r) {
    r.putIfAbsent('rotaEstados', () => <String, String>{});
    r.putIfAbsent('rotaEstadosAntesPausa', () => <String, String>{});
    r.putIfAbsent('rdsValoresPorTask', () => <String, Map<String, dynamic>>{});
    r.putIfAbsent('falhasTarefas', () => <String, List<String>>{});
    r.putIfAbsent('fotosTarefas', () => <String, List<FotoMovelAnexada>>{});
    r.putIfAbsent('tipoServicoOverride', () => '');
    r.putIfAbsent('retornoBase', () => <String, dynamic>{});
    return r;
  }

  Map<String, dynamic> _rascunhoDe(OrdemMovelItem it) {
    final existente = _rascunhos[it.chave];
    if (existente != null) {
      if ((existente['tecnicoNome'] ?? '').toString().isEmpty) {
        existente['tecnicoNome'] = _tecnico?.resourceId ?? '';
      }
      existente.putIfAbsent('pontosNaoTem', () => <String, bool>{});
      existente.putIfAbsent('pontosBatidos', () => <String, String>{});
      existente.putIfAbsent('pontosEditadosManual', () => <String, bool>{});
      existente.putIfAbsent('ultimoTextoEnviado', () => '');
      existente.putIfAbsent('faltantes', () => <String>{});
      return _garantirCamposRotaNoRascunho(existente);
    }
    final extraido = extrairRascunhoDeFalhaOriginal(
      it.falhaOriginal,
      fallbackTecnico: _tecnico?.resourceId ?? '',
      fallbackEndereco: it.mchDesc.isNotEmpty ? it.mchDesc : it.mchCode,
    );
    if (extraido != null) {
      extraido.putIfAbsent('pontosBatidos', () => <String, String>{});
      extraido.putIfAbsent('pontosEditadosManual', () => <String, bool>{});
      extraido.putIfAbsent('ultimoTextoEnviado', () => '');
      _rascunhos[it.chave] = _garantirCamposRotaNoRascunho(extraido);
      return extraido;
    }
    final det = detectarTipoAtendimentoInicial(it.titulo, it.falhaOriginal);
    final texto = '${it.titulo} ${it.falhaOriginal}'.toLowerCase();
    String ocorInicial = '';
    for (final oc in kOcorrencias0800) {
      if (oc.toLowerCase() != 'outros' && texto.contains(oc.toLowerCase())) {
        ocorInicial = oc;
        break;
      }
    }
    final novo = {
      'tecnicoNome': _tecnico?.resourceId ?? '',
      'pontos': <String, String>{},
      'pontosNaoTem': <String, bool>{},
      'pontosBatidos': <String, String>{},
      'pontosEditadosManual': <String, bool>{},
      'fotos': <FotoMovelAnexada>[],
      'is0800': det.is0800,
      'isAcomp': det.isAcomp,
      'dados0800': <String, dynamic>{
        'data': DateTime.now().toIso8601String().substring(0, 10),
        'local': {'CGR', 'TLG', 'CRB'}.contains(it.site.toUpperCase()) ? it.site.toUpperCase() : 'CGR',
        if (ocorInicial.isNotEmpty) 'ocorrencia': ocorInicial,
      },
      'dadosAcomp': <String, dynamic>{
        'data': DateTime.now().toIso8601String().substring(0, 10),
        'endereco': it.mchDesc.isNotEmpty ? it.mchDesc : it.mchCode,
        'situacao': 'Acompanhamento',
        'tipoManut': 'ACOMP',
        'estagio': 'S_DANO',
      },
      'relatoCampo': '',
      'semRelato': false,
      'ultimoTextoEnviado': '',
      'rotaEstados': <String, String>{},
      'rotaEstadosAntesPausa': <String, String>{},
      'rdsValoresPorTask': <String, Map<String, dynamic>>{},
      'falhasTarefas': <String, List<String>>{},
      'fotosTarefas': <String, List<FotoMovelAnexada>>{},
      'tipoServicoOverride': '',
      'retornoBase': <String, dynamic>{},
      'faltantes': <String>{},
    };
    _rascunhos[it.chave] = novo;
    return novo;
  }

  bool _temRascunhoEmAndamento(OrdemMovelItem it) {
    final r = _rascunhos[it.chave];
    if (r == null) return false;
    return OsDraft.fromMap(r).temAndamento;
  }

  Future<void> _carregarTarefas(OrdemMovelItem it, {bool forcar = false}) async {
    if (it.tarefas != null && !forcar) return;
    try {
      final t = await _service.listarTarefasDaOS(it.woNo);
      if (mounted) setState(() => it.tarefas = t);
    } on Object catch (e) {
      AppLogger.i.debug('OsMovelScreen', 'Fallback acionado', erro: e);
      if (mounted) setState(() => it.tarefas = []);
    }
  }

  void _msg(String s) {
    if (!mounted) return;
    final c = FieldOpsColors.of(context);
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.isDark ? const Color(0xFF0F2540) : c.heroGradStart,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: c.accent, width: 1),
        ),
        content: Text(s, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600, fontSize: 12.5)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _atualizarUi(VoidCallback fn) {
    if (mounted) setState(fn);
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);

    // Histórico do dispositivo fica sempre acessível offline, mesmo se falhar a sincronização IFS.
    if (widget.subAba == 2) {
      return const HistoricoDispositivoView(modulo: 'os_movel');
    }

    if (_carregando) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CircularProgressIndicator(color: c.accent),
            const SizedBox(height: 12),
            Text(
              'Sincronizando fila móvel com o IFS10...',
              style: TextStyle(fontSize: 12.5, color: c.textSecondary),
            ),
          ],
        ),
      );
    }
    if (_erro != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: c.danger.withOpacity(0.5)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_tethering_error_rounded, color: c.danger, size: 42),
                const SizedBox(height: 10),
                Text(
                  'Não foi possível carregar suas OS',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c.textPrimary),
                ),
                const SizedBox(height: 6),
                Text(_erro!, textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: c.textSecondary)),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _carregar,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Tentar novamente'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    if (widget.subAba == 1) {
      return AbrirOsForm(
        tecnico: _tecnico,
        service: _service,
        syncEngine: _syncEngine,
        modoOffline: _exibindoCacheOffline || widget.modoOffline,
        onMsg: _msg,
        onOsCriada: (_) {},
        onOsOfflineCriada: (reg) async {
          final offList = await _offlineRepo.listar();
          widget.onVoltarMinhasOs?.call();
          if (mounted) {
            setState(() {
              _osOffline = offList;
              _aba = 'celular';
              _aberta = reg.localId;
            });
          }
        },
        onOsCriadaComContexto: (woNo, modo, obsInicial, situacaoAcomp) async {
          await _registrarWoCriadaNoApp(woNo);
          if (woNo > 0 && modo == ModoAberturaOs.acompEmergencial) {
            final hojeYmd = DateTime.now().toIso8601String().substring(0, 10);
            final site = (_tecnico?.site.isNotEmpty == true) ? _tecnico!.site.toUpperCase() : 'CGR';
            _rascunhos['$woNo'] = {
              'tecnicoNome': _tecnico?.resourceId ?? '',
              'pontos': <String, String>{},
              'pontosNaoTem': <String, bool>{},
              'pontosBatidos': <String, String>{},
              'pontosEditadosManual': <String, bool>{},
              'fotos': <FotoMovelAnexada>[],
              'is0800': false,
              'isAcomp': true,
              'dados0800': <String, dynamic>{
                'data': hojeYmd,
                'local': {'CGR', 'TLG', 'CRB'}.contains(site) ? site : 'CGR',
              },
              'dadosAcomp': <String, dynamic>{
                'data': hojeYmd,
                'endereco': obsInicial,
                'situacao': situacaoAcomp.isNotEmpty ? situacaoAcomp : 'Acompanhamento',
                'tipoManut': 'ACOMP',
                'estagio': 'S_DANO',
              },
              'relatoCampo': '',
              'semRelato': false,
              'ultimoTextoEnviado': '',
              'faltantes': <String>{},
            };
            await _salvarRascunhosAgora();
          }
          widget.onVoltarMinhasOs?.call();
          if (mounted) {
            setState(() {
              _aba = 'celular';
              if (woNo > 0) _aberta = '$woNo';
            });
          }
          await _carregar();
        },
      );
    }

    return _buildListaFila(context, c);
  }
}
