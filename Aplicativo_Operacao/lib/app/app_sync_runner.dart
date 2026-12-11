import 'dart:async';
import 'dart:io';
import '../core/logging/app_logger.dart';
import '../core/network/ifs_error.dart';
import '../core/platform/energia_notificacao_service.dart';
import '../core/storage/cofre_dispositivo_service.dart';
import '../core/sync/sync_engine.dart';
import '../core/sync/sync_job.dart';
import '../features/lacres/data/lacres_ifs_service.dart';
import '../features/lacres/data/trocas_lacre_store.dart';
import '../features/lacres/domain/troca_lacre.dart';
import '../features/medidas_rds/data/medidas_rds_service.dart';
import '../features/medidas_rds/domain/estacoes_primordiais.dart';
import '../features/os_movel/data/os_movel_service.dart';
import '../features/os_movel/data/os_offline_repository.dart';
import '../features/os_movel/domain/formatar_falha_campo.dart';

/// Executor único para todos os jobs da fila offline/otimista (OS, Rota e RDS Avulso).
class AppSyncRunner {
  final OsMovelService osService;
  final MedidasRdsService rdsService;
  final CofreDispositivoService cofre;
  final OsOfflineRepository offlineRepo;
  final EnergiaNotificacaoService notificacaoService;
  final LacresIfsService lacresService;
  final TrocasLacreStore trocasStore;

  AppSyncRunner({
    OsMovelService? osService,
    MedidasRdsService? rdsService,
    CofreDispositivoService? cofre,
    OsOfflineRepository? offlineRepo,
    EnergiaNotificacaoService? notificacaoService,
    LacresIfsService? lacresService,
    TrocasLacreStore? trocasStore,
  })  : osService = osService ?? OsMovelService(),
        rdsService = rdsService ?? MedidasRdsService(),
        cofre = cofre ?? CofreDispositivoService(),
        offlineRepo = offlineRepo ?? OsOfflineRepository(),
        notificacaoService = notificacaoService ?? EnergiaNotificacaoService(),
        lacresService = lacresService ?? LacresIfsService(),
        trocasStore = trocasStore ?? TrocasLacreStore();

  Future<void> executar(SyncJob job, SyncEngine engine) async {
    final p = job.payload;
    switch (job.tipo) {
      case SyncJobTipo.criarOs:
        await _executarCriarOs(job, p, engine);
        break;
      case SyncJobTipo.notaInspecaoTarefa:
        await osService.gravarNotaInspecaoNoIfs(
          taskSeq: int.tryParse('${p['taskSeq'] ?? 0}') ?? 0,
          nota: (p['nota'] ?? '').toString(),
        );
        break;
      case SyncJobTipo.trocaLacre:
        await _executarTrocaLacre(p);
        break;
      case SyncJobTipo.fotoTarefa:
        final woFt = int.tryParse('${p['woNo'] ?? 0}') ?? 0;
        final tkFt = int.tryParse('${p['taskSeq'] ?? 0}') ?? 0;
        if (woFt <= 0 || tkFt <= 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        final pathFt = (p['localPath'] ?? '').toString().trim();
        final arqFt = File(pathFt);
        if (pathFt.isEmpty || !await arqFt.exists() || await arqFt.length() <= 0) {
          throw const IfsError(
            kind: IfsErrorKind.businessRule400,
            status: 400,
            message: 'Arquivo local da foto não encontrado ou vazio no aparelho.',
          );
        }
        await osService.enviarFotoParaTarefaRota(
          woNo: woFt,
          taskSeq: tkFt,
          file: arqFt,
        );
        break;
      case SyncJobTipo.fotoOs:
        final woFo = int.tryParse('${p['woNo'] ?? 0}') ?? 0;
        if (woFo <= 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        final pathFo = (p['localPath'] ?? '').toString().trim();
        final arqFo = File(pathFo);
        if (pathFo.isEmpty || !await arqFo.exists() || await arqFo.length() <= 0) {
          throw const IfsError(
            kind: IfsErrorKind.businessRule400,
            status: 400,
            message: 'Arquivo local da foto não encontrado ou vazio no aparelho.',
          );
        }
        await osService.enviarFotoParaOsETarefa(
          woNo: woFo,
          taskSeq: p['taskSeq'] == null ? null : int.tryParse('${p['taskSeq']}'),
          file: arqFo,
        );
        break;
      case SyncJobTipo.pdfOs:
        final woPdf = int.tryParse('${p['woNo'] ?? 0}') ?? 0;
        if (woPdf <= 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        final pathPdf = (p['localPath'] ?? '').toString().trim();
        final arqPdf = File(pathPdf);
        if (pathPdf.isEmpty || !await arqPdf.exists() || await arqPdf.length() <= 0) {
          throw const IfsError(
            kind: IfsErrorKind.businessRule400,
            status: 400,
            message: 'Arquivo PDF local não encontrado ou vazio no aparelho.',
          );
        }
        await osService.enviarPdfParaOs(
          woNo: woPdf,
          taskSeq: p['taskSeq'] == null ? null : int.tryParse('${p['taskSeq']}'),
          file: arqPdf,
          tituloPersonalizado: (p['titulo'] ?? 'Documento_OS_$woPdf').toString(),
        );
        break;
      case SyncJobTipo.rotaPonto:
        final acaoRota = (p['acao'] ?? '').toString();
        await osService.executarPontoTarefaRota(
          taskSeq: int.tryParse('${p['taskSeq'] ?? 0}') ?? 0,
          execSeq: int.tryParse('${p['execSeq'] ?? 0}') ?? 0,
          acao: acaoRota,
          currentState: (p['currentState'] ?? 'ASSIGNED').toString(),
          timestampIso: p['timestampIso']?.toString(),
          estadoAntesPausa: p['estadoAntesPausa']?.toString(),
        );
        if (acaoRota == 'retorno_parar' && p['concluirOsAoFinal'] == true) {
          final woRet = int.tryParse('${p['woNo'] ?? job.chaveAlvo.replaceFirst('WO_', '')}') ?? 0;
          if (woRet > 0) {
            await osService.concluirOsRotaParaWorkdoneNoIfs(woRet);
          }
        }
        break;
      case SyncJobTipo.rotaMedida:
        final lancMap = p['lancamento'] is Map ? Map<String, dynamic>.from(p['lancamento'] as Map) : const <String, dynamic>{};
        final lanc = LancamentoRdsOffline.fromJson(lancMap);
        final res = await rdsService.enviarLancamentoParaIfs(
          lanc,
          verificarDuplicidadeRecente: job.possivelmenteEnviado,
        );
        if (res.erroInterrupcao != null) {
          throw res.erroInterrupcao!;
        }
        if (res.erroCount > 0) {
          final prim = res.erros.first;
          if (erroRecuperavelOffline(prim)) {
            throw IfsError(kind: IfsErrorKind.offline, status: 0, message: prim);
          }
          throw IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: prim);
        }
        break;
      case SyncJobTipo.rdsAvulso:
        final idLanc = (p['lancamentoId'] ?? '').toString().trim();
        LancamentoRdsOffline? atual;
        if (idLanc.isNotEmpty) {
          final lista = await rdsService.carregarPreSalvos();
          for (final item in lista) {
            if (item.id == idLanc) {
              atual = item;
              break;
            }
          }
        }
        atual ??= p['lancamento'] is Map
            ? LancamentoRdsOffline.fromJson(Map<String, dynamic>.from(p['lancamento'] as Map))
            : null;
        if (atual == null || atual.status == 'enviado') return;
        final resAv = await rdsService.enviarLancamentoParaIfs(
          atual,
          verificarDuplicidadeRecente: job.possivelmenteEnviado,
        );
        if (resAv.erroInterrupcao != null) {
          throw resAv.erroInterrupcao!;
        }
        if (resAv.erroCount > 0) {
          final prim = resAv.erros.first;
          if (erroRecuperavelOffline(prim)) {
            throw IfsError(kind: IfsErrorKind.offline, status: 0, message: prim);
          }
          throw IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: prim);
        }
        break;
      case SyncJobTipo.rotaConcluirEstacao:
        await osService.concluirTarefaRotaNoIfs(
          woNo: int.tryParse('${p['woNo'] ?? 0}') ?? 0,
          taskSeq: int.tryParse('${p['taskSeq'] ?? 0}') ?? 0,
          execSeq: int.tryParse('${p['execSeq'] ?? 0}') ?? 0,
          notaInspecao: p['notaInspecao']?.toString(),
          tentarConcluirOsSeTodasFinais: p['tentarConcluirOsSeTodasFinais'] != false,
        );
        break;
      case SyncJobTipo.osMovelPonto:
        final woPt = int.tryParse('${p['woNo'] ?? job.chaveAlvo.replaceFirst('WO_', '')}') ?? 0;
        final tkPt = int.tryParse('${p['taskSeq'] ?? 0}') ?? 0;
        final exPt = int.tryParse('${p['execSeq'] ?? 0}') ?? 0;
        if (tkPt <= 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        final passo = (p['passo'] ?? '').toString();
        final exEfetivo = exPt > 0 ? exPt : 1;
        await osService.executarPontoCampo(
          tkPt,
          exEfetivo,
          passo,
          (p['currentState'] ?? 'ASSIGNED').toString(),
        );
        if (p['automaticoBolso'] == true) {
          final horaSaida = (p['horaSaida'] ?? '').toString().trim();
          final dir = (p['diretriz'] ?? '').toString().trim();
          if (woPt > 0 && horaSaida.isNotEmpty) {
            await cofre.semearOuMigrarRascunhoOs(
              woNoDestino: woPt,
              campos: {
                'pontos': {'saida': horaSaida},
                'pontosBatidos': {'saida': horaSaida},
              },
            );
          }
          await cofre.registrarEvento(
            modulo: 'os_movel',
            tipo: 'PONTO_SAIDA_AUTO',
            titulo: dir.isNotEmpty ? dir : '1º ponto (Saída) automático no bolso',
            subtitulo: 'OS #${woPt > 0 ? woPt : tkPt} · Saída${horaSaida.isNotEmpty ? ' ($horaSaida)' : ''} confirmada no IFS10',
            status: 'ok',
            referencia: woPt > 0 ? 'OS #$woPt' : 'Task #$tkPt',
            detalhes: {
              'woNo': woPt,
              'taskSeq': tkPt,
              'execSeq': exEfetivo,
              'passo': passo,
              if (horaSaida.isNotEmpty) 'horaSaida': horaSaida,
            },
          );
          if (woPt > 0) {
            unawaited(
              notificacaoService.notificarOsAbertaNoIfs(
                woNo: woPt,
                diretriz: '1º ponto (Saída${horaSaida.isNotEmpty ? ' $horaSaida' : ''}) registrado — Em Rota · $dir',
                veioDoSegundoPlano: true,
              ),
            );
          }
        }
        break;
      case SyncJobTipo.osMovelConcluir:
        final item = OrdemMovelItem.fromJson(
          p['item'] is Map ? Map<String, dynamic>.from(p['item'] as Map) : const {},
        );
        if (item.woNo <= 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        await osService.sincronizarHorariosEConcluirNoIFS(
          item: item,
          textoErrDescrLo: (p['textoErrDescrLo'] ?? '').toString(),
          is0800: p['is0800'] == true,
          isAcomp: p['isAcomp'] == true,
          dados0800: p['dados0800'] is Map ? Map<String, dynamic>.from(p['dados0800'] as Map) : const {},
          dadosAcomp: p['dadosAcomp'] is Map ? Map<String, dynamic>.from(p['dadosAcomp'] as Map) : const {},
          pontos: p['pontos'] is Map
              ? {for (final e in (p['pontos'] as Map).entries) e.key.toString(): (e.value ?? '').toString()}
              : const {},
          pontosNaoTem: p['pontosNaoTem'] is Map
              ? {for (final e in (p['pontosNaoTem'] as Map).entries) e.key.toString(): e.value == true}
              : const {},
        );
        break;
    }
  }

  /// Troca de lacre (CA-66..68): retoma do estado salvo, executa etapas pendentes e salva a cada passo.
  /// 403 → "Aguardando escritório" (pula sem contar tentativa, nunca DLQ); recusa do IFS → erro visível.
  Future<void> _executarTrocaLacre(Map<String, dynamic> p) async {
    // Conferência sem troca (gate "Não"): só a nota livre na OS.
    if (p['conferencia'] is Map) {
      final c = Map<String, dynamic>.from(p['conferencia'] as Map);
      await lacresService.registrarConferenciaNotaLivre(
        woNo: int.tryParse('${c['woNo'] ?? 0}') ?? 0,
        texto: '${c['texto'] ?? ''}',
      );
      return;
    }
    final id = (p['trocaId'] ?? '').toString();
    var troca = id.isEmpty ? null : await trocasStore.porId(id);
    troca ??= p['troca'] is Map ? TrocaLacre.fromJson(Map<String, dynamic>.from(p['troca'] as Map)) : null;
    if (troca == null || troca.concluida) return;
    final res = await lacresService.executar(
      troca,
      aoAvancar: trocasStore.salvar,
    );
    await trocasStore.salvar(res);
    if (res.concluida) {
      await cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'LACRE_TROCADO',
        titulo: 'Lacre trocado em ${res.equipamento}',
        subtitulo: res.linhaNota,
        status: 'ok',
        referencia: 'OS #${res.woNo}',
        detalhes: res.toJson(),
      );
      return;
    }
    if (res.aguardandoEscritorio) {
      throw IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Lacre ${res.novoSerial}: aguardando escritório (permissão IFS).');
    }
    throw IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: res.ultimoErro ?? 'Troca de lacre não confirmada no IFS.');
  }

  Future<void> _executarCriarOs(
    SyncJob job,
    Map<String, dynamic> p,
    SyncEngine engine,
  ) async {
    final tecMap = p['tecnico'] is Map
        ? Map<String, dynamic>.from(p['tecnico'] as Map)
        : const <String, dynamic>{};
    final tec = TecnicoMovel(
      employeeId: (tecMap['employeeId'] ?? '').toString(),
      resourceId: (tecMap['resourceId'] ?? '').toString(),
      resourceSeq: int.tryParse('${tecMap['resourceSeq'] ?? 0}') ?? 0,
      company: (tecMap['company'] ?? 'MSGAS').toString(),
      site: (tecMap['site'] ?? 'CGR').toString(),
      orgCode: (tecMap['orgCode'] ?? 'OCGR').toString(),
    );

    final diretriz = (p['diretriz'] ?? '').toString();
    final modo0800 = p['modo0800'] == true;
    final modoAcomp = p['modoAcompEmergencial'] == true;
    final diretrizFmt = formatarDiretrizNovaOs(
      diretriz,
      modo0800: modo0800,
      modoAcompEmergencial: modoAcomp,
    );

    int woNo = 0;
    int taskSeq = 0;
    int execSeq = 0;

    if (job.possivelmenteEnviado || job.tentativas > 0) {
      final existente = await osService.reconciliarOsPosCrash(
        diretriz: diretrizFmt,
        tecnico: tec,
        mchCode: (p['mchCode'] ?? '').toString(),
        referenciaTemporal: DateTime.tryParse(job.criadoEmIso) ??
            DateTime.tryParse(job.iniciadoEmIso ?? ''),
      );
      if (existente != null && existente.woNo > 0) {
        woNo = existente.woNo;
        taskSeq = existente.taskSeq;
        execSeq = existente.execSeq;
      }
    }

    if (woNo <= 0) {
      final tarefas = (p['tarefasDescricao'] is List ? p['tarefasDescricao'] as List : const [])
          .map((e) => e.toString())
          .toList();
      final res = await osService.criarNovaOsComTarefas(
        tecnico: tec,
        diretriz: diretriz,
        workTypeId: (p['workTypeId'] ?? '0800').toString(),
        orgCode: p['orgCode']?.toString(),
        site: p['site']?.toString(),
        mchCode: (p['mchCode'] ?? '').toString(),
        errDescrLo: (p['errDescrLo'] ?? '').toString(),
        priorityId: (p['priorityId'] ?? '').toString(),
        tarefasDescricao: tarefas,
        enviarParaMeuCelular: p['enviarParaMeuCelular'] != false,
        modo0800: modo0800,
        modoAcompEmergencial: modoAcomp,
      );
      woNo = int.tryParse('${res['woNo'] ?? 0}') ?? 0;
      final tSeqs = (res['taskSeqs'] as List?) ?? const [];
      taskSeq = tSeqs.isNotEmpty
          ? (int.tryParse('${tSeqs.first}') ?? 0)
          : (int.tryParse('${res['taskSeqInicial'] ?? 0}') ?? 0);
      execSeq = int.tryParse('${res['execSeqInicial'] ?? 0}') ?? 0;
    }

    if (woNo <= 0) {
      throw const IfsError(kind: IfsErrorKind.server5xx, status: 500, message: 'IFS não retornou WoNo.');
    }

    await cofre.registrarOsCriadaNoApp(woNo);
    if (p['baterPrimeiroPontoAuto'] == true || modo0800 || modoAcomp) {
      final hojeYmd = DateTime.now().toIso8601String().substring(0, 10);
      final siteCfg = (p['site'] ?? tec.site).toString().trim().toUpperCase();
      final obsIni = (p['errDescrLo'] ?? '').toString();
      final situacaoAcomp = (p['situacaoAcomp'] ?? 'Acompanhamento').toString();
      final horaSaidaAuto = (p['horaSaidaAuto'] ?? '').toString().trim();
      await cofre.semearOuMigrarRascunhoOs(
        woNoDestino: woNo,
        campos: {
          'tecnicoNome': tec.resourceId,
          'is0800': modo0800,
          'isAcomp': modoAcomp,
          'dados0800': <String, dynamic>{
            'data': hojeYmd,
            'local': {'CGR', 'TLG', 'CRB'}.contains(siteCfg) ? siteCfg : 'CGR',
          },
          'dadosAcomp': <String, dynamic>{
            'data': hojeYmd,
            'endereco': obsIni,
            'situacao': situacaoAcomp.isNotEmpty ? situacaoAcomp : 'Acompanhamento',
            'tipoManut': 'ACOMP',
            'estagio': 'S_DANO',
          },
          if (horaSaidaAuto.isNotEmpty) 'pontos': <String, String>{'saida': horaSaidaAuto},
        },
      );
    }
    await cofre.registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_CRIADA',
      titulo: diretrizFmt,
      subtitulo: 'OS #$woNo confirmada no IFS10 (segundo plano)',
      status: 'ok',
      referencia: 'OS #$woNo',
      usuarioOverride: tec.resourceId,
      detalhes: {
        'woNo': woNo,
        'taskSeq': taskSeq,
        'workTypeId': (p['workTypeId'] ?? '0800').toString(),
        'orgCode': (p['orgCode'] ?? tec.orgCode).toString(),
        'site': (p['site'] ?? tec.site).toString(),
      },
    );
    final localId = (p['localId'] ?? '').toString();
    if (localId.isNotEmpty) {
      await offlineRepo.remover(localId);
      await engine.atualizarJobsDependentes(
        chaveAlvoOrigem: job.chaveAlvo,
        novaChaveAlvo: 'WO_$woNo',
        transformarPayload: (dep) {
          final np = Map<String, dynamic>.from(dep.payload);
          if (np['woNo'] == null || (int.tryParse('${np['woNo']}') ?? 0) <= 0) {
            np['woNo'] = woNo;
          }
          if ((np['taskSeq'] == null || (int.tryParse('${np['taskSeq']}') ?? 0) <= 0) && taskSeq > 0) {
            np['taskSeq'] = taskSeq;
          }
          if (np['execSeq'] == null || (int.tryParse('${np['execSeq']}') ?? 0) <= 0) {
            np['execSeq'] = execSeq > 0 ? execSeq : 1;
          }
          if (np['item'] is Map) {
            final itemMap = Map<String, dynamic>.from(np['item'] as Map);
            if ((int.tryParse('${itemMap['woNo'] ?? 0}') ?? 0) <= 0) {
              itemMap['woNo'] = woNo;
            }
            np['item'] = itemMap;
          }
          return np;
        },
      );
    }
    AppLogger.i.info('AppSyncRunner', 'OS #$woNo criada e vinculada em segundo plano');
    unawaited(
      notificacaoService.notificarOsAbertaNoIfs(
        woNo: woNo,
        diretriz: diretrizFmt,
        veioDoSegundoPlano: true,
      ),
    );
  }
}
