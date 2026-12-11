import 'dart:async';
import '../../../core/logging/app_logger.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/platform/energia_notificacao_service.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/sync/sync_engine.dart';
import '../../../core/sync/sync_job.dart';
import '../../../core/theme/app_theme.dart';
import '../data/os_movel_service.dart';
import '../data/os_offline_repository.dart';
import '../data/os_queue_repository.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_offline_models.dart';

class AbrirOsForm extends StatefulWidget {
  final TecnicoMovel? tecnico;
  final OsMovelService service;
  final SyncEngine? syncEngine;
  final bool modoOffline;
  final ValueChanged<int> onOsCriada;
  final Future<void> Function(
    int woNo,
    ModoAberturaOs modo,
    String obsInicial,
    String situacaoAcomp,
  )? onOsCriadaComContexto;
  final Future<void> Function(OsOfflineRegistro reg)? onOsOfflineCriada;
  final ValueChanged<String> onMsg;

  const AbrirOsForm({
    super.key,
    required this.tecnico,
    required this.service,
    this.syncEngine,
    this.modoOffline = false,
    required this.onOsCriada,
    this.onOsCriadaComContexto,
    this.onOsOfflineCriada,
    required this.onMsg,
  });

  @override
  State<AbrirOsForm> createState() => _AbrirOsFormState();
}

class _AbrirOsFormState extends State<AbrirOsForm> {
  static const List<(String, IconData)> _atalhos0800 = [
    ('Cheiro de Gás', Icons.air_rounded),
    ('Vazamento de Gás', Icons.warning_amber_rounded),
    ('Falta de Gás', Icons.block_rounded),
    ('Pressão alterada', Icons.speed_rounded),
    ('Solic. Acompanhamento', Icons.construction_rounded),
    ('Incêndio', Icons.local_fire_department_rounded),
    ('Outro', Icons.edit_note_rounded),
  ];

  static const List<(String, IconData)> _atalhosAcomp = [
    ('Acompanhamento', Icons.construction_rounded),
    ('Ligação de Água', Icons.water_drop_rounded),
    ('Reparo de rede de água', Icons.plumbing_rounded),
    ('Obra de terceiros', Icons.engineering_rounded),
  ];

  ModoAberturaOs _modo = ModoAberturaOs.chamado0800;
  bool get _modo0800 => _modo == ModoAberturaOs.chamado0800;
  bool get _modoAcomp => _modo == ModoAberturaOs.acompEmergencial;

  String _workTypeId = '0800';
  String _orgCode = 'OCGR';
  bool _enviarParaMeuCelular = true;
  bool _baterPrimeiroPontoAuto = true;
  bool _atalhoOutro0800 = false;
  bool _enviando = false;
  bool _tarefa1EditadaManual = false;
  List<({String id, String label})> _tiposServico = kTiposServicoIfsPadrao;
  List<({String orgCode, String label})> _orgsManut = kOrgsManutIfsPadrao
      .where((o) => o.site == 'CGR')
      .map((o) => (orgCode: o.orgCode, label: o.label))
      .toList();

  final TextEditingController _diretrizCtrl = TextEditingController();
  final FocusNode _diretrizFocus = FocusNode();
  final TextEditingController _obsCtrl = TextEditingController();
  final List<TextEditingController> _tarefasCtrls = [TextEditingController()];

  @override
  void initState() {
    super.initState();
    final siteTec = (widget.tecnico?.site ?? 'CGR').trim().toUpperCase();
    final orgTec = widget.tecnico?.orgCode.trim().toUpperCase() ?? '';
    final doSite = kOrgsManutIfsPadrao
        .where((o) => o.site == (siteTec.isNotEmpty ? siteTec : 'CGR'))
        .map((o) => (orgCode: o.orgCode, label: o.label))
        .toList();
    if (doSite.isNotEmpty) {
      _orgsManut = doSite;
    }
    if (orgTec.isNotEmpty && orgTec != 'CGR') {
      _orgCode = orgTec;
    } else if (siteTec == 'TLG') {
      _orgCode = 'TLG-OP';
    } else if (siteTec == 'CRB') {
      _orgCode = 'CRB';
    }
    _diretrizCtrl.addListener(_sincronizarPrimeiraTarefa);
    CofreDispositivoService().lerPrimeiroPontoAutomatico(padrao: true).then((ativo) {
      if (mounted) setState(() => _baterPrimeiroPontoAuto = ativo);
    });
    _carregarListasOficiais(siteTec.isNotEmpty ? siteTec : 'CGR');
  }

  Future<void> _carregarListasOficiais(String site) async {
    try {
      final results = await Future.wait([
        widget.service.listarTiposServicoOficiaisIfs(),
        widget.service.listarOrgsManutencaoIfs(site: site),
      ]);
      if (!mounted) return;
      final tipos = results[0] as List<({String id, String label})>;
      final orgs = results[1] as List<({String orgCode, String label})>;
      setState(() {
        if (tipos.isNotEmpty) {
          _tiposServico = tipos;
          if (!_tiposServico.any((t) => t.id == _workTypeId)) {
            _workTypeId = _modo0800 ? '0800' : (_modoAcomp ? 'ACOMP' : 'CONP');
          }
        }
        if (orgs.isNotEmpty) {
          _orgsManut = orgs;
          if (!_orgsManut.any((o) => o.orgCode == _orgCode)) {
            _orgCode = _orgsManut.first.orgCode;
          }
        }
      });
    } on Object catch (e) { AppLogger.i.debug('AbrirOsForm', 'Fallback em operação opcional', erro: e); }
  }

  void _sincronizarPrimeiraTarefa() {
    if (!_tarefa1EditadaManual && _tarefasCtrls.isNotEmpty) {
      final preview = formatarDiretrizNovaOs(
        _diretrizCtrl.text,
        modo0800: _modo0800,
        modoAcompEmergencial: _modoAcomp,
      );
      if (_tarefasCtrls[0].text != preview) {
        _tarefasCtrls[0].text = preview;
      }
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _diretrizCtrl.removeListener(_sincronizarPrimeiraTarefa);
    _diretrizCtrl.dispose();
    _diretrizFocus.dispose();
    _obsCtrl.dispose();
    for (final c in _tarefasCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  void _alternarModo(ModoAberturaOs novoModo) {
    HapticFeedback.selectionClick();
    setState(() {
      _modo = novoModo;
      _atalhoOutro0800 = false;
      if (novoModo == ModoAberturaOs.chamado0800) {
        _workTypeId = '0800';
      } else if (novoModo == ModoAberturaOs.acompEmergencial) {
        _workTypeId = 'ACOMP';
      } else {
        _workTypeId = 'CONP';
      }
    });
    _sincronizarPrimeiraTarefa();
  }

  void _adicionarTarefa() {
    HapticFeedback.lightImpact();
    setState(() {
      _tarefasCtrls.add(TextEditingController());
    });
  }

  void _removerTarefa(int index) {
    if (_tarefasCtrls.length <= 1 || index <= 0) return;
    setState(() {
      final removida = _tarefasCtrls.removeAt(index);
      removida.dispose();
    });
  }

  OsOfflineRegistro _construirRegistroOffline({
    required TecnicoMovel tec,
    required String diretrizFinal,
    required List<String> tarefas,
    required String obsIni,
    required String situacaoAcomp,
    Map<String, String> pontos = const {},
  }) {
    final agoraIso = DateTime.now().toIso8601String();
    final hojeYmd = agoraIso.substring(0, 10);
    final site = (tec.site.trim().isNotEmpty) ? tec.site.trim().toUpperCase() : 'CGR';
    return OsOfflineRegistro(
      localId: OsOfflineRegistro.gerarIdLocal(),
      criadoEmIso: agoraIso,
      atualizadoEmIso: agoraIso,
      modoAbertura: _modo,
      diretriz: diretrizFinal,
      workTypeId: _workTypeId,
      orgCode: _orgCode,
      site: site,
      obsInicial: obsIni,
      situacaoAcomp: situacaoAcomp,
      priorityId: _modoAcomp ? '2' : '',
      enviarParaMeuCelular: _enviarParaMeuCelular,
      tecnico: tec,
      dados0800: {
        'data': hojeYmd,
        'local': {'CGR', 'TLG', 'CRB'}.contains(site) ? site : 'CGR',
      },
      dadosAcomp: {
        'data': hojeYmd,
        'endereco': obsIni,
        'situacao': situacaoAcomp,
        'tipoManut': 'ACOMP',
        'estagio': 'S_DANO',
      },
      pontos: pontos,
      tarefas: [
        for (var i = 0; i < tarefas.length; i++)
          TarefaOfflineLocal(
            localId: 'TAR_${i + 1}',
            orderNo: (i + 1) * 10,
            description: tarefas[i],
          ),
      ],
    );
  }

  Future<void> _salvarComoOsOffline({
    required TecnicoMovel tec,
    required String diretrizFinal,
    required List<String> tarefas,
    required String obsIni,
    required String situacaoAcomp,
    required String motivoAviso,
    Map<String, String> pontos = const {},
  }) async {
    final reg = _construirRegistroOffline(
      tec: tec,
      diretrizFinal: diretrizFinal,
      tarefas: tarefas,
      obsIni: obsIni,
      situacaoAcomp: situacaoAcomp,
      pontos: pontos,
    );
    await OsOfflineRepository().salvarOuAtualizar(reg);
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_OFFLINE_CRIADA',
      titulo: diretrizFinal,
      subtitulo: '${_workTypeId.isEmpty ? 'Geral' : _workTypeId} · $motivoAviso',
      status: 'pendente',
      referencia: reg.localId,
      usuarioOverride: tec.resourceId,
      detalhes: {
        'localId': reg.localId,
        'workTypeId': _workTypeId,
        'orgCode': _orgCode,
        'site': tec.site,
        'tarefas': tarefas,
      },
    );
    if (!mounted) return;
    await HapticFeedback.mediumImpact();
    widget.onMsg('⚡ ${reg.localId} salva como OS OFFLINE ($motivoAviso)!');
    _diretrizCtrl.clear();
    _obsCtrl.clear();
    _atalhoOutro0800 = false;
    _tarefa1EditadaManual = false;
    while (_tarefasCtrls.length > 1) {
      _tarefasCtrls.removeLast().dispose();
    }
    _tarefasCtrls[0].clear();
    if (widget.onOsOfflineCriada != null) {
      await widget.onOsOfflineCriada!(reg);
    } else {
      widget.onOsCriada(0);
    }
  }

  Future<void> _enviar() async {
    final tec = widget.tecnico ?? OsQueueRepository().criarTecnicoFallbackLocal();
    final erroDir = validarDiretrizOs(
      _diretrizCtrl.text,
      modo0800: _modo0800,
      modoAcompEmergencial: _modoAcomp,
      exigiuOutro0800: _modo0800 && _atalhoOutro0800,
    );
    if (erroDir != null) {
      widget.onMsg(erroDir);
      if (_modo0800 && _atalhoOutro0800) {
        _diretrizFocus.requestFocus();
      }
      return;
    }
    final diretrizFinal = formatarDiretrizNovaOs(
      _diretrizCtrl.text,
      modo0800: _modo0800,
      modoAcompEmergencial: _modoAcomp,
    );
    final tarefas = _tarefasCtrls
        .map((c) => c.text.trim())
        .where((s) => s.isNotEmpty)
        .toList();
    if (tarefas.isEmpty) {
      tarefas.add(diretrizFinal);
    }

    final obsIni = _obsCtrl.text.trim();
    var situacaoAcomp = 'Acompanhamento';
    final dirLower = _diretrizCtrl.text.trim().toLowerCase();
    for (final s in kSituacoesAcomp) {
      if (dirLower.contains(s.toLowerCase())) {
        situacaoAcomp = s;
        break;
      }
    }

    final ativarPontoAuto = _enviarParaMeuCelular && _baterPrimeiroPontoAuto;
    final agora = DateTime.now();
    final horaSaidaAuto =
        '${agora.hour.toString().padLeft(2, '0')}:${agora.minute.toString().padLeft(2, '0')}';
    final timestampSaidaAutoIso = agora.toIso8601String();
    final pontosIniciais = ativarPontoAuto ? <String, String>{'saida': horaSaidaAuto} : const <String, String>{};

    unawaited(EnergiaNotificacaoService().solicitarPermissaoNotificacoes(abrirConfigSeNegado: false));
    setState(() => _enviando = true);
    try {
      if (widget.modoOffline || !IfsClient().temCookies || tec.resourceSeq <= 0) {
        await _salvarComoOsOffline(
          tec: tec,
          diretrizFinal: diretrizFinal,
          tarefas: tarefas,
          obsIni: obsIni,
          situacaoAcomp: situacaoAcomp,
          motivoAviso: 'Modo Offline',
          pontos: pontosIniciais,
        );
        return;
      }

      // Modo Otimista: aparece imediatamente para o técnico e cria no IFS10 em segundo plano
      if (widget.syncEngine != null) {
        final reg = _construirRegistroOffline(
          tec: tec,
          diretrizFinal: diretrizFinal,
          tarefas: tarefas,
          obsIni: obsIni,
          situacaoAcomp: situacaoAcomp,
          pontos: pontosIniciais,
        );
        await OsOfflineRepository().salvarOuAtualizar(reg);
        await widget.syncEngine!.enfileirar(
          SyncJob(
            id: 'CRIAR_${reg.localId}',
            idempotencyKey: 'CRIAROS_${reg.localId}',
            tipo: SyncJobTipo.criarOs,
            chaveAlvo: reg.localId,
            descricaoHumana: 'Criar OS · $diretrizFinal',
            payload: {
              'localId': reg.localId,
              'tecnico': {
                'employeeId': tec.employeeId,
                'resourceId': tec.resourceId,
                'resourceSeq': tec.resourceSeq,
                'company': tec.company,
                'site': tec.site,
                'orgCode': tec.orgCode,
              },
              'diretriz': diretrizFinal,
              'workTypeId': _workTypeId,
              'orgCode': _orgCode,
              'site': tec.site,
              'errDescrLo': obsIni,
              'priorityId': _modoAcomp ? '2' : '',
              'tarefasDescricao': tarefas,
              'enviarParaMeuCelular': _enviarParaMeuCelular,
              'modo0800': _modo0800,
              'modoAcompEmergencial': _modoAcomp,
              'modoAbertura': _modo.name,
              'situacaoAcomp': situacaoAcomp,
              'baterPrimeiroPontoAuto': ativarPontoAuto,
              if (ativarPontoAuto) 'horaSaidaAuto': horaSaidaAuto,
              if (ativarPontoAuto) 'timestampSaidaAutoIso': timestampSaidaAutoIso,
            },
            criadoEmIso: timestampSaidaAutoIso,
          ),
        );
        if (ativarPontoAuto) {
          await widget.syncEngine!.enfileirar(
            SyncJob(
              id: 'PONTO_AUTO_SAIDA_${reg.localId}',
              idempotencyKey: 'PONTO_${reg.localId}_saida',
              tipo: SyncJobTipo.osMovelPonto,
              chaveAlvo: reg.localId,
              descricaoHumana: '1º Ponto automático (Saída $horaSaidaAuto) · $diretrizFinal',
              payload: {
                'woNo': 0,
                'taskSeq': 0,
                'execSeq': 0,
                'passo': 'saida',
                'currentState': 'ASSIGNED',
                'horaSaida': horaSaidaAuto,
                'timestampIso': timestampSaidaAutoIso,
                'automaticoBolso': true,
                'diretriz': diretrizFinal,
              },
              criadoEmIso: timestampSaidaAutoIso,
            ),
          );
        }
        await CofreDispositivoService().registrarEvento(
          modulo: 'os_movel',
          tipo: 'OS_CRIADA_OTIMISTA',
          titulo: diretrizFinal,
          subtitulo: ativarPontoAuto
              ? 'OS aberta · criando e batendo Saída ($horaSaidaAuto) em segundo plano'
              : 'OS aberta · enviando para o IFS',
          status: 'pendente',
          referencia: reg.localId,
          usuarioOverride: tec.resourceId,
        );
        AppLogger.i.info('AbrirOsForm', 'OS otimista ${reg.localId} aberta e enfileirada');
        if (!mounted) return;
        await HapticFeedback.mediumImpact();
        widget.onMsg(
          ativarPontoAuto
              ? 'OS aberta · criando e batendo 1º ponto ($horaSaidaAuto)...'
              : 'OS aberta · enviando',
        );
        _diretrizCtrl.clear();
        _obsCtrl.clear();
        _atalhoOutro0800 = false;
        _tarefa1EditadaManual = false;
        while (_tarefasCtrls.length > 1) {
          _tarefasCtrls.removeLast().dispose();
        }
        _tarefasCtrls[0].clear();
        if (widget.onOsOfflineCriada != null) {
          await widget.onOsOfflineCriada!(reg);
        } else {
          widget.onOsCriada(0);
        }
        unawaited(widget.syncEngine!.sincronizarPendentes(filtrarChaveAlvo: reg.localId));
        return;
      }

      final res = await widget.service.criarNovaOsComTarefas(
        tecnico: tec,
        diretriz: diretrizFinal,
        workTypeId: _workTypeId,
        orgCode: _orgCode,
        site: tec.site,
        mchCode: '',
        errDescrLo: obsIni,
        priorityId: _modoAcomp ? '2' : '',
        tarefasDescricao: tarefas,
        enviarParaMeuCelular: _enviarParaMeuCelular,
        modo0800: _modo0800,
        modoAcompEmergencial: _modoAcomp,
      );
      if (!mounted) return;
      final woNo = int.tryParse('${res['woNo'] ?? 0}') ?? 0;
      final tkIni = int.tryParse('${res['taskSeqInicial'] ?? 0}') ?? 0;
      final exIni = int.tryParse('${res['execSeqInicial'] ?? 0}') ?? 0;
      if (ativarPontoAuto && woNo > 0 && tkIni > 0) {
        try {
          await widget.service.executarPontoCampo(tkIni, exIni > 0 ? exIni : 1, 'saida', 'ASSIGNED');
          await CofreDispositivoService().semearOuMigrarRascunhoOs(
            woNoDestino: woNo,
            campos: {
              'tecnicoNome': tec.resourceId,
              'is0800': _modo0800,
              'isAcomp': _modoAcomp,
              'pontos': {'saida': horaSaidaAuto},
              'pontosBatidos': {'saida': horaSaidaAuto},
            },
          );
        } on Object catch (e) {
          AppLogger.i.warn('AbrirOsForm', 'Falha no 1º ponto automático síncrono OS #$woNo', erro: e);
        }
      }
      final atribuida = res['atribuidaCelular'] == true;
      final aviso = res['aviso']?.toString() ?? '';

      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'OS_CRIADA',
        titulo: diretrizFinal,
        subtitulo: '${_workTypeId.isEmpty ? 'Geral' : _workTypeId} · Org $_orgCode',
        status: 'ok',
        referencia: 'OS #$woNo',
        usuarioOverride: tec.resourceId,
        detalhes: {
          'woNo': woNo,
          'workTypeId': _workTypeId,
          'orgCode': _orgCode,
          'site': tec.site,
          'modoAbertura': _modo.name,
          'obsInicial': obsIni,
          'tarefas': tarefas,
          'enviadaCelular': atribuida,
        },
      );

      await HapticFeedback.mediumImpact();
      widget.onMsg(
        atribuida
            ? '✅ OS #$woNo aberta e já disponível em Minhas OS!'
            : '✅ OS #$woNo criada!${aviso.isNotEmpty ? ' ($aviso)' : ''}',
      );
      unawaited(
        EnergiaNotificacaoService().notificarOsAbertaNoIfs(
          woNo: woNo,
          diretriz: diretrizFinal,
          veioDoSegundoPlano: false,
        ),
      );
      final modoCriado = _modo;
      _diretrizCtrl.clear();
      _obsCtrl.clear();
      _atalhoOutro0800 = false;
      _tarefa1EditadaManual = false;
      while (_tarefasCtrls.length > 1) {
        _tarefasCtrls.removeLast().dispose();
      }
      _tarefasCtrls[0].clear();
      if (widget.onOsCriadaComContexto != null) {
        await widget.onOsCriadaComContexto!(woNo, modoCriado, obsIni, situacaoAcomp);
      } else {
        widget.onOsCriada(woNo);
      }
    } catch (e) {
      final cls = e is IfsError ? e : classificarErroIfs(status: 0, erro: e.toString());
      if (cls.kind == IfsErrorKind.offline ||
          cls.kind == IfsErrorKind.sessionExpired ||
          cls.kind == IfsErrorKind.server5xx) {
        await _salvarComoOsOffline(
          tec: tec,
          diretrizFinal: diretrizFinal,
          tarefas: tarefas,
          obsIni: obsIni,
          situacaoAcomp: situacaoAcomp,
          motivoAviso: 'Servidor IFS indisponível no envio',
          pontos: pontosIniciais,
        );
      } else if (mounted) {
        widget.onMsg('❌ Erro ao abrir OS: ${limparPrefixoException(e.toString())}');
      }
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  InputDecoration _inputDeco(
    FieldOpsColors c, {
    required String label,
    String? hint,
    String? prefixText,
    IconData? prefixIcon,
    EdgeInsetsGeometry? padding,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixText: prefixText,
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, size: 18, color: c.accent) : null,
      labelStyle: TextStyle(color: c.textSecondary, fontSize: 12.5, fontWeight: FontWeight.w600),
      hintStyle: TextStyle(color: c.textMuted, fontSize: 12.5),
      filled: true,
      fillColor: c.inputBg,
      contentPadding: padding ?? const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.borderSubtle),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c.accent, width: 1.5),
      ),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
  }

  Widget _secaoTitulo(
    FieldOpsColors c, {
    required IconData icone,
    required Color cor,
    required String titulo,
    Widget? trailing,
  }) {
    return Row(
      children: [
        Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: cor.withOpacity(0.16),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: cor.withOpacity(0.5)),
          ),
          alignment: Alignment.center,
          child: Icon(icone, size: 14.5, color: cor),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            titulo,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: c.isDark ? cor : c.textPrimary,
              letterSpacing: 0.4,
            ),
          ),
        ),
        if (trailing != null) trailing,
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final previewDiretriz = formatarDiretrizNovaOs(
      _diretrizCtrl.text,
      modo0800: _modo0800,
      modoAcompEmergencial: _modoAcomp,
    );
    final tec = widget.tecnico;
    final seraOffline = widget.modoOffline;
    final corTema = _modo0800
        ? c.danger
        : (_modoAcomp ? const Color(0xFF059669) : c.accent);
    final gradColors = _modo0800
        ? const [Color(0xFF450A0A), Color(0xFF102038)]
        : _modoAcomp
            ? const [Color(0xFF064E3B), Color(0xFF102038)]
            : [c.heroGradStart, c.heroGradEnd];

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 32),
      children: [
        if (seraOffline)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: c.warning.withOpacity(c.isDark ? 0.16 : 0.12),
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: c.warning.withOpacity(0.75)),
            ),
            child: Row(
              children: [
                Icon(Icons.bolt_rounded, color: c.warning, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Modo Offline ativo: crie esta OS Provisória agora (com fotos, horários, falhas e descrição). Quando o sistema voltar, você poderá criar uma OS nova OU vincular tudo na OS real que o programador mandar (os horários irão direto na Descrição).',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
              ],
            ),
          ),
        // Chave sempre visível no topo: 1º ponto automático no bolso (liga junto o envio ao celular).
        Container(
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 2),
          decoration: BoxDecoration(
            color: c.inputBg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: (_baterPrimeiroPontoAuto && _enviarParaMeuCelular) ? c.accent.withOpacity(0.7) : c.borderSubtle,
            ),
          ),
          child: SwitchListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            activeColor: c.accent,
            secondary: Icon(Icons.phonelink_lock_rounded, color: c.accent),
            value: _baterPrimeiroPontoAuto && _enviarParaMeuCelular,
            onChanged: _enviando
                ? null
                : (v) {
                    setState(() {
                      _baterPrimeiroPontoAuto = v;
                      if (v) _enviarParaMeuCelular = true;
                    });
                    unawaited(CofreDispositivoService().salvarPrimeiroPontoAutomatico(v));
                  },
            title: Text(
              'Ponto automático no bolso',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: c.textPrimary),
            ),
            subtitle: Text(
              _baterPrimeiroPontoAuto && _enviarParaMeuCelular
                  ? 'LIGADO: gerou a OS, já bate Saída (Em Rota) sozinho.'
                  : 'DESLIGADO: você bate o 1º ponto na mão.',
              style: TextStyle(fontSize: 11, color: c.textMuted),
            ),
          ),
        ),
        // Hero Header Field Ops Pro
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: gradColors,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: corTema.withOpacity(0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.20),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: corTema.withOpacity(0.24),
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: corTema.withOpacity(0.75)),
                    ),
                    alignment: Alignment.center,
                    child: Icon(
                      _modo0800
                          ? Icons.emergency_share_rounded
                          : (_modoAcomp ? Icons.construction_rounded : Icons.build_circle_outlined),
                      color: _modo0800
                          ? const Color(0xFFFCA5A5)
                          : (_modoAcomp ? const Color(0xFF6EE7B7) : const Color(0xFF7DD3FC)),
                      size: 21,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Abertura Antecipada de OS',
                          style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: c.heroTitle),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${tec?.resourceId ?? 'Técnico'} · Site ${tec?.site ?? 'CGR'} · Org $_orgCode',
                          style: TextStyle(fontSize: 11, color: c.heroSubtitle, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  _pillEtapa('1. Abrir OS', Icons.add_task_rounded, corTema),
                  const SizedBox(width: 6),
                  _pillEtapa('2. Bater Pontos', Icons.schedule_rounded, const Color(0xFF38BDF8)),
                  const SizedBox(width: 6),
                  _pillEtapa('3. Serv. Concl.', Icons.verified_rounded, const Color(0xFF10B981)),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: const Color(0xFF07111C).withOpacity(0.85),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(color: Colors.white12),
                ),
                child: Row(
                  children: [
                    _seletorModoCard(
                      ativo: _modo0800,
                      icone: Icons.emergency_rounded,
                      titulo: '0800 Emerg.',
                      subtitulo: 'Prefixo 0800',
                      cor: const Color(0xFFDC2626),
                      onTap: () => _alternarModo(ModoAberturaOs.chamado0800),
                    ),
                    const SizedBox(width: 4),
                    _seletorModoCard(
                      ativo: _modoAcomp,
                      icone: Icons.construction_rounded,
                      titulo: 'Acomp. Emerg.',
                      subtitulo: 'ACOMP · Prior. 2',
                      cor: const Color(0xFF059669),
                      onTap: () => _alternarModo(ModoAberturaOs.acompEmergencial),
                    ),
                    const SizedBox(width: 4),
                    _seletorModoCard(
                      ativo: _modo == ModoAberturaOs.generica,
                      icone: Icons.engineering_rounded,
                      titulo: 'OS Genérica',
                      subtitulo: 'Corretiva / Geral',
                      cor: const Color(0xFF0284C7),
                      onTap: () => _alternarModo(ModoAberturaOs.generica),
                    ),
                  ],
                ),
              ),
              if (_modo0800 || _modoAcomp) ...[
                const SizedBox(height: 12),
                Text(
                  _modo0800 ? 'ATALHOS RÁPIDOS DO 0800' : 'ATALHOS DE ACOMPANHAMENTO EMERGENCIAL',
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: _modo0800 ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7),
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: (_modo0800 ? _atalhos0800 : _atalhosAcomp).map((item) {
                    final (texto, icone) = item;
                    final ehOutro = _modo0800 && texto.toLowerCase() == 'outro';
                    final selecionado = ehOutro
                        ? _atalhoOutro0800
                        : (!_atalhoOutro0800 && _diretrizCtrl.text.trim().toLowerCase() == texto.toLowerCase());
                    final corChipAtiva = _modo0800 ? const Color(0xFFDC2626) : const Color(0xFF059669);
                    final corBordaAtiva = _modo0800 ? const Color(0xFFFCA5A5) : const Color(0xFF6EE7B7);
                    final corIconeChip = _modo0800 ? const Color(0xFFF87171) : const Color(0xFF34D399);
                    return InkWell(
                      onTap: _enviando
                          ? null
                          : () {
                              HapticFeedback.selectionClick();
                              if (ehOutro) {
                                setState(() {
                                  _atalhoOutro0800 = true;
                                  _diretrizCtrl.clear();
                                });
                                _diretrizFocus.requestFocus();
                              } else {
                                setState(() => _atalhoOutro0800 = false);
                                _diretrizCtrl.text = texto;
                                _diretrizCtrl.selection = TextSelection.collapsed(offset: texto.length);
                              }
                            },
                      borderRadius: BorderRadius.circular(99),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6.5),
                        decoration: BoxDecoration(
                          color: selecionado ? corChipAtiva : const Color(0xFF081424).withOpacity(0.9),
                          borderRadius: BorderRadius.circular(99),
                          border: Border.all(
                            color: selecionado ? corBordaAtiva : Colors.white24,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(icone, size: 13.5, color: selecionado ? Colors.white : corIconeChip),
                            const SizedBox(width: 5),
                            Text(
                              texto,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: selecionado ? FontWeight.w800 : FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Bloco: Dados da Ordem de Serviço
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _secaoTitulo(
                c,
                icone: Icons.assignment_outlined,
                cor: c.accent,
                titulo: 'DADOS PRINCIPAIS DA OS',
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _diretrizCtrl,
                focusNode: _diretrizFocus,
                enabled: !_enviando,
                maxLength: 60,
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                decoration: _inputDeco(
                  c,
                  label: _modo0800
                      ? 'Diretriz / Local do 0800 *'
                      : (_modoAcomp
                          ? 'Diretriz / Obra do Acomp. Emergencial *'
                          : 'Diretriz / Descrição Curta da OS *'),
                  hint: _modo0800 && _atalhoOutro0800
                      ? 'Descreva o motivo/ocorrência após "0800 - "...'
                      : (_modo0800
                          ? 'Ex.: Cheiro de gás - Av. Afonso Pena'
                          : (_modoAcomp
                              ? 'Ex.: Reparo de rede de água - Rua Bahia'
                              : 'Ex.: Inspeção de válvula ERP')),
                  prefixText: (_modo0800 && !_diretrizCtrl.text.trim().toUpperCase().startsWith('0800'))
                      ? '0800 - '
                      : (_modoAcomp && !_diretrizCtrl.text.trim().toUpperCase().startsWith('ACOMP'))
                          ? 'Acomp. Emergencial - '
                          : null,
                ),
              ),
              if (_modo0800 && _atalhoOutro0800 && _diretrizCtrl.text.trim().isEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    '⚠️ Obrigatório descrever o motivo na diretriz ao escolher "Outro".',
                    style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w700),
                  ),
                ),
              if (previewDiretriz.isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.only(top: 2, bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
                  decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.10),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: c.accent.withOpacity(0.55)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.visibility_rounded, size: 15, color: c.accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          'Diretriz IFS (${previewDiretriz.length}/60): $previewDiretriz',
                          style: TextStyle(fontSize: 11.5, color: c.accentSoft, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _tiposServico.any((t) => t.id == _workTypeId)
                          ? _workTypeId
                          : _tiposServico.first.id,
                      isExpanded: true,
                      dropdownColor: c.surface,
                      style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                      decoration: _inputDeco(
                        c,
                        label: 'Tipo de Serviço',
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      ),
                      items: _tiposServico
                          .map((t) => DropdownMenuItem(
                                value: t.id,
                                child: Text(
                                  t.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ))
                          .toList(),
                      onChanged: _enviando ? null : (v) => setState(() => _workTypeId = v ?? ''),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      value: _orgsManut.any((o) => o.orgCode == _orgCode)
                          ? _orgCode
                          : _orgsManut.first.orgCode,
                      isExpanded: true,
                      dropdownColor: c.surface,
                      style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                      decoration: _inputDeco(
                        c,
                        label: 'Org. Manut.',
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                      ),
                      items: _orgsManut
                          .map((o) => DropdownMenuItem(
                                value: o.orgCode,
                                child: Text(
                                  o.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12.5),
                                ),
                              ))
                          .toList(),
                      onChanged: _enviando ? null : (v) => setState(() => _orgCode = v ?? 'OCGR'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _obsCtrl,
                enabled: !_enviando,
                maxLines: 2,
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: _inputDeco(
                  c,
                  label: 'Informações iniciais / Endereço (opcional)',
                  hint: _modoAcomp
                      ? 'Endereço / trecho da obra ou empresa solicitante...'
                      : 'Referência do local, solicitante ou observação inicial...',
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Bloco: Tarefas e Envio
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _secaoTitulo(
                c,
                icone: Icons.checklist_rounded,
                cor: c.success,
                titulo: 'TAREFAS DE TRABALHO',
                trailing: TextButton.icon(
                  onPressed: _enviando ? null : _adicionarTarefa,
                  icon: Icon(Icons.add_circle_outline, size: 17, color: c.accent),
                  label: Text('Nova tarefa', style: TextStyle(fontSize: 12, color: c.accentSoft, fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _tarefasCtrls.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _tarefasCtrls[i],
                          enabled: !_enviando,
                          style: TextStyle(fontSize: 13, color: c.textPrimary),
                          onChanged: (_) {
                            if (i == 0) _tarefa1EditadaManual = true;
                          },
                          decoration: _inputDeco(
                            c,
                            label: 'Tarefa #${(i + 1) * 10}',
                            hint: 'Descrição da atividade em campo',
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          ),
                        ),
                      ),
                      if (i > 0)
                        IconButton(
                          icon: Icon(Icons.delete_outline_rounded, color: c.danger),
                          tooltip: 'Remover tarefa',
                          onPressed: _enviando ? null : () => _removerTarefa(i),
                        ),
                    ],
                  ),
                ),
              Container(
                margin: const EdgeInsets.only(top: 2, bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
                decoration: BoxDecoration(
                  color: c.inputBg,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: _enviarParaMeuCelular ? c.success.withOpacity(0.6) : c.borderSubtle,
                  ),
                ),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  activeColor: c.success,
                  value: _enviarParaMeuCelular,
                  onChanged: _enviando ? null : (v) => setState(() => _enviarParaMeuCelular = v),
                  title: Text(
                    'Enviar direto para Minhas OS no celular',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  subtitle: Text(
                    'Libera e transfere automaticamente para ${tec?.resourceId ?? 'você'}.',
                    style: TextStyle(fontSize: 11, color: c.textMuted),
                  ),
                ),
              ),
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: corTema,
                    foregroundColor: Colors.white,
                    elevation: 4,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _enviando ? null : _enviar,
                  icon: _enviando
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2.2, color: Colors.white),
                        )
                      : Icon(
                          _modo0800
                              ? Icons.flash_on_rounded
                              : (_modoAcomp ? Icons.construction_rounded : Icons.rocket_launch_rounded),
                        ),
                  label: Text(
                    _enviando
                        ? 'Salvando OS...'
                        : seraOffline
                            ? 'Abrir como OS Offline (Salvar no Celular)'
                            : (_modo0800
                                ? 'Abrir OS 0800 e Iniciar Atendimento'
                                : (_modoAcomp
                                    ? 'Abrir Acomp. Emergencial e Iniciar'
                                    : 'Abrir Nova OS no IFS10')),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _pillEtapa(String txt, IconData icone, Color cor) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5, horizontal: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF07111C).withOpacity(0.75),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: cor.withOpacity(0.5)),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icone, size: 12.5, color: cor),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                txt,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFFE2E8F0)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _seletorModoCard({
    required bool ativo,
    required IconData icone,
    required String titulo,
    required String subtitulo,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: InkWell(
        onTap: _enviando ? null : onTap,
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 5),
          decoration: BoxDecoration(
            gradient: ativo ? LinearGradient(colors: [cor, cor.withOpacity(0.75)]) : null,
            color: ativo ? null : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: ativo ? Colors.white.withOpacity(0.45) : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icone, size: 13.5, color: ativo ? Colors.white : Colors.white60),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      titulo,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: ativo ? Colors.white : Colors.white70,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitulo,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 9.5,
                  color: ativo ? Colors.white70 : Colors.white54,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
