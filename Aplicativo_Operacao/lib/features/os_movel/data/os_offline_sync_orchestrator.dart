import 'dart:io';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../medidas_rds/data/medidas_rds_service.dart';
import '../domain/formatar_falha_campo.dart';
import '../domain/os_offline_models.dart';
import 'os_movel_service.dart';
import 'os_offline_repository.dart';

class ResultadoSyncOsOffline {
  final String localId;
  final int? remoteWoNo;
  final bool sincronizada;
  final bool interrompidaSessao;
  final bool interrompidaRede;
  final String mensagem;

  const ResultadoSyncOsOffline({
    required this.localId,
    this.remoteWoNo,
    required this.sincronizada,
    this.interrompidaSessao = false,
    this.interrompidaRede = false,
    required this.mensagem,
  });
}

/// Pipeline transacional e idempotente em 7 etapas para subir uma "OS Offline"
/// completa ao IFS10 salvando checkpoint em disco após cada etapa.
class OsOfflineSyncOrchestrator {
  final OsMovelService _osService;
  final OsOfflineRepository _repo;
  final MedidasRdsService _rdsService;
  final CofreDispositivoService _cofre;
  final Map<String, Future<ResultadoSyncOsOffline>> _emVooPorId = {};

  OsOfflineSyncOrchestrator({
    OsMovelService? osService,
    OsOfflineRepository? repo,
    MedidasRdsService? rdsService,
    CofreDispositivoService? cofre,
  })  : _osService = osService ?? OsMovelService(),
        _repo = repo ?? OsOfflineRepository(cofre: cofre),
        _rdsService = rdsService ?? MedidasRdsService(),
        _cofre = cofre ?? CofreDispositivoService();

  Future<ResultadoSyncOsOffline> sincronizarUma(
    OsOfflineRegistro registro, {
    TecnicoMovel? tecnicoOnline,
    void Function(OsOfflineRegistro atualizado)? aoAtualizarProgresso,
  }) {
    final chave = registro.localId.trim();
    if (chave.isNotEmpty && _emVooPorId.containsKey(chave)) {
      return _emVooPorId[chave]!;
    }
    final execucao = _sincronizarUmaInterno(
      registro,
      tecnicoOnline: tecnicoOnline,
      aoAtualizarProgresso: aoAtualizarProgresso,
    );
    if (chave.isEmpty) return execucao;
    _emVooPorId[chave] = execucao;
    return execucao.whenComplete(() => _emVooPorId.remove(chave));
  }

  Future<ResultadoSyncOsOffline> _sincronizarUmaInterno(
    OsOfflineRegistro registro, {
    TecnicoMovel? tecnicoOnline,
    void Function(OsOfflineRegistro atualizado)? aoAtualizarProgresso,
  }) async {
    var reg = registro;
    var cp = reg.checkpoint;
    final maiorEtapaAnterior = cp.etapaAtual;
    int etapaMin(int etapa) => maiorEtapaAnterior > etapa ? maiorEtapaAnterior : etapa;

    Future<void> persistir(OsOfflineRegistro novo) async {
      reg = novo;
      await _repo.salvarOuAtualizar(novo);
      aoAtualizarProgresso?.call(novo);
    }

    try {
      await persistir(reg.copyWith(statusSync: 'sincronizando'));

      final tecUso = tecnicoOnline ??
          (reg.tecnico.resourceSeq > 0 ? reg.tecnico : await _osService.identificarTecnicoLogado());

      // ETAPA 1 — Criar OS + Tarefa 1 no IFS (se ainda não criada)
      var woNo = cp.remoteWoNo ?? 0;
      if (woNo <= 0 && maiorEtapaAnterior >= 1) {
        cp = cp.copyWith(etapaAtual: 1, ultimaEtapaNome: '1/7 · Verificando OS já criada no IFS10...', limparErro: true);
        await persistir(reg.copyWith(checkpoint: cp));

        final dirFormatada = formatarDiretrizNovaOs(
          reg.diretriz,
          modo0800: reg.modoAbertura == ModoAberturaOs.chamado0800,
          modoAcompEmergencial: reg.modoAbertura == ModoAberturaOs.acompEmergencial,
        );
        final existente = await _osService.reconciliarOsPosCrash(
          diretriz: dirFormatada,
          tecnico: tecUso,
          mchCode: reg.mchCode,
          referenciaTemporal: DateTime.tryParse(reg.criadoEmIso),
        );
        if (existente != null && existente.woNo > 0) {
          woNo = existente.woNo;
          final novasTarefas = List<TarefaOfflineLocal>.from(reg.tarefas);
          if (novasTarefas.isNotEmpty && existente.taskSeq > 0) {
            novasTarefas[0] = novasTarefas[0].copyWith(
              remoteTaskSeq: existente.taskSeq,
              createdRemote: true,
            );
          }
          cp = cp.copyWith(
            remoteWoNo: woNo,
            remoteTaskSeqPrincipal: existente.taskSeq > 0 ? existente.taskSeq : null,
            etapaAtual: 1,
            ultimaEtapaNome: '1/7 · OS #$woNo recuperada do IFS10!',
          );
          await persistir(reg.copyWith(tarefas: novasTarefas, checkpoint: cp, statusSync: 'parcial'));
        }
      }

      if (woNo <= 0) {
        cp = cp.copyWith(etapaAtual: 1, ultimaEtapaNome: '1/7 · Criando OS no IFS10...', limparErro: true);
        await persistir(reg.copyWith(checkpoint: cp));

        final primeiraDesc = reg.tarefas.isNotEmpty && reg.tarefas.first.description.trim().isNotEmpty
            ? reg.tarefas.first.description.trim()
            : reg.diretriz;

        final criado = await _osService.criarNovaOsComTarefas(
          tecnico: tecUso,
          diretriz: reg.diretriz,
          workTypeId: reg.workTypeId,
          orgCode: reg.orgCode,
          site: reg.site,
          mchCode: reg.mchCode,
          errDescrLo: reg.obsInicial,
          priorityId: reg.priorityId,
          tarefasDescricao: [primeiraDesc],
          enviarParaMeuCelular: reg.enviarParaMeuCelular,
          modo0800: reg.modoAbertura == ModoAberturaOs.chamado0800,
          modoAcompEmergencial: reg.modoAbertura == ModoAberturaOs.acompEmergencial,
        );
        woNo = int.tryParse('${criado['woNo'] ?? 0}') ?? 0;
        if (woNo <= 0) {
          throw Exception('IFS10 não retornou número de OS (WoNo).');
        }
        final seqs = ((criado['taskSeqs'] as List?) ?? const [])
            .map((e) => int.tryParse('$e') ?? 0)
            .where((e) => e > 0)
            .toList();
        var taskSeqPrincipal = seqs.isNotEmpty ? seqs.first : 0;
        if (taskSeqPrincipal <= 0) {
          final tsList = await _osService.listarTarefasDaOS(woNo);
          if (tsList.isNotEmpty) taskSeqPrincipal = tsList.first.taskSeq;
        }

        // Atualiza localId TAR_1 com remoteTaskSeq
        final novasTarefas = List<TarefaOfflineLocal>.from(reg.tarefas);
        if (novasTarefas.isEmpty) {
          novasTarefas.add(
            TarefaOfflineLocal(
              localId: 'TAR_1',
              orderNo: 10,
              description: reg.diretriz,
              remoteTaskSeq: taskSeqPrincipal > 0 ? taskSeqPrincipal : null,
              createdRemote: true,
            ),
          );
        } else {
          novasTarefas[0] = novasTarefas[0].copyWith(
            remoteTaskSeq: taskSeqPrincipal > 0 ? taskSeqPrincipal : null,
            createdRemote: true,
          );
        }

        cp = cp.copyWith(
          remoteWoNo: woNo,
          remoteTaskSeqPrincipal: taskSeqPrincipal > 0 ? taskSeqPrincipal : null,
          etapaAtual: 1,
          ultimaEtapaNome: '1/7 · OS #$woNo criada!',
        );
        await persistir(reg.copyWith(tarefas: novasTarefas, checkpoint: cp, statusSync: 'parcial'));
      }

      // ETAPA 2 — Criar tarefas extras adicionadas offline ainda sem remoteTaskSeq
      cp = cp.copyWith(etapaAtual: etapaMin(2), ultimaEtapaNome: '2/7 · Sincronizando tarefas extras...');
      await persistir(reg.copyWith(checkpoint: cp));

      final tarefasAtualizadas = List<TarefaOfflineLocal>.from(reg.tarefas);
      for (var i = 0; i < tarefasAtualizadas.length; i++) {
        final t = tarefasAtualizadas[i];
        if (i == 0 && (t.remoteTaskSeq ?? 0) > 0) continue;
        if (t.createdRemote && (t.remoteTaskSeq ?? 0) > 0) continue;
        final novoTs = await _osService.adicionarTarefaExtraNaOs(
          woNo: woNo,
          description: t.description.trim().isNotEmpty ? t.description : reg.diretriz,
          tecnico: tecUso,
          site: reg.site,
          orgCode: reg.orgCode,
          mchCode: t.actualObjectId,
        );
        tarefasAtualizadas[i] = t.copyWith(
          remoteTaskSeq: novoTs > 0 ? novoTs : null,
          createdRemote: true,
        );
        await persistir(reg.copyWith(tarefas: List.from(tarefasAtualizadas), statusSync: 'parcial'));
      }

      // Descobre taskSeq principal caso ainda não esteja no checkpoint
      var taskPrincipal = cp.remoteTaskSeqPrincipal ??
          (tarefasAtualizadas.isNotEmpty ? (tarefasAtualizadas.first.remoteTaskSeq ?? 0) : 0);
      if (taskPrincipal <= 0) {
        final tsList = await _osService.listarTarefasDaOS(woNo);
        if (tsList.isNotEmpty) {
          taskPrincipal = tsList.first.taskSeq;
          cp = cp.copyWith(remoteTaskSeqPrincipal: taskPrincipal);
          await persistir(reg.copyWith(checkpoint: cp));
        }
      }

      // ETAPA 3 — Upload de fotos locais (OS e Tarefas) com checkpoint por foto (idempotência SHA)
      cp = cp.copyWith(etapaAtual: etapaMin(3), ultimaEtapaNome: '3/7 · Enviando fotos anexadas...');
      await persistir(reg.copyWith(checkpoint: cp));

      final fotosAtualizadas = List<FotoLocalPendente>.from(reg.fotos);
      final hashesJaEnviados = <String>{
        for (final f in fotosAtualizadas)
          if (f.enviada && f.shaHash.isNotEmpty) '${f.destino}:${f.tarefaLocalId}:${f.shaHash}',
      };

      for (var i = 0; i < fotosAtualizadas.length; i++) {
        final f = fotosAtualizadas[i];
        final chaveHash = '${f.destino}:${f.tarefaLocalId}:${f.shaHash}';
        if (f.enviada || (f.shaHash.isNotEmpty && hashesJaEnviados.contains(chaveHash))) {
          if (!f.enviada) {
            fotosAtualizadas[i] = f.copyWith(enviada: true, limparErro: true);
          }
          continue;
        }
        final arquivo = File(f.localPath);
        if (!await arquivo.exists()) {
          fotosAtualizadas[i] = f.copyWith(
            erroUltimo: 'Arquivo local não encontrado no celular',
          );
          await persistir(reg.copyWith(fotos: List.from(fotosAtualizadas)));
          continue;
        }

        if (f.destino == 'tarefa') {
          final tarMatch = tarefasAtualizadas.where((t) => t.localId == f.tarefaLocalId).toList();
          final tsAlvo = tarMatch.isNotEmpty
              ? (tarMatch.first.remoteTaskSeq ?? taskPrincipal)
              : taskPrincipal;
          final enviada = await _osService.enviarFotoParaTarefaRota(
            woNo: woNo,
            taskSeq: tsAlvo,
            file: arquivo,
          );
          fotosAtualizadas[i] = f.copyWith(
            enviada: true,
            itemIdRemoto: enviada.itemId,
            limparErro: true,
          );
        } else {
          final enviada = await _osService.enviarFotoParaOsETarefa(
            woNo: woNo,
            taskSeq: taskPrincipal > 0 ? taskPrincipal : null,
            file: arquivo,
          );
          fotosAtualizadas[i] = f.copyWith(
            enviada: true,
            itemIdRemoto: enviada.itemId,
            limparErro: true,
          );
        }
        if (f.shaHash.isNotEmpty) hashesJaEnviados.add(chaveHash);
        await persistir(reg.copyWith(fotos: List.from(fotosAtualizadas), statusSync: 'parcial'));
      }

      // ETAPA 4 — Gravar ErrDescrLo padronizada e Falhas p/ Painel (JtTask.InspectionNote)
      cp = cp.copyWith(etapaAtual: etapaMin(4), ultimaEtapaNome: '4/7 · Gravando descrição e falhas p/ painel...');
      await persistir(reg.copyWith(checkpoint: cp));

      final textoPadrao = montarTextoFalhaCampo(
        tecnicoNome: tecUso.resourceId.isNotEmpty ? tecUso.resourceId : reg.tecnico.resourceId,
        is0800: reg.modoAbertura == ModoAberturaOs.chamado0800,
        isAcomp: reg.modoAbertura == ModoAberturaOs.acompEmergencial,
        dados0800: reg.dados0800,
        dadosAcomp: reg.dadosAcomp,
        pontos: reg.pontos,
        pontosNaoTem: reg.pontosNaoTem,
        pontosBatidos: reg.pontosBatidos,
        pontosEditadosManual: reg.pontosEditadosManual,
        relatoCampo: reg.relatoCampo,
        semRelato: reg.semRelato,
        falhaOriginal: reg.obsInicial.trim().isNotEmpty ? reg.obsInicial : reg.diretriz,
      );

      if (!cp.errDescrLoGravada && textoPadrao.trim().isNotEmpty) {
        await _osService.gravarDescricaoFalhaNaOS(woNo, textoPadrao);
        cp = cp.copyWith(errDescrLoGravada: true);
        await persistir(reg.copyWith(checkpoint: cp, statusSync: 'parcial'));
      }

      final notasMapa = Map<String, bool>.from(cp.notasTarefasGravadas);
      for (final t in tarefasAtualizadas) {
        if (t.falhasPainel.isEmpty) continue;
        if (notasMapa[t.localId] == true) continue;
        final tsAlvo = t.remoteTaskSeq ?? taskPrincipal;
        if (tsAlvo <= 0) continue;
        final notaLimpa = formatarNotaInspecaoPainel(t.falhasPainel);
        if (notaLimpa.isNotEmpty) {
          await _osService.gravarNotaInspecaoNoIfs(taskSeq: tsAlvo, nota: notaLimpa);
        }
        notasMapa[t.localId] = true;
        cp = cp.copyWith(notasTarefasGravadas: Map.from(notasMapa));
        await persistir(reg.copyWith(checkpoint: cp, statusSync: 'parcial'));
      }

      // ETAPA 5 — Enviar medida RDS vinculada (se houver)
      if (reg.medidaVinculada != null && !cp.medidasEnviadas) {
        final jaTentouMedidas = maiorEtapaAnterior >= 5;
        cp = cp.copyWith(etapaAtual: etapaMin(5), ultimaEtapaNome: '5/7 · Enviando medidas RDS vinculadas...');
        await persistir(reg.copyWith(checkpoint: cp));
        final resRds = await _rdsService.enviarLancamentoParaIfs(
          reg.medidaVinculada!,
          verificarDuplicidadeRecente: jaTentouMedidas,
        );
        if (resRds.erroInterrupcao != null) {
          throw resRds.erroInterrupcao!;
        }
        if (resRds.erroCount > 0) {
          final prim = resRds.erros.first;
          if (erroRecuperavelOffline(prim)) {
            throw IfsError(kind: IfsErrorKind.offline, status: 0, message: prim);
          }
          throw IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: prim);
        }
        cp = cp.copyWith(medidasEnviadas: true);
        await persistir(reg.copyWith(checkpoint: cp, statusSync: 'parcial'));
      }

      // ETAPA 6 — Aplicar horários reais e concluir para WORKDONE (se finalizada offline)
      if (reg.finalizadaOffline && !cp.horariosConcluidos) {
        cp = cp.copyWith(etapaAtual: etapaMin(6), ultimaEtapaNome: '6/7 · Aplicando horários e concluindo (WORKDONE)...');
        await persistir(reg.copyWith(checkpoint: cp));

        var execSeqPrincipal = cp.remoteExecSeqPrincipal ?? 0;
        if (execSeqPrincipal <= 0) {
          try {
            final atribs = await _osService.listarAtribuicoesMoveis(tecUso);
            final alvo = atribs.where((a) => a.woNo == woNo).toList();
            if (alvo.isNotEmpty) {
              execSeqPrincipal = alvo.first.executionInstanceSeq;
              if (taskPrincipal <= 0) taskPrincipal = alvo.first.taskSeq;
            }
          } catch (e) {
            AppLogger.i.warn('OsOfflineSync', 'Não foi possível ler execSeq antes de concluir OS #$woNo', erro: e);
          }
        }

        final ordemTemp = OrdemMovelItem(
          chave: '${woNo}_${taskPrincipal}_$execSeqPrincipal',
          woNo: woNo,
          taskSeq: taskPrincipal,
          executionInstanceSeq: execSeqPrincipal,
          objstate: 'ASSIGNED',
          woObjstate: 'RELEASED',
          enviadaParaCelular: reg.enviarParaMeuCelular,
          titulo: reg.diretriz,
          falhaOriginal: reg.obsInicial,
          mchCode: reg.mchCode,
          mchDesc: '',
          site: reg.site,
          orgCode: reg.orgCode,
        );

        await _osService.sincronizarHorariosEConcluirNoIFS(
          item: ordemTemp,
          textoErrDescrLo: textoPadrao,
          is0800: reg.modoAbertura == ModoAberturaOs.chamado0800,
          isAcomp: reg.modoAbertura == ModoAberturaOs.acompEmergencial,
          dados0800: reg.dados0800,
          dadosAcomp: reg.dadosAcomp,
          pontos: reg.pontos,
          pontosNaoTem: reg.pontosNaoTem,
        );

        cp = cp.copyWith(
          remoteExecSeqPrincipal: execSeqPrincipal > 0 ? execSeqPrincipal : null,
          horariosConcluidos: true,
        );
        await persistir(reg.copyWith(checkpoint: cp, statusSync: 'parcial'));
      }

      // ETAPA 7 — Registrar governança e concluir ciclo offline
      cp = cp.copyWith(etapaAtual: 7, ultimaEtapaNome: '7/7 · OS #$woNo sincronizada!');
      await persistir(reg.copyWith(checkpoint: cp, statusSync: 'sincronizada'));
      await _cofre.registrarOsCriadaNoApp(woNo);
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'OS_OFFLINE_SINCRONIZADA',
        titulo: '${reg.diretriz} (${reg.localId} -> OS #$woNo)',
        subtitulo: '${fotosAtualizadas.length} foto(s) · ${tarefasAtualizadas.length} tarefa(s)',
        status: 'ok',
        referencia: 'OS #$woNo',
        usuarioOverride: tecUso.resourceId,
        detalhes: {
          'localId': reg.localId,
          'woNo': woNo,
          'finalizadaOffline': reg.finalizadaOffline,
          'qtdFotos': fotosAtualizadas.length,
        },
      );
      await _repo.remover(reg.localId);

      return ResultadoSyncOsOffline(
        localId: reg.localId,
        remoteWoNo: woNo,
        sincronizada: true,
        mensagem: reg.finalizadaOffline
            ? '✅ OS Offline sincronizada e concluída como OS #$woNo!'
            : '✅ OS Offline sincronizada como OS #$woNo!',
      );
    } catch (e) {
      final cls = e is IfsError
          ? e
          : classificarErroIfs(status: 0, erro: e.toString(), endpoint: 'OsOfflineSync');
      AppLogger.i.warn(
        'OsOfflineSync',
        'Interrompido na etapa ${cp.etapaAtual} de ${reg.localId}',
        erro: cls.message,
      );
      cp = cp.copyWith(ultimoErro: cls.mensagemAmigavel);
      await persistir(reg.copyWith(
        checkpoint: cp,
        statusSync: (cp.remoteWoNo ?? 0) > 0 ? 'parcial' : 'erro',
      ));

      return ResultadoSyncOsOffline(
        localId: reg.localId,
        remoteWoNo: cp.remoteWoNo,
        sincronizada: false,
        interrompidaSessao: cls.kind == IfsErrorKind.sessionExpired,
        interrompidaRede: cls.kind == IfsErrorKind.offline || cls.kind == IfsErrorKind.server5xx,
        mensagem: cls.mensagemAmigavel,
      );
    }
  }

  /// Vincula uma OS Offline (provisória) diretamente a uma **OS Real que chegou do programador**,
  /// pulando a criação de OS nova no IFS10 (`RN10`).
  ///
  /// Os 4 pontos batidos offline são marcados como ajuste manual para irem **somente para a
  /// Descrição (`ErrDescrLo`)**, sem tentar lançamento retroativo.
  Future<ResultadoSyncOsOffline> vincularESincronizarEmOsReal({
    required OsOfflineRegistro registro,
    required OrdemMovelItem osDestino,
    bool concluirEmWorkdone = false,
    TecnicoMovel? tecnicoOnline,
    void Function(OsOfflineRegistro atualizado)? aoAtualizarProgresso,
  }) async {
    final pontosEdit = <String, bool>{
      ...registro.pontosEditadosManual,
      for (final campo in const ['saida', 'chegada', 'inicioBo', 'fim'])
        if ((registro.pontos[campo] ?? '').trim().isNotEmpty || registro.pontosNaoTem[campo] == true)
          campo: true,
    };
    final regVinculado = registro.copyWith(
      pontosEditadosManual: pontosEdit,
      finalizadaOffline: concluirEmWorkdone,
      checkpoint: registro.checkpoint.copyWith(
        remoteWoNo: osDestino.woNo,
        remoteTaskSeqPrincipal: osDestino.taskSeq,
        remoteExecSeqPrincipal: osDestino.executionInstanceSeq,
        ultimaEtapaNome: 'Vinculando à OS real #${osDestino.woNo}...',
      ),
    );
    return sincronizarUma(
      regVinculado,
      tecnicoOnline: tecnicoOnline,
      aoAtualizarProgresso: aoAtualizarProgresso,
    );
  }
}
