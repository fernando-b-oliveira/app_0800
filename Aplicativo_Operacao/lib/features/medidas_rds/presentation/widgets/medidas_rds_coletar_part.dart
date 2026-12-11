part of '../medidas_rds_screen.dart';

extension _MedidasRdsColetarExt on _MedidasRdsScreenState {
  Widget _heroHeaderRds({required String titulo, required String subtitulo, required int pendentes}) {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [c.heroGradStart, c.heroGradEnd],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: c.heroBorder),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: const Color(0xFFFBBF24).withOpacity(0.20),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFFBBF24).withOpacity(0.7)),
            ),
            alignment: Alignment.center,
            child: const Icon(Icons.speed_rounded, color: Color(0xFFFBBF24), size: 21),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: TextStyle(fontSize: 13.5, color: c.heroTitle, fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(subtitulo, style: TextStyle(fontSize: 11, color: c.heroSubtitle, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          if (pendentes > 0)
            InkWell(
              onTap: () => widget.onTrocarSubAba(1),
              borderRadius: BorderRadius.circular(99),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B).withOpacity(0.24),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Text(
                  '$pendentes pend.',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFFDE68A)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildColetar() {
    final c = FieldOpsColors.of(context);
    final catalogo = _catalogoCompleto;
    final est = _estacaoSelecionada;
    final pendentesCount = _lancamentos.where((e) => e.pendenteEnvio).length;
    final modoOnline = !widget.modoOffline && IfsClient().temCookies;

    final cfgEstacao = est == null ? null : _cofre.obterRdsConfigEstacao(est.chaveUnica);
    final personalizacao = est == null
        ? (ativos: const <ParametroRds>[], silenciados: const <ParametroRds>[])
        : aplicarPersonalizacaoParametrosRds(est.parametros, cfgEstacao, estacaoId: est.id);

    final tpsDisponiveis = <String>{'Todos'};
    final paramsFiltrados = <ParametroRds>[];
    int contPreenchidos = 0;
    int contNaoTem = 0;
    if (est != null) {
      for (final p in personalizacao.ativos) {
        if (p.testPointPadrao.trim().isNotEmpty) {
          tpsDisponiveis.add(p.testPointPadrao.trim());
        }
        if (_filtroTestPoint == 'Todos' || p.testPointPadrao.trim() == _filtroTestPoint) {
          paramsFiltrados.add(p);
        }
        final v = _valores[p.chaveParametro];
        final temTxt = (_controllers[p.chaveParametro]?.text ?? v?.valor ?? '').trim().isNotEmpty;
        if (v?.naoTem == true) {
          contNaoTem++;
        } else if (temTxt) {
          contPreenchidos++;
        }
      }
    }

    final chavesJaEnviadas = _lancamentoEditando?.enviadosCodigos.toSet() ?? const <String>{};

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 30),
      children: [
        if (widget.syncEngine != null)
          ValueListenableBuilder<SyncEngineState>(
            valueListenable: widget.syncEngine!.state,
            builder: (context, syncState, _) {
              return SyncStatusBar(
                offlineOuCache: widget.modoOffline || !IfsClient().temCookies,
                sessaoExpirada: syncState.bloqueadoSessao,
                sincronizando: syncState.sincronizando,
                outboxCount: syncState.pendentesCount + syncState.errosRegraCount,
                avisoExtra: syncState.ultimoAviso,
                onSincronizar: () async {
                  if (syncState.errosRegraCount > 0) {
                    await widget.syncEngine!.reabilitarErrosRegra();
                  }
                  final r = await widget.syncEngine!.sincronizarPendentes();
                  if (!mounted) return;
                  _msg(r.erroCount == 0 ? 'Sincronizado' : 'Erro na fila · ver terminal');
                },
                onReconectar: widget.onSolicitarLogin,
              );
            },
          ),
        _heroHeaderRds(
          titulo: 'Coleta de Medidas RDS',
          subtitulo: '${catalogo.length} estações · Busca local + IFS10',
          pendentes: pendentesCount,
        ),
        const SizedBox(height: 10),
        if (_editandoId != null)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: c.accent.withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.accent),
            ),
            child: Row(
              children: [
                Icon(Icons.edit_note_rounded, color: c.accent, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Editando lançamento (${chavesJaEnviadas.length} já enviado(s))',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
                TextButton(onPressed: _limparFormulario, child: const Text('Cancelar')),
              ],
            ),
          ),
        Container(
          padding: const EdgeInsets.all(13),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'DATA E HORÁRIO',
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accentSoft, letterSpacing: 0.4),
                  ),
                  InkWell(
                    onTap: () {
                      unawaited(HapticFeedback.lightImpact());
                      _atualizarUi(() => _dataHora = DateTime.now());
                      _salvarRascunhoColeta();
                    },
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: c.accent.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: c.accent.withOpacity(0.55)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.refresh_rounded, size: 13, color: c.accent),
                          const SizedBox(width: 4),
                          Text('Agora', style: TextStyle(fontSize: 11, color: c.accentSoft, fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 9),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.textPrimary,
                        backgroundColor: c.inputBg,
                        side: BorderSide(color: c.border),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      ),
                      onPressed: _escolherData,
                      icon: Icon(Icons.calendar_today_rounded, size: 16, color: c.accent),
                      label: Text(_fmtData(_dataHora), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: c.textPrimary,
                        backgroundColor: c.inputBg,
                        side: BorderSide(color: c.border),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                      ),
                      onPressed: _escolherHora,
                      icon: Icon(Icons.access_time_rounded, size: 17, color: c.accent),
                      label: Text(_fmtHora(_dataHora), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        RdsStationSelector(
          estacaoSelecionada: _estacaoSelecionada,
          seletorExpandido: _seletorExpandido,
          carregandoParamsEstacao: _carregandoParamsEstacao,
          sincronizandoCatalogo: _sincronizandoCatalogo,
          buscandoNoIfs: _buscandoNoIfs,
          buscaEstacaoCtrl: _buscaEstacaoCtrl,
          termoBusca: _termoBusca,
          filtroCategoria: _filtroCategoria,
          catalogo: catalogo,
          resultadosBuscaIfs: _resultadosBuscaIfs,
          onExpandirSeletor: () => _atualizarUi(() => _seletorExpandido = true),
          onRecolherSeletor: () => _atualizarUi(() => _seletorExpandido = false),
          onSelecionarEstacao: _selecionarEstacaoObj,
          onRecarregarParamsVivos: _carregarParametrosVivos,
          onSincronizarCatalogoIfs: () => unawaited(_sincronizarCatalogoIfs(silencioso: false)),
          onBuscarNoIfsAoVivo: _buscarNoIfsAoVivo,
          onAbrirTagManual: (t) => unawaited(_abrirDialogTagManual(t)),
          onAlterarTermoBusca: (v) => _atualizarUi(() => _termoBusca = v),
          onLimparBusca: () {
            _buscaEstacaoCtrl.clear();
            _atualizarUi(() {
              _termoBusca = '';
              _resultadosBuscaIfs = [];
            });
          },
          onAlterarCategoria: (cat) => _atualizarUi(() => _filtroCategoria = cat),
        ),
        const SizedBox(height: 12),
        if (est == null)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(
              color: c.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                Icon(Icons.touch_app_rounded, size: 40, color: c.accent.withOpacity(0.7)),
                const SizedBox(height: 10),
                Text(
                  'Selecione uma estação acima',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ],
            ),
          )
        else ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: c.surfaceAlt,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.analytics_outlined, size: 16, color: c.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        est.descPadrao,
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Text(
                      '${contPreenchidos + contNaoTem}/${est.parametros.length}',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: c.success),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(99),
                  child: LinearProgressIndicator(
                    minHeight: 6,
                    value: est.parametros.isEmpty ? 0 : (contPreenchidos + contNaoTem) / est.parametros.length,
                    backgroundColor: c.borderSubtle,
                    valueColor: AlwaysStoppedAnimation<Color>(c.success),
                  ),
                ),
              ],
            ),
          ),
          if (tpsDisponiveis.length > 2) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: tpsDisponiveis.map((tp) {
                  final sel = _filtroTestPoint == tp;
                  return Padding(
                    padding: const EdgeInsets.only(right: 6, bottom: 8),
                    child: ChoiceChip(
                      selected: sel,
                      showCheckmark: false,
                      selectedColor: c.accent.withOpacity(0.24),
                      backgroundColor: c.inputBg,
                      side: BorderSide(color: sel ? c.accent : c.borderSubtle),
                      label: Text(
                        tp,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                          color: sel ? (c.isDark ? Colors.white : c.accent) : c.textSecondary,
                        ),
                      ),
                      onSelected: (_) => _atualizarUi(() => _filtroTestPoint = tp),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          StationMeasurementForm(
            parametros: paramsFiltrados,
            valores: _valores,
            chavesJaEnviadas: chavesJaEnviadas,
            preservarOrdemRecebida: cfgEstacao != null && cfgEstacao.ordemChaves.isNotEmpty,
            estacaoId: est.id,
            cvAbertoInicial: _corretorVazaoAberto,
            onCvAbertoChanged: (aberto) => _atualizarUi(() => _corretorVazaoAberto = aberto),
            controllerBuilder: (p, valInit) => _controllers.putIfAbsent(
              p.chaveParametro,
              () => TextEditingController(text: valInit),
            ),
            onAlterarValor: (p, v, naoTem) {
              _atualizarUi(() {
                final anterior = _valores[p.chaveParametro];
                _valores[p.chaveParametro] = ValorParametroRds(
                  codigo: p.codigo,
                  valor: v,
                  naoTem: naoTem,
                  meterIdOverride: anterior?.meterIdOverride,
                );
              });
              _salvarRascunhoColeta();
            },
            onAlterarMeterId: (p, meterId) {
              final anterior = _valores[p.chaveParametro] ?? ValorParametroRds(codigo: p.codigo);
              _valores[p.chaveParametro] = anterior.copyWith(
                meterIdOverride: meterId.trim(),
                limparMeterId: meterId.trim().isEmpty,
              );
              _salvarRascunhoColeta();
            },
          ),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: Text(
              'Observação da coleta (opcional)',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textSecondary),
            ),
            children: [
              TextField(
                controller: _obsCtrl,
                maxLines: 2,
                onChanged: (_) => _salvarRascunhoColeta(),
                style: TextStyle(fontSize: 13, color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Deixe vazio se não houver observação',
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
              ),
              const SizedBox(height: 6),
            ],
          ),
          if (personalizacao.silenciados.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Parâmetros silenciados (${personalizacao.silenciados.length})',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textMuted),
              ),
              children: [
                StationMeasurementForm(
                  parametros: personalizacao.silenciados,
                  valores: _valores,
                  chavesJaEnviadas: chavesJaEnviadas,
                  preservarOrdemRecebida: true,
                  compact: true,
                  controllerBuilder: (p, valInit) => _controllers.putIfAbsent(
                    p.chaveParametro,
                    () => TextEditingController(text: valInit),
                  ),
                  onAlterarValor: (p, v, naoTem) {
                    _atualizarUi(() {
                      final anterior = _valores[p.chaveParametro];
                      _valores[p.chaveParametro] = ValorParametroRds(
                        codigo: p.codigo,
                        valor: v,
                        naoTem: naoTem,
                        meterIdOverride: anterior?.meterIdOverride,
                      );
                    });
                    _salvarRascunhoColeta();
                  },
                ),
              ],
            ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: _abrirConfiguracaoParametros,
              icon: Icon(Icons.tune_rounded, size: 15, color: c.textMuted),
              label: Text(
                'Configurar ordem / extras',
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textMuted),
              ),
            ),
          ),
          FieldTechnicalDetailsTile(
            title: 'Detalhes técnicos da estação',
            items: {
              'TAG': est.tagPadrao,
              'Site': est.site,
              'Parâmetros': '${est.parametros.length}',
            },
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: c.textSecondary,
                      side: BorderSide(color: c.border),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: _enviandoDireto ? null : () => unawaited(_preSalvar(enfileirarNoSync: false)),
                    icon: const Icon(Icons.save_alt_rounded, size: 18),
                    label: const Text('Pré-salvar', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: SizedBox(
                  height: 50,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: modoOnline ? c.success : c.accent,
                      foregroundColor: Colors.white,
                      elevation: 3,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: _enviandoDireto ? null : _enviarDiretoOuFila,
                    icon: _enviandoDireto
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : Icon(modoOnline ? Icons.send_rounded : Icons.cloud_queue_rounded),
                    label: Text(
                      _enviandoDireto
                          ? 'Enviando...'
                          : (modoOnline ? 'Enviar para o IFS' : 'Salvar na Fila Offline'),
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}
