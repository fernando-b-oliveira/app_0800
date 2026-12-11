part of '../os_rota_card.dart';

extension _OsRotaCardOperacoesExt on _OsRotaCardState {
  Future<void> _baterPonto(ExecucaoTarefaMovel exec, String acao) async {
    if (_ocupadoTaskSeq != null) return;
    final stAtual = _estadoAtualExec(exec);
    String? prePausa;
    if (acao == 'pausar') {
      _estadosAntesPausa['${exec.taskSeq}'] = stAtual;
    } else if (acao == 'retomar') {
      final salvo = (_estadosAntesPausa['${exec.taskSeq}'] ?? '').trim().toUpperCase();
      if (salvo.isNotEmpty) {
        prePausa = salvo;
      } else if ((exec.workStartIso ?? '').trim().isEmpty) {
        prePausa = 'ONROUTE';
      }
    }

    if (widget.syncEngine != null) {
      final novoOffline = _estadoOtimistaRotaOffline(acao, estadoAntesPausa: prePausa);
      final sufixo = (acao == 'pausar' || acao == 'retomar')
          ? '${acao}_${DateTime.now().millisecondsSinceEpoch}'
          : acao;
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = novoOffline;
        if (acao == 'retomar' || acao == 'iniciar' || acao == 'iniciar_direto') {
          _estadosAntesPausa.remove('${exec.taskSeq}');
        }
      });
      widget.onChanged();
      unawaited(widget.onSalvarAgora?.call());
      await widget.syncEngine!.enfileirar(
        SyncJob(
          id: 'RP_${widget.item.woNo}_${exec.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
          idempotencyKey: 'ROTAPONTO_${widget.item.woNo}_${exec.taskSeq}_$sufixo',
          tipo: SyncJobTipo.rotaPonto,
          chaveAlvo: 'WO_${widget.item.woNo}',
          descricaoHumana: 'Ponto ${rotuloEstadoExec(novoOffline).texto} · ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tar. ${exec.taskSeq}'}',
          payload: {
            'taskSeq': exec.taskSeq,
            'execSeq': exec.executionInstanceSeq,
            'acao': acao,
            'currentState': stAtual,
            if (prePausa != null && prePausa.isNotEmpty) 'estadoAntesPausa': prePausa,
          },
          criadoEmIso: DateTime.now().toIso8601String(),
        ),
      );
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'ROTA_PONTO_${novoOffline.toUpperCase()}',
        titulo: 'Ponto ${rotuloEstadoExec(novoOffline).texto} · ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tar. ${exec.taskSeq}'}',
        subtitulo: 'OS #${widget.item.woNo} · enviando em segundo plano',
        status: 'pendente',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
      AppLogger.i.info('OsRotaCard', 'Ponto $novoOffline enfileirado (OS #${widget.item.woNo} / Tar. ${exec.taskSeq})');
      await HapticFeedback.mediumImpact();
      widget.onMsg('Ponto salvo · enviando');
      unawaited(widget.syncEngine!.sincronizarPendentes(filtrarChaveAlvo: 'WO_${widget.item.woNo}'));
      _sincronizarModoFocoRota(exec, novoOffline);
      return;
    }

    _atualizarUi(() => _ocupadoTaskSeq = exec.taskSeq);
    try {
      final novoSt = await widget.service.executarPontoTarefaRota(
        taskSeq: exec.taskSeq,
        execSeq: exec.executionInstanceSeq,
        acao: acao,
        currentState: stAtual,
        estadoAntesPausa: prePausa,
      );
      if (!mounted) return;
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = novoSt;
        if (acao == 'retomar' || acao == 'iniciar' || acao == 'iniciar_direto') {
          _estadosAntesPausa.remove('${exec.taskSeq}');
        }
      });
      widget.onChanged();
      unawaited(widget.onSalvarAgora?.call());
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'ROTA_PONTO_${novoSt.toUpperCase()}',
        titulo: 'Ponto $novoSt · ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tar. ${exec.taskSeq}'}',
        subtitulo: 'OS #${widget.item.woNo} · Tarefa ${exec.taskSeq}',
        status: 'ok',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
      await HapticFeedback.mediumImpact();
      widget.onMsg('Ponto registrado');
      _sincronizarModoFocoRota(exec, novoSt);
    } catch (e) {
      AppLogger.i.warn('OsRotaCard', 'Erro ponto $acao tarefa ${exec.taskSeq}', erro: e);
      widget.onMsg('Erro no ponto · ver terminal');
    } finally {
      _atualizarUi(() => _ocupadoTaskSeq = null);
    }
  }

  ExecucaoTarefaMovel? _referenciaExecParaRetorno(List<ExecucaoTarefaMovel> atrib) {
    if (atrib.isEmpty) return null;
    final savedTaskSeq = int.tryParse('${_retornoBase['taskSeq'] ?? 0}') ?? 0;
    if (savedTaskSeq > 0) {
      for (final a in atrib) {
        if (a.taskSeq == savedTaskSeq) return a;
      }
    }
    for (var i = atrib.length - 1; i >= 0; i--) {
      if (kEstadosFinaisExec.contains(_estadoAtualExec(atrib[i]))) return atrib[i];
    }
    for (var i = atrib.length - 1; i >= 0; i--) {
      if (_estadoAtualExec(atrib[i]) == 'WORKSTARTED') return atrib[i];
    }
    return atrib.last;
  }

  Future<Map<String, dynamic>> _baterRetornoBase(
    ExecucaoTarefaMovel exec, {
    required bool iniciar,
  }) async {
    final now = DateTime.now();
    final nowIso = now.toIso8601String();
    final hora = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final acao = iniciar ? 'retorno_iniciar' : 'retorno_parar';
    final objId = exec.actualObjectId.trim();
    final prev = Map<String, dynamic>.from(_retornoBase);

    final novoEstadoRetorno = <String, dynamic>{
      'ativo': iniciar,
      'taskSeq': exec.taskSeq,
      'executionInstanceSeq': exec.executionInstanceSeq,
      'objectId': objId,
      'inicioIso': iniciar ? nowIso : (prev['inicioIso'] ?? nowIso),
      'inicioHora': iniciar ? hora : (prev['inicioHora'] ?? hora),
      if (!iniciar) 'fimIso': nowIso,
      if (!iniciar) 'fimHora': hora,
    };

    final todasFinais = widget.item.atribuicoes.isNotEmpty &&
        widget.item.atribuicoes.every(
          (a) => kEstadosFinaisExec.contains(_estadoAtualExec(a)),
        );
    final concluirOsAoFinal = !iniciar && todasFinais;

    void aplicarLocal() {
      widget.rascunho['retornoBase'] = Map<String, dynamic>.from(novoEstadoRetorno);
      if (concluirOsAoFinal) {
        widget.item.woObjstate = 'WORKDONE';
        widget.item.objstate = 'COMPLETED';
      }
      widget.onChanged();
    }

    if (widget.syncEngine != null) {
      aplicarLocal();
      await widget.syncEngine!.enfileirar(
        SyncJob(
          id: 'RET_${widget.item.woNo}_${exec.taskSeq}_${now.millisecondsSinceEpoch}',
          idempotencyKey: 'ROTARET_${widget.item.woNo}_${exec.taskSeq}_${acao}_${now.millisecondsSinceEpoch}',
          tipo: SyncJobTipo.rotaPonto,
          chaveAlvo: 'WO_${widget.item.woNo}',
          descricaoHumana: iniciar
              ? 'Iniciar retorno p/ MSGÁS (${objId.isNotEmpty ? objId : 'OS #${widget.item.woNo}'})'
              : 'Cheguei na MSGÁS · Parar retorno (${objId.isNotEmpty ? objId : 'OS #${widget.item.woNo}'})',
          payload: {
            'woNo': widget.item.woNo,
            'taskSeq': exec.taskSeq,
            'execSeq': exec.executionInstanceSeq,
            'acao': acao,
            'currentState': _estadoAtualExec(exec),
            'timestampIso': nowIso,
            if (concluirOsAoFinal) 'concluirOsAoFinal': true,
          },
          criadoEmIso: nowIso,
        ),
      );
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: iniciar ? 'ROTA_RETORNO_INICIADO' : 'ROTA_RETORNO_CONCLUIDO',
        titulo: iniciar
            ? 'Retorno p/ MSGÁS iniciado · ${objId.isNotEmpty ? objId : 'Tar. ${exec.taskSeq}'}'
            : 'Chegada na MSGÁS registrada · ${objId.isNotEmpty ? objId : 'Tar. ${exec.taskSeq}'}',
        subtitulo: 'OS #${widget.item.woNo} · enviando em segundo plano',
        status: 'pendente',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
      await HapticFeedback.mediumImpact();
      widget.onMsg(iniciar
          ? '🚗 Retorno p/ MSGÁS iniciado ($hora) — OS permanece visível até chegar na MSGÁS'
          : (concluirOsAoFinal
              ? '🏁 Chegada na MSGÁS registrada ($hora) · OS #${widget.item.woNo} concluída!'
              : '🏁 Chegada na MSGÁS registrada ($hora)'));
      unawaited(widget.syncEngine!.sincronizarPendentes(filtrarChaveAlvo: 'WO_${widget.item.woNo}'));
      return novoEstadoRetorno;
    }

    _atualizarUi(() => _ocupadoRetorno = true);
    try {
      await widget.service.executarPontoTarefaRota(
        taskSeq: exec.taskSeq,
        execSeq: exec.executionInstanceSeq,
        acao: acao,
        currentState: _estadoAtualExec(exec),
        timestampIso: nowIso,
      );
      if (concluirOsAoFinal) {
        await widget.service.concluirOsRotaParaWorkdoneNoIfs(widget.item.woNo);
      }
      aplicarLocal();
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: iniciar ? 'ROTA_RETORNO_INICIADO' : 'ROTA_RETORNO_CONCLUIDO',
        titulo: iniciar
            ? 'Retorno p/ MSGÁS iniciado · ${objId.isNotEmpty ? objId : 'Tar. ${exec.taskSeq}'}'
            : 'Chegada na MSGÁS registrada · ${objId.isNotEmpty ? objId : 'Tar. ${exec.taskSeq}'}',
        subtitulo: 'OS #${widget.item.woNo} · Tarefa ${exec.taskSeq}',
        status: 'ok',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
      await HapticFeedback.mediumImpact();
      if (concluirOsAoFinal) {
        widget.onMsg('🏁 Retorno encerrado na MSGÁS ($hora) e OS #${widget.item.woNo} concluída (WORKDONE)!');
        await widget.onRecarregarLista();
      } else {
        widget.onMsg(iniciar
            ? '🚗 Retorno p/ MSGÁS registrado ($hora) — OS permanece visível até chegar na MSGÁS'
            : '🏁 Retorno encerrado na MSGÁS ($hora)');
      }
    } catch (e) {
      AppLogger.i.warn('OsRotaCard', 'Erro ao registrar retorno $acao', erro: e);
      widget.onMsg('❌ Erro no ponto de retorno: ${limparPrefixoException(e.toString())}');
    } finally {
      _atualizarUi(() => _ocupadoRetorno = false);
    }
    return _retornoBase;
  }

  Future<bool> _marcarIncompleta(ExecucaoTarefaMovel exec) async {
    if (_ocupadoTaskSeq != null) return false;
    final c = FieldOpsColors.of(context);
    final motivos = await widget.service.listarMotivosIncompleto();
    if (!mounted) return false;

    String selCause = motivos.first.causeId;
    final obsCtrl = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: c.danger.withOpacity(0.75)),
          ),
          title: Text(
            'Marcar Estação Incompleta',
            style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tarefa ${exec.taskSeq}'} · ${exec.description}',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.accentSoft),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  value: selCause,
                  isExpanded: true,
                  dropdownColor: c.surface,
                  style: TextStyle(color: c.textPrimary, fontSize: 12.5, fontWeight: FontWeight.w600),
                  decoration: InputDecoration(
                    labelText: 'Motivo oficial IFS10 *',
                    labelStyle: TextStyle(color: c.accentSoft),
                    filled: true,
                    fillColor: c.inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  items: motivos
                      .map((m) => DropdownMenuItem(
                            value: m.causeId,
                            child: Text('${m.causeId} · ${m.description}', overflow: TextOverflow.ellipsis),
                          ))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlg(() => selCause = v);
                  },
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: obsCtrl,
                  maxLines: 2,
                  style: TextStyle(color: c.textPrimary, fontSize: 12.5),
                  decoration: InputDecoration(
                    labelText: 'Observação (opcional)',
                    labelStyle: TextStyle(color: c.textMuted),
                    filled: true,
                    fillColor: c.inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Confirmar Incompleta'),
            ),
          ],
        ),
      ),
    );
    final comentario = obsCtrl.text.trim();
    obsCtrl.dispose();
    if (confirmar != true) return false;

    _atualizarUi(() => _ocupadoTaskSeq = exec.taskSeq);
    try {
      final novoSt = await widget.service.marcarTarefaIncompletaNoIfs(
        taskSeq: exec.taskSeq,
        execSeq: exec.executionInstanceSeq,
        causeId: selCause,
        comentario: comentario,
      );
      if (!mounted) return false;
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = novoSt;
      });
      unawaited(ModoFocoController.instance.encerrarFoco(woNo: widget.item.woNo, taskSeq: exec.taskSeq));
      widget.onChanged();
      unawaited(widget.onSalvarAgora?.call());
      widget.onMsg('↩️ Tarefa #${exec.taskSeq} marcada como Incompleta ($selCause).');
      return true;
    } catch (e) {
      widget.onMsg('❌ Erro ao marcar incompleta: ${limparPrefixoException(e.toString())}');
      return false;
    } finally {
      _atualizarUi(() => _ocupadoTaskSeq = null);
    }
  }

  LancamentoRdsOffline _montarLancamentoDaTarefa(
    ExecucaoTarefaMovel exec,
    EstacaoPrimordial est,
    Map<String, ValorParametroRds> valores,
  ) {
    final nowIso = DateTime.now().toIso8601String();
    return LancamentoRdsOffline(
      id: 'ROTA_${widget.item.woNo}_${exec.taskSeq}',
      estacaoId: est.id,
      estacaoNome: est.nome,
      tagPadrao: est.tagPadrao,
      site: est.site,
      dataHoraIso: nowIso,
      criadoEmIso: nowIso,
      status: 'pendente',
      valores: valores,
      parametrosSnapshot: est.parametros,
    );
  }

  Future<void> _preSalvarEstacaoOffline(ExecucaoTarefaMovel exec, EstacaoPrimordial est) async {
    final valores = _lerValoresTask(exec.taskSeq, est);
    final preenc = valores.values.where((v) => v.naoTem || v.valor.trim().isNotEmpty).length;
    if (preenc == 0 && _falhasDaTarefa(exec).isEmpty) {
      widget.onMsg('Preencha ao menos 1 medida ou aponte uma falha antes de pré-salvar.');
      return;
    }
    final lanc = _montarLancamentoDaTarefa(exec, est, valores);
    await _rdsService.salvarPreSalvo(lanc);
    widget.onChanged();
    await _cofre.registrarEvento(
      modulo: 'medidas_rds',
      tipo: 'ROTA_ESTACAO_PRE_SALVA',
      titulo: 'Pré-salvo em Rota — ${est.nome}',
      subtitulo: 'OS #${widget.item.woNo} · Tar. ${exec.taskSeq} ($preenc item(ns))',
      status: 'pendente',
      referencia: est.tagPadrao,
      detalhes: _rdsService.montarDetalhesHistorico(lanc),
    );
    await HapticFeedback.lightImpact();
    widget.onMsg('💾 Medidas de ${est.tagPadrao} pré-salvas offline no dispositivo!');
  }

  ContextoLacre _ctxLacre(ExecucaoTarefaMovel exec) => ContextoLacre(
        woNo: widget.item.woNo,
        taskSeq: exec.taskSeq,
        contract: exec.site.trim().isNotEmpty ? exec.site.trim() : 'CGR',
        objetoTarefa: exec.actualObjectId.trim(),
        usuario: widget.tecnico.resourceId,
        syncEngine: widget.syncEngine,
      );

  /// Lacre também na nota da tarefa: falhas primeiro, linhas de lacre por último (v3.8.4).
  Future<String?> _notaComLacre(ExecucaoTarefaMovel exec, String? nota) async {
    final linhas = await TrocasLacreStore().linhasNotaDaTarefa(widget.item.woNo, exec.taskSeq);
    if (linhas.isEmpty) return nota;
    return mesclarLinhasLacreNaNota(nota ?? exec.inspectionNote, linhas);
  }
  Future<bool> _enviarEConcluirEstacao(
    ExecucaoTarefaMovel exec,
    EstacaoPrimordial? est,
    List<ParametroRds> paramsVisiveis, {
    bool iniciarRetornoBase = false,
    bool jaValidouLacre = false,
  }) async {
    if (_ocupadoTaskSeq != null) return false;
    await widget.onSalvarAgora?.call();
    if (!mounted) return false;
    if (!jaValidouLacre &&
        !await LacreGate().liberarConclusao(
          context,
          _ctxLacre(exec),
          descricao: '${exec.description} ${exec.actualObjectDescription}',
        )) {
      return false;
    }
    if (!mounted) return false;
    final dispararRetorno = iniciarRetornoBase || (_iniciarRetornoPorTask[exec.taskSeq] == true);
    final perfil = perfilServicoOs(_resolverTipoServico(exec: exec, est: est).efetivo);

    var medidasEnfileiradasOffline = false;
    LancamentoRdsOffline? lancParaConclusao;
    if (est != null && exec.actualObjectId.trim().isNotEmpty) {
      final valores = _lerValoresTask(exec.taskSeq, est);
      for (final p in paramsVisiveis) {
        final v = valores[p.chaveParametro];
        if (v != null && !v.naoTem && v.valor.trim().isNotEmpty) {
          if (normalizarValorMedida(v.valor) == null) {
            widget.onMsg('❌ Valor numérico inválido em: ${p.nome}');
            return false;
          }
        }
      }
      final lanc = _montarLancamentoDaTarefa(exec, est, valores);
      lancParaConclusao = lanc;
      final prontos = itensProntosParaEnvio(lanc, estacao: est);
      if (prontos.isEmpty && paramsVisiveis.isNotEmpty) {
        final okSemMedidas = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Concluir sem preenchimentos?'),
            content: Text(
              'Nenhuma medição ou item de ${perfil.rotulo} foi preenchido para ${est.tagPadrao}. Deseja concluir mesmo assim?',
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Voltar')),
              ElevatedButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Concluir')),
            ],
          ),
        );
        if (okSemMedidas != true) return false;
      }

      _atualizarUi(() => _ocupadoTaskSeq = exec.taskSeq);
      try {
        if (prontos.isNotEmpty) {
          final resEnvio = await _rdsService.enviarLancamentoParaIfs(lanc);
          if (resEnvio.erroCount > 0) {
            final primeiroErro = resEnvio.erros.isNotEmpty ? resEnvio.erros.first : 'Erro no envio';
            if (widget.syncEngine != null && erroRecuperavelOffline(primeiroErro)) {
              await _rdsService.salvarPreSalvo(lanc);
              await widget.syncEngine!.enfileirar(
                SyncJob(
                  id: 'RM_${widget.item.woNo}_${exec.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
                  idempotencyKey: 'ROTAMED_${widget.item.woNo}_${exec.taskSeq}',
                  tipo: SyncJobTipo.rotaMedida,
                  chaveAlvo: 'WO_${widget.item.woNo}',
                  descricaoHumana: 'Medidas RDS ${est.tagPadrao} · OS #${widget.item.woNo}',
                  payload: {'lancamento': lanc.toJson()},
                  criadoEmIso: DateTime.now().toIso8601String(),
                ),
              );
              medidasEnfileiradasOffline = true;
            } else {
              widget.onMsg(
                '⚠️ ${est.tagPadrao}: ${resEnvio.okCount} medida(s) enviada(s), ${resEnvio.erroCount} erro(s) ($primeiroErro). Corrija ou marque "Não tem".',
              );
              _atualizarUi(() => _ocupadoTaskSeq = null);
              return false;
            }
          }
        }
      } catch (e) {
        if (widget.syncEngine != null && erroRecuperavelOffline(e)) {
          await _rdsService.salvarPreSalvo(lanc);
          await widget.syncEngine!.enfileirar(
            SyncJob(
              id: 'RM_${widget.item.woNo}_${exec.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
              idempotencyKey: 'ROTAMED_${widget.item.woNo}_${exec.taskSeq}',
              tipo: SyncJobTipo.rotaMedida,
              chaveAlvo: 'WO_${widget.item.woNo}',
              descricaoHumana: 'Medidas RDS ${est.tagPadrao} · OS #${widget.item.woNo}',
              payload: {'lancamento': lanc.toJson()},
              criadoEmIso: DateTime.now().toIso8601String(),
            ),
          );
          medidasEnfileiradasOffline = true;
        } else {
          widget.onMsg('❌ Erro ao enviar medidas: ${limparPrefixoException(e.toString())}');
          _atualizarUi(() => _ocupadoTaskSeq = null);
          return false;
        }
      }
    } else {
      _atualizarUi(() => _ocupadoTaskSeq = exec.taskSeq);
    }

    var concluiuOk = false;
    try {
      final falhas = _falhasDaTarefa(exec);
      final notaLimpa = await _notaComLacre(exec, falhas.isNotEmpty ? formatarNotaInspecaoPainel(falhas) : null);
      if (medidasEnfileiradasOffline) {
        throw const IfsError(
          kind: IfsErrorKind.offline,
          status: 0,
          message: 'Medidas enfileiradas offline',
        );
      }
      final manterAbertaPorRetorno = dispararRetorno || _retornoBase['ativo'] == true;
      final concluiuOsPai = await widget.service.concluirTarefaRotaNoIfs(
        woNo: widget.item.woNo,
        taskSeq: exec.taskSeq,
        execSeq: exec.executionInstanceSeq,
        notaInspecao: notaLimpa,
        tentarConcluirOsSeTodasFinais: !manterAbertaPorRetorno,
      );
      if (!mounted) return true;
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = 'COMPLETED';
        if (_tarefaExpandida == exec.taskSeq) _tarefaExpandida = 0;
      });
      unawaited(ModoFocoController.instance.encerrarFoco(woNo: widget.item.woNo, taskSeq: exec.taskSeq));
      widget.onChanged();
      unawaited(widget.onSalvarAgora?.call());
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'ROTA_ESTACAO_CONCLUIDA',
        titulo: 'Estação concluída · ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : exec.description}',
        subtitulo: 'OS #${widget.item.woNo} · Tar. ${exec.taskSeq}${notaLimpa != null ? ' (com falha p/ painel)' : ''}',
        status: 'ok',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
      await HapticFeedback.heavyImpact();
      if (dispararRetorno) {
        await _baterRetornoBase(exec, iniciar: true);
      }
      if (concluiuOsPai && !manterAbertaPorRetorno) {
        widget.item.woObjstate = 'WORKDONE';
        widget.item.objstate = 'COMPLETED';
        widget.onMsg('✅ Último ponto concluído e OS #${widget.item.woNo} marcada como WORKDONE (enviada ao painel)!');
        await widget.onRecarregarLista();
      } else if (!dispararRetorno) {
        widget.onMsg('✅ ${perfil.rotuloCurto} ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tar. ${exec.taskSeq}'} concluída!');
      }
      concluiuOk = true;
    } catch (e) {
      final falhas = _falhasDaTarefa(exec);
      final notaLimpa = await _notaComLacre(exec, falhas.isNotEmpty ? formatarNotaInspecaoPainel(falhas) : null);
      if (widget.syncEngine != null && erroRecuperavelOffline(e)) {
        await _enfileirarConclusaoEstacaoOffline(
          exec: exec,
          notaLimpa: notaLimpa,
          dispararRetorno: dispararRetorno,
          registrarEvento: lancParaConclusao != null,
        );
        unawaited(ModoFocoController.instance.encerrarFoco(woNo: widget.item.woNo, taskSeq: exec.taskSeq));
        unawaited(widget.onSalvarAgora?.call());
        widget.onMsg(
          lancParaConclusao != null
              ? '📥 Ponto salvo offline na fila! Use "Sincronizar OS" ao reconectar.'
              : '📥 Tarefa salva offline na fila de sincronização!',
        );
        concluiuOk = true;
      } else {
        unawaited(widget.onSalvarAgora?.call());
        widget.onMsg('❌ Erro ao concluir estação: ${limparPrefixoException(e.toString())}');
        concluiuOk = false;
      }
    } finally {
      _atualizarUi(() => _ocupadoTaskSeq = null);
    }
    return concluiuOk;
  }

  Future<void> _enfileirarConclusaoEstacaoOffline({
    required ExecucaoTarefaMovel exec,
    required String? notaLimpa,
    required bool dispararRetorno,
    required bool registrarEvento,
  }) async {
    final manterAbertaPorRetorno = dispararRetorno || _retornoBase['ativo'] == true;
    await widget.syncEngine!.enfileirar(
      SyncJob(
        id: 'RC_${widget.item.woNo}_${exec.taskSeq}_${DateTime.now().millisecondsSinceEpoch}',
        idempotencyKey: 'ROTACONC_${widget.item.woNo}_${exec.taskSeq}',
        tipo: SyncJobTipo.rotaConcluirEstacao,
        chaveAlvo: 'WO_${widget.item.woNo}',
        descricaoHumana: 'Concluir ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : 'Tar. ${exec.taskSeq}'} · OS #${widget.item.woNo}',
        payload: {
          'woNo': widget.item.woNo,
          'taskSeq': exec.taskSeq,
          'execSeq': exec.executionInstanceSeq,
          'notaInspecao': notaLimpa,
          'tentarConcluirOsSeTodasFinais': !manterAbertaPorRetorno,
        },
        criadoEmIso: DateTime.now().toIso8601String(),
      ),
    );
    if (mounted) {
      _atualizarUi(() {
        _estadosLocais['${exec.taskSeq}'] = 'COMPLETED';
        if (_tarefaExpandida == exec.taskSeq) _tarefaExpandida = 0;
        if (!manterAbertaPorRetorno) {
          _marcarOsPaiConcluidaSeTodasFinais();
        }
      });
    }
    widget.onChanged();
    if (registrarEvento) {
      await _cofre.registrarEvento(
        modulo: 'os_movel',
        tipo: 'ROTA_ESTACAO_CONCLUIDA',
        titulo: 'Estação concluída offline · ${exec.actualObjectId.isNotEmpty ? exec.actualObjectId : exec.description}',
        subtitulo: 'Salva na fila de sincronização (OS #${widget.item.woNo})',
        status: 'pendente',
        referencia: 'OS #${widget.item.woNo}',
        usuarioOverride: widget.tecnico.resourceId,
      );
    }
    await HapticFeedback.heavyImpact();
    if (dispararRetorno) {
      await _baterRetornoBase(exec, iniciar: true);
    }
  }

  Future<void> _concluirOsPaiParaWorkdone() async {
    if (_concluindoOs) return;
    _atualizarUi(() => _concluindoOs = true);
    try {
      await widget.service.concluirOsRotaParaWorkdoneNoIfs(widget.item.woNo);
      widget.item.woObjstate = 'WORKDONE';
      widget.item.objstate = 'COMPLETED';
      widget.onMsg('✅ OS de Rota #${widget.item.woNo} marcada como Serviço Concluído (WORKDONE)!');
      await widget.onRecarregarLista();
    } catch (e) {
      widget.onMsg('❌ Erro ao concluir OS: ${limparPrefixoException(e.toString())}');
    } finally {
      _atualizarUi(() => _concluindoOs = false);
    }
  }
}
