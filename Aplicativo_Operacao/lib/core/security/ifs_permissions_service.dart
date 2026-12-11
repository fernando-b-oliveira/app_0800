import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../logging/app_logger.dart';
import '../network/ifs_client.dart';
import '../network/ifs_gateway.dart';

/// Descreve uma restrição específica detectada para o usuário em determinado módulo.
class RestricaoPermissaoItem {
  final String id;
  final String acao;
  final String detalhe;

  const RestricaoPermissaoItem({
    required this.id,
    required this.acao,
    required this.detalhe,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'acao': acao,
        'detalhe': detalhe,
      };

  factory RestricaoPermissaoItem.fromJson(Map<String, dynamic> j) {
    return RestricaoPermissaoItem(
      id: (j['id'] ?? '').toString().trim(),
      acao: (j['acao'] ?? '').toString().trim(),
      detalhe: (j['detalhe'] ?? '').toString().trim(),
    );
  }
}

/// Estado persistido de permissões avaliadas para uma sessão/cookie específica do IFS10.
class EstadoPermissoesSessao {
  final String sessionId;
  final String usuario;
  final String verificadoEmIso;
  final bool verificacaoConcluida;
  final Map<String, List<RestricaoPermissaoItem>> restricoesPorModulo;
  final Set<String> modulosDispensados;

  const EstadoPermissoesSessao({
    required this.sessionId,
    required this.usuario,
    required this.verificadoEmIso,
    required this.verificacaoConcluida,
    required this.restricoesPorModulo,
    this.modulosDispensados = const <String>{},
  });

  List<RestricaoPermissaoItem> restricoesVisiveisDoModulo(String modulo) {
    if (modulosDispensados.contains(modulo)) {
      return const <RestricaoPermissaoItem>[];
    }
    return restricoesPorModulo[modulo] ?? const <RestricaoPermissaoItem>[];
  }

  bool deveExibirNoModulo(String modulo) => restricoesVisiveisDoModulo(modulo).isNotEmpty;

  EstadoPermissoesSessao copyWith({
    String? sessionId,
    String? usuario,
    String? verificadoEmIso,
    bool? verificacaoConcluida,
    Map<String, List<RestricaoPermissaoItem>>? restricoesPorModulo,
    Set<String>? modulosDispensados,
  }) {
    return EstadoPermissoesSessao(
      sessionId: sessionId ?? this.sessionId,
      usuario: usuario ?? this.usuario,
      verificadoEmIso: verificadoEmIso ?? this.verificadoEmIso,
      verificacaoConcluida: verificacaoConcluida ?? this.verificacaoConcluida,
      restricoesPorModulo: restricoesPorModulo ?? this.restricoesPorModulo,
      modulosDispensados: modulosDispensados ?? this.modulosDispensados,
    );
  }

  Map<String, dynamic> toJson() => {
        'sessionId': sessionId,
        'usuario': usuario,
        'verificadoEmIso': verificadoEmIso,
        'verificacaoConcluida': verificacaoConcluida,
        'restricoesPorModulo': {
          for (final entry in restricoesPorModulo.entries)
            entry.key: entry.value.map((e) => e.toJson()).toList(),
        },
        'modulosDispensados': modulosDispensados.toList(),
      };

  factory EstadoPermissoesSessao.fromJson(Map<String, dynamic> j) {
    final mapa = <String, List<RestricaoPermissaoItem>>{};
    final bruto = j['restricoesPorModulo'];
    if (bruto is Map) {
      for (final entry in bruto.entries) {
        final mod = entry.key.toString();
        final itens = <RestricaoPermissaoItem>[];
        if (entry.value is List) {
          for (final raw in (entry.value as List)) {
            if (raw is Map) {
              final item = RestricaoPermissaoItem.fromJson(Map<String, dynamic>.from(raw));
              if (item.acao.isNotEmpty) {
                itens.add(item);
              }
            }
          }
        }
        mapa[mod] = itens;
      }
    }
    final dispensados = <String>{};
    if (j['modulosDispensados'] is List) {
      for (final m in (j['modulosDispensados'] as List)) {
        final s = m.toString().trim();
        if (s.isNotEmpty) dispensados.add(s);
      }
    }
    return EstadoPermissoesSessao(
      sessionId: (j['sessionId'] ?? '').toString().trim(),
      usuario: (j['usuario'] ?? '').toString().trim().toUpperCase(),
      verificadoEmIso: (j['verificadoEmIso'] ?? '').toString(),
      verificacaoConcluida: j['verificacaoConcluida'] == true,
      restricoesPorModulo: mapa,
      modulosDispensados: dispensados,
    );
  }
}

/// Verifica permissões reais no IFS10 (somente leitura) uma única vez por sessão/cookie
/// e mantém o estado de alertas por módulo com dispensa persistida até o próximo login.
class IfsPermissionsService {
  static const List<String> modulosSuportados = <String>[
    'placas',
    'os_movel',
    'medidas_rds',
  ];

  final IfsGateway _ifs;
  final String storageKey;
  final ValueNotifier<EstadoPermissoesSessao?> estadoNotifier = ValueNotifier(null);

  Future<EstadoPermissoesSessao?>? _verificacaoEmAndamento;
  String? _sessionIdEmAndamento;

  IfsPermissionsService({
    IfsGateway? ifs,
    this.storageKey = 'ifs_permissoes_sessao_v1',
  }) : _ifs = ifs ?? IfsClient();

  Future<EstadoPermissoesSessao?> _lerSalvo() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.trim().isEmpty) return null;
      final dec = jsonDecode(raw);
      if (dec is! Map) return null;
      return EstadoPermissoesSessao.fromJson(Map<String, dynamic>.from(dec));
    } catch (e) {
      AppLogger.i.warn('IfsPermissionsService', 'Falha ao ler cache de permissões', erro: e);
      return null;
    }
  }

  Future<void> _salvar(EstadoPermissoesSessao estado) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, jsonEncode(estado.toJson()));
    } catch (e) {
      AppLogger.i.warn('IfsPermissionsService', 'Falha ao salvar cache de permissões', erro: e);
    }
  }

  /// Executa sonda GET leve somente leitura.
  /// Retorna `true` se liberado, `false` se explicitamente HTTP 403 / SE_UNAUTHORIZED,
  /// e `null` para erros transitórios (offline, 401, 5xx) evitando falsos alertas.
  Future<bool?> _sondarPermissao(String endpoint) async {
    try {
      final r = await _ifs.httpIfs('GET', endpoint);
      if (r['ok'] == true) return true;
      final status = r['status'] as int? ?? 0;
      final erroLower = (r['erro'] ?? '').toString().toLowerCase();
      if (status == 403 ||
          erroLower.contains('se_unauthorized') ||
          erroLower.contains('insufficient privileges') ||
          erroLower.contains('http 403')) {
        return false;
      }
      return null;
    } on Object catch (e) {
      AppLogger.i.debug('IfsPermissionsService', 'Falha ao sondar $endpoint', erro: e);
      return null;
    }
  }

  bool _bloqueado(List<bool?> fontes) {
    return fontes.any((v) => v == false) &&
        !fontes.any((v) => v == true) &&
        !fontes.any((v) => v == null);
  }

  Future<EstadoPermissoesSessao?> verificarParaSessao({
    required String sessionId,
    String? usuario,
    bool forcarNovaVerificacao = false,
  }) async {
    final sid = sessionId.trim();
    if (sid.isEmpty) return null;

    if (!forcarNovaVerificacao &&
        _verificacaoEmAndamento != null &&
        _sessionIdEmAndamento == sid) {
      return _verificacaoEmAndamento!;
    }

    final future = _executarVerificacao(
      sid: sid,
      usuario: usuario,
      forcarNovaVerificacao: forcarNovaVerificacao,
    );
    _sessionIdEmAndamento = sid;
    _verificacaoEmAndamento = future;
    try {
      return await future;
    } finally {
      if (_sessionIdEmAndamento == sid) {
        _verificacaoEmAndamento = null;
        _sessionIdEmAndamento = null;
      }
    }
  }

  Future<EstadoPermissoesSessao?> _executarVerificacao({
    required String sid,
    String? usuario,
    required bool forcarNovaVerificacao,
  }) async {
    final salvo = await _lerSalvo();
    if (!forcarNovaVerificacao &&
        salvo != null &&
        salvo.sessionId == sid &&
        salvo.verificacaoConcluida) {
      estadoNotifier.value = salvo;
      return salvo;
    }

    // Lote 1: 12 sondas leves GET em paralelo (SEC-08: ReportInWorkOrderHandling SEM $select)
    final lote1 = await Future.wait<bool?>([
      _sondarPermissao('MaintEngApp.svc/MapPositionSet?\$top=1&\$select=PositionId'),
      _sondarPermissao('MaintEngApp.svc/EquipmentObjectSet?\$top=1&\$select=MchCode'),
      _sondarPermissao('FunctionalObjectHandling.svc/EquipmentFunctionalSet?\$top=1&\$select=MchCode'),
      _sondarPermissao('LocationHandling.svc/LocationSet?\$top=1&\$select=LocationId'),
      _sondarPermissao('MaintEngApp.svc/JtExecutionInstanceSet?\$top=1&\$select=TaskSeq'),
      _sondarPermissao('TechPortalTaskExecution.svc/GetUserDefaults()'),
      _sondarPermissao('ReportInWorkOrderHandling.svc/ActiveSeparateSet?\$top=1'),
      _sondarPermissao('WorkTaskHandling.svc/JtTaskSet?\$top=1&\$select=TaskSeq'),
      _sondarPermissao('MaintEngApp.svc/ActiveSeparateSet?\$top=1&\$select=WoNo'),
      _sondarPermissao('WorkOrderHandling.svc/WorkOrderSet?\$top=1&\$select=WoNo'),
      _sondarPermissao('MaintEngApp.svc/EquipmentObjectParamSet?\$top=1&\$select=ParameterCode'),
      _sondarPermissao('MaintEngApp.svc/EquipmentObjectMeasSet?\$top=1&\$select=ValuesSeq'),
    ]);

    final maintEngMapPos = lote1[0];
    final maintEngEquipObj = lote1[1];
    final functionalObj = lote1[2];
    final location = lote1[3];
    final maintEngExecInst = lote1[4];
    final techPortalDefaults = lote1[5];
    final reportInWo = lote1[6];
    final workTask = lote1[7];
    final maintEngActiveSep = lote1[8];
    final workOrder = lote1[9];
    final maintEngParam = lote1[10];
    final maintEngMeas = lote1[11];

    // Lote 2 condicional: fallbacks desktop só são consultados quando primários deram 403
    bool? mapPosHandling;
    bool? equipObjNav;
    bool? faultReport;
    bool? workAssign;
    bool? techPortalMeas;
    bool? measForObj;

    final futurosLote2 = <Future<void>>[];
    if (maintEngMapPos == false) {
      futurosLote2.add(
        _sondarPermissao('MapPositionsHandling.svc/MapPositionSet?\$top=1&\$select=PositionId')
            .then((v) => mapPosHandling = v),
      );
    }
    if (maintEngEquipObj == false && functionalObj == false) {
      futurosLote2.add(
        _sondarPermissao('EquipmentObjectNavigatorHandling.svc/EquipmentObjectListSet?\$top=1&\$select=MchCode')
            .then((v) => equipObjNav = v),
      );
    }
    if (techPortalDefaults == false && maintEngActiveSep == false) {
      futurosLote2.add(
        _sondarPermissao('FaultReportHandling.svc/ActiveSeparateSet?\$top=1&\$select=WoNo')
            .then((v) => faultReport = v),
      );
    }
    if (maintEngExecInst == false && techPortalDefaults == false) {
      futurosLote2.add(
        _sondarPermissao('WorkAssignmentsHandling.svc/JtExecutionInstanceSet?\$top=1&\$select=TaskSeq')
            .then((v) => workAssign = v),
      );
    }
    if (maintEngParam == false || maintEngMeas == false) {
      futurosLote2.add(
        _sondarPermissao('TechPortalMeasurementHandling.svc/MeasurementHistorySet?\$top=1')
            .then((v) => techPortalMeas = v),
      );
      futurosLote2.add(
        _sondarPermissao('MeasurementsForObjectHandling.svc/EquipmentObjectParamSet?\$top=1')
            .then((v) => measForObj = v),
      );
    }
    if (futurosLote2.isNotEmpty) {
      await Future.wait(futurosLote2);
    }

    final todasRespostas = <bool?>[
      ...lote1,
      mapPosHandling,
      equipObjNav,
      faultReport,
      workAssign,
      techPortalMeas,
      measForObj,
    ];
    final houveAlgumaResposta = todasRespostas.any((v) => v != null);
    if (!houveAlgumaResposta) {
      return null;
    }

    final restricoesPlacas = <RestricaoPermissaoItem>[];
    if (functionalObj == false && location == false) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_criar_excluir',
        acao: 'Criar ou excluir placas novas e ID Local',
        detalhe:
            'Bloqueado no perfil atual (FunctionalObjectHandling e LocationHandling). Use o Modo Offline ou solicite à TI; conferir, reposicionar e abrir OS continuam liberados.',
      ));
    } else if (functionalObj == false) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_objeto_funcional',
        acao: 'Criar ou excluir placas novas',
        detalhe:
            'Projeção FunctionalObjectHandling bloqueada no IFS10. Use o Modo Offline ou solicite liberação à TI.',
      ));
    } else if (location == false) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_id_local',
        acao: 'Cadastrar ou atualizar endereço / ID Local',
        detalhe: 'Projeção LocationHandling bloqueada no IFS10.',
      ));
    }
    if (_bloqueado([maintEngMapPos, mapPosHandling])) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_mapa_mover',
        acao: 'Consultar mapa (200 m) e reposicionar placas',
        detalhe: 'Sem acesso a MapPositionSet no IFS10.',
      ));
    }
    if (_bloqueado([maintEngEquipObj, functionalObj, equipObjNav])) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_consultar_tag',
        acao: 'Consultar placas por TAG / listar região',
        detalhe: 'Sem acesso a objetos de equipamento no IFS10.',
      ));
    }
    if (_bloqueado([techPortalDefaults, maintEngActiveSep, faultReport])) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_abrir_os',
        acao: 'Abrir OS vinculada à placa',
        detalhe: 'Sem permissão em NewWorkSet / ActiveSeparateSet.',
      ));
    }
    if (_bloqueado([reportInWo, maintEngActiveSep])) {
      restricoesPlacas.add(const RestricaoPermissaoItem(
        id: 'placas_cancelar_os',
        acao: 'Editar descrição completa ou cancelar OS de placa',
        detalhe: 'Sem acesso a ReportInWorkOrderHandling / ActiveSeparateSet.',
      ));
    }

    final restricoesOs = <RestricaoPermissaoItem>[];
    if (_bloqueado([maintEngExecInst, techPortalDefaults, workAssign])) {
      restricoesOs.add(const RestricaoPermissaoItem(
        id: 'os_listar_fila',
        acao: 'Carregar fila Minhas OS',
        detalhe: 'Sem acesso a JtExecutionInstanceSet / TechPortalTaskExecution.',
      ));
    }
    if (_bloqueado([techPortalDefaults, maintEngExecInst, workTask])) {
      restricoesOs.add(const RestricaoPermissaoItem(
        id: 'os_pontos_execucao',
        acao: 'Bater pontos, movimentar e concluir tarefas',
        detalhe: 'Sem acesso às ações de execução de tarefa no IFS10.',
      ));
    }
    if (_bloqueado([techPortalDefaults, maintEngActiveSep, faultReport])) {
      restricoesOs.add(const RestricaoPermissaoItem(
        id: 'os_abrir_nova',
        acao: 'Abrir nova OS no campo',
        detalhe: 'Sem permissão para criação de OS (NewWorkSet / ActiveSeparateSet).',
      ));
    }
    if (_bloqueado([reportInWo, maintEngActiveSep])) {
      restricoesOs.add(const RestricaoPermissaoItem(
        id: 'os_editar_descricao',
        acao: 'Gravar descrição detalhada ou cabeçalho da OS',
        detalhe: 'Sem acesso a ReportInWorkOrderHandling / ActiveSeparateSet.',
      ));
    }
    if (_bloqueado([workOrder, maintEngActiveSep])) {
      restricoesOs.add(const RestricaoPermissaoItem(
        id: 'os_historico',
        acao: 'Consultar histórico geral de OS no IFS10',
        detalhe: 'Sem acesso a WorkOrderHandling / ActiveSeparateSet.',
      ));
    }

    final restricoesRds = <RestricaoPermissaoItem>[];
    if (_bloqueado([maintEngEquipObj, functionalObj, equipObjNav])) {
      restricoesRds.add(const RestricaoPermissaoItem(
        id: 'rds_buscar_estacoes',
        acao: 'Buscar estações ao vivo no IFS10',
        detalhe: 'Sem acesso a EquipmentObjectSet; apenas catálogo local disponível.',
      ));
    }
    if (_bloqueado([maintEngParam, measForObj, techPortalMeas])) {
      restricoesRds.add(const RestricaoPermissaoItem(
        id: 'rds_consultar_parametros',
        acao: 'Consultar parâmetros e últimas leituras',
        detalhe: 'Sem acesso a EquipmentObjectParamSet.',
      ));
    }
    if (_bloqueado([maintEngMeas, techPortalMeas, measForObj])) {
      restricoesRds.add(const RestricaoPermissaoItem(
        id: 'rds_enviar_medidas',
        acao: 'Enviar medições RDS/SPC para o IFS10',
        detalhe: 'Sem acesso a medições em MaintEngApp / TechPortalMeasurementHandling.',
      ));
    }

    final usuarioNorm = ((usuario ?? '').trim().isNotEmpty ? usuario! : _ifs.usuarioSessao)
        .trim()
        .toUpperCase();
    final dispensadosMantidos = (salvo != null && salvo.sessionId == sid)
        ? Set<String>.from(salvo.modulosDispensados)
        : const <String>{};

    final novoEstado = EstadoPermissoesSessao(
      sessionId: sid,
      usuario: usuarioNorm,
      verificadoEmIso: DateTime.now().toIso8601String(),
      verificacaoConcluida: true,
      restricoesPorModulo: {
        'placas': restricoesPlacas,
        'os_movel': restricoesOs,
        'medidas_rds': restricoesRds,
      },
      modulosDispensados: dispensadosMantidos,
    );

    await _salvar(novoEstado);
    estadoNotifier.value = novoEstado;

    AppLogger.i.info(
      'IfsPermissionsService',
      'Permissões verificadas para ${usuarioNorm.isEmpty ? 'sessão' : usuarioNorm}: '
          'placas=${restricoesPlacas.length}, os_movel=${restricoesOs.length}, medidas_rds=${restricoesRds.length}',
    );
    return novoEstado;
  }

  Future<void> dispensarModulo(String modulo) async {
    final atual = estadoNotifier.value ?? await _lerSalvo();
    if (atual == null) return;
    if (atual.modulosDispensados.contains(modulo)) return;
    final atualizado = atual.copyWith(
      modulosDispensados: {...atual.modulosDispensados, modulo},
    );
    await _salvar(atualizado);
    estadoNotifier.value = atualizado;
  }

  Future<void> limparEstado() async {
    estadoNotifier.value = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(storageKey);
    } catch (e) {
      AppLogger.i.warn('IfsPermissionsService', 'Falha ao limpar cache de permissões', erro: e);
    }
  }

  void dispose() {
    estadoNotifier.dispose();
  }
}
