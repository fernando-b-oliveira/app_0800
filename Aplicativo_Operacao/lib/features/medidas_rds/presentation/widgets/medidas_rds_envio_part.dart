part of '../medidas_rds_screen.dart';

extension _MedidasRdsEnvioExt on _MedidasRdsScreenState {
  Future<void> _preSalvar({bool enfileirarNoSync = false}) async {
    final prep = _prepararRegistroParaSalvar();
    final registro = prep.registro;
    if (registro == null) return;
    if (enfileirarNoSync && !await _confirmarAlertasSanidade(prep.alertasSanidade)) return;

    final ehEdicao = _editandoId != null;
    final novaLista = await _service.salvarPreSalvo(registro);
    await _cofre.salvarRdsRascunhoColeta(null);

    if (enfileirarNoSync && widget.syncEngine != null) {
      await widget.syncEngine!.enfileirar(
        SyncJob(
          id: 'RDS_${registro.id}',
          idempotencyKey: 'RDSAVULSO_${registro.id}',
          tipo: SyncJobTipo.rdsAvulso,
          chaveAlvo: 'RDS_${registro.id}',
          descricaoHumana: 'Medidas ${registro.tagPadrao}',
          payload: {'lancamentoId': registro.id, 'lancamento': registro.toJson()},
          criadoEmIso: DateTime.now().toIso8601String(),
        ),
      );
    }

    await _cofre.registrarEvento(
      modulo: 'medidas_rds',
      tipo: 'RDS_PRE_SALVO',
      titulo: '${ehEdicao ? 'Atualizado' : 'Salvo'} — ${registro.estacaoNome}',
      subtitulo: '${_fmtData(_dataHora)} ${_fmtHora(_dataHora)}',
      status: 'pendente',
      referencia: registro.tagPadrao,
      detalhes: _service.montarDetalhesHistorico(registro),
    );
    AppLogger.i.info('MedidasRdsScreen', 'RDS ${registro.tagPadrao} salvo offline (${registro.id})');

    if (!mounted) return;
    await HapticFeedback.mediumImpact();
    _resetarAposSalvar(novaLista);
    _msg(enfileirarNoSync ? 'Salvo na fila offline' : 'Pré-salvo no aparelho');
    widget.onTrocarSubAba(1);
  }

  Future<void> _enviarDiretoOuFila() async {
    if (_enviandoDireto) return;
    final prep = _prepararRegistroParaSalvar();
    final registro = prep.registro;
    if (registro == null) return;
    if (!await _confirmarAlertasSanidade(prep.alertasSanidade)) return;

    if (widget.modoOffline || !IfsClient().temCookies) {
      await _preSalvar(enfileirarNoSync: true);
      return;
    }

    _atualizarUi(() => _enviandoDireto = true);
    try {
      await _service.salvarPreSalvo(registro);
      await _cofre.salvarRdsRascunhoColeta(null);
      final res = await _service.enviarLancamentoParaIfs(registro);
      await _registrarHistoricoEnvio(registro, res);
      final listaAtual = await _service.carregarPreSalvos();
      if (!mounted) return;

      if (res.erroCount == 0) {
        await HapticFeedback.heavyImpact();
        AppLogger.i.info('MedidasRdsScreen', 'RDS ${registro.tagPadrao} enviado (${res.okCount} medidas)');
        _resetarAposSalvar(listaAtual);
        _msg('Medidas enviadas (${res.okCount})');
        widget.onTrocarSubAba(1);
      } else {
        final primeiro = res.erros.first;
        if (widget.syncEngine != null && erroRecuperavelOffline(primeiro)) {
          await widget.syncEngine!.enfileirar(
            SyncJob(
              id: 'RDS_${registro.id}',
              idempotencyKey: 'RDSAVULSO_${registro.id}',
              tipo: SyncJobTipo.rdsAvulso,
              chaveAlvo: 'RDS_${registro.id}',
              descricaoHumana: 'Medidas ${registro.tagPadrao}',
              payload: {'lancamentoId': registro.id, 'lancamento': registro.toJson()},
              criadoEmIso: DateTime.now().toIso8601String(),
            ),
          );
          _resetarAposSalvar(listaAtual);
          _msg('Sem rede · salvo na fila');
          widget.onTrocarSubAba(1);
        } else {
          AppLogger.i.warn('MedidasRdsScreen', 'Erro ao enviar RDS ${registro.tagPadrao}', erro: res.erros.join(' | '));
          _resetarAposSalvar(listaAtual);
          _msg('Erro ao enviar · ver terminal');
          widget.onTrocarSubAba(1);
        }
      }
    } catch (e) {
      AppLogger.i.warn('MedidasRdsScreen', 'Falha no envio RDS ${registro.tagPadrao}', erro: e);
      if (widget.syncEngine != null && erroRecuperavelOffline(e)) {
        await widget.syncEngine!.enfileirar(
          SyncJob(
            id: 'RDS_${registro.id}',
            idempotencyKey: 'RDSAVULSO_${registro.id}',
            tipo: SyncJobTipo.rdsAvulso,
            chaveAlvo: 'RDS_${registro.id}',
            descricaoHumana: 'Medidas ${registro.tagPadrao}',
            payload: {'lancamentoId': registro.id, 'lancamento': registro.toJson()},
            criadoEmIso: DateTime.now().toIso8601String(),
          ),
        );
        final listaAtual = await _service.carregarPreSalvos();
        if (mounted) {
          _resetarAposSalvar(listaAtual);
          _msg('Sem rede · salvo na fila');
          widget.onTrocarSubAba(1);
        }
      } else if (mounted) {
        _msg('Erro ao enviar · ver terminal');
      }
    } finally {
      if (mounted) _atualizarUi(() => _enviandoDireto = false);
    }
  }

  void _resetarAposSalvar(List<LancamentoRdsOffline> novaLista) {
    _atualizarUi(() {
      _lancamentos = novaLista;
      _editandoId = null;
      _lancamentoEditando = null;
      _estacaoSelecionada = null;
      _seletorExpandido = true;
      _filtroTestPoint = 'Todos';
      _obsCtrl.clear();
      _dataHora = DateTime.now();
      for (final c in _controllers.values) {
        c.dispose();
      }
      _controllers.clear();
      _valores.clear();
    });
    _notificarBadge(novaLista);
  }

  void _editarLancamento(LancamentoRdsOffline item) {
    final est = resolverEstacaoRds(
      item.estacaoId,
      catalogoExtras: _catalogoCompleto,
      site: item.site,
      nomeFallback: item.estacaoNome,
      tagFallback: item.tagPadrao,
      parametrosSnapshot: item.parametrosSnapshot,
    );
    unawaited(HapticFeedback.selectionClick());
    _atualizarUi(() {
      _editandoId = item.id;
      _lancamentoEditando = item;
      _estacaoSelecionada = est;
      _seletorExpandido = false;
      _filtroTestPoint = 'Todos';
      _obsCtrl.text = item.observacao;
      _dataHora = DateTime.tryParse(item.dataHoraIso) ?? DateTime.now();
      _inicializarControllersParaEstacao(est, iniciais: item.valores);
    });
    _salvarRascunhoColeta();
    widget.onTrocarSubAba(0);
  }

  Future<void> _cancelarNoIfs(LancamentoRdsOffline item) async {
    _atualizarUi(() => _enviandoId = item.id);
    final msg = await executarFluxoCancelarRds(context: context, service: _service, item: item, catalogo: _catalogoCompleto);
    if (!mounted) return;
    _atualizarUi(() => _enviandoId = null);
    await _carregarLista();
    if (msg != null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _excluirLancamento(LancamentoRdsOffline item) async {
    final c = FieldOpsColors.of(context);
    final conf = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.danger),
        ),
        title: Text('Excluir lançamento?', style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
        content: Text(
          'Remover medidas de "${item.estacaoNome}" do celular?${item.chavesCancelaveis.isEmpty ? '' : '\n\n⚠️ ${item.chavesCancelaveis.length} medida(s) já estão no IFS e continuam contando. Para tirá-las de lá, use "Cancelar no IFS".'}',
          style: TextStyle(color: c.textSecondary),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Excluir'),
          ),
        ],
      ),
    );
    if (conf != true) return;
    final novaLista = await _service.excluirPreSalvo(item.id);
    if (widget.syncEngine != null) {
      await widget.syncEngine!.removerPorAlvo('RDS_${item.id}');
    }
    await _cofre.registrarEvento(
      modulo: 'medidas_rds',
      tipo: 'RDS_EXCLUIDO',
      titulo: 'Excluído — ${item.estacaoNome}',
      subtitulo: _fmtData(DateTime.tryParse(item.dataHoraIso) ?? DateTime.now()),
      status: 'cancelado',
      referencia: item.tagPadrao,
      detalhes: _service.montarDetalhesHistorico(item),
    );
    if (!mounted) return;
    _atualizarUi(() => _lancamentos = novaLista);
    _notificarBadge(novaLista);
    _msg('Lançamento excluído');
  }

  Future<void> _registrarHistoricoEnvio(LancamentoRdsOffline item, ResultadoEnvioRds res) async {
    final atual = res.lancamentoAtualizado;
    final st = atual.status == 'enviado'
        ? 'ok'
        : (res.okCount > 0 || atual.enviadosCodigos.isNotEmpty ? 'parcial' : 'erro');
    final tipo = st == 'ok' ? 'RDS_ENVIADO' : (st == 'parcial' ? 'RDS_PARCIAL' : 'RDS_ERRO');
    final dt = DateTime.tryParse(atual.dataHoraIso) ?? DateTime.now();
    await _cofre.registrarEvento(
      modulo: 'medidas_rds',
      tipo: tipo,
      titulo: '${st == 'ok' ? 'Lançado no IFS' : (st == 'parcial' ? 'Parcial' : 'Erro')} — ${atual.estacaoNome}',
      subtitulo: '${_fmtData(dt)} ${_fmtHora(dt)} · ${res.okCount} ok, ${res.erroCount} erro(s)',
      status: st,
      referencia: atual.tagPadrao,
      detalhes: _service.montarDetalhesHistorico(atual, erros: res.erros),
    );
  }

  Future<void> _enviarUm(LancamentoRdsOffline item) async {
    if (_enviandoId != null || _enviandoTodos) return;
    _atualizarUi(() => _enviandoId = item.id);
    try {
      final res = await _service.enviarLancamentoParaIfs(item);
      await _registrarHistoricoEnvio(item, res);
      await _carregarLista();
      if (!mounted) return;
      if (res.erroCount == 0) {
        await HapticFeedback.heavyImpact();
        AppLogger.i.info('MedidasRdsScreen', 'RDS ${item.tagPadrao} enviado (${res.okCount})');
        _msg('Medidas enviadas');
      } else {
        AppLogger.i.warn('MedidasRdsScreen', 'Envio parcial RDS ${item.tagPadrao}', erro: res.erros.join(' | '));
        _msg('Envio parcial · ver terminal');
      }
    } catch (e) {
      AppLogger.i.warn('MedidasRdsScreen', 'Erro ao enviar RDS ${item.tagPadrao}', erro: e);
      _msg('Erro ao enviar · ver terminal');
    } finally {
      if (mounted) _atualizarUi(() => _enviandoId = null);
    }
  }

  Future<void> _enviarTodos() async {
    final pendentes = _lancamentos.where((e) => e.pendenteEnvio).toList();
    if (pendentes.isEmpty || _enviandoTodos) return;
    _atualizarUi(() => _enviandoTodos = true);
    int totalOk = 0;
    int totalErr = 0;
    try {
      for (final item in pendentes) {
        _atualizarUi(() => _enviandoId = item.id);
        final res = await _service.enviarLancamentoParaIfs(item);
        await _registrarHistoricoEnvio(item, res);
        totalOk += res.okCount;
        totalErr += res.erroCount;
      }
      await _carregarLista();
      if (mounted) {
        await HapticFeedback.heavyImpact();
        _msg(totalErr == 0 ? 'Enviados ($totalOk)' : 'Parcial · ver terminal');
      }
    } finally {
      if (mounted) {
        _atualizarUi(() {
          _enviandoTodos = false;
          _enviandoId = null;
        });
      }
    }
  }

}
