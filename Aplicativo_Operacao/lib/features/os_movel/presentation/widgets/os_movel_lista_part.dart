part of '../os_movel_screen.dart';

extension _OsMovelListaExt on _OsMovelScreenState {
  Widget _buildListaFila(BuildContext context, FieldOpsColors c) {
    final wosRetorno = _wosEmRetornoBase();
    final baseAba = aplicarOrdemLista(
      filtrarAtribuicoesPorAba(_itens, _aba, wosEmRetorno: wosRetorno),
      _ordem,
    );
    final q = _filtroTexto.trim().toLowerCase();
    final filtrados = q.isEmpty
        ? baseAba
        : baseAba.where((it) {
            return '${it.woNo}'.contains(q) ||
                it.titulo.toLowerCase().contains(q) ||
                it.mchCode.toLowerCase().contains(q) ||
                it.mchDesc.toLowerCase().contains(q);
          }).toList();

    final nCel = filtrarAtribuicoesPorAba(_itens, 'celular', wosEmRetorno: wosRetorno).length;
    final nTod = filtrarAtribuicoesPorAba(_itens, 'todas', wosEmRetorno: wosRetorno).length;
    final nFim = filtrarAtribuicoesPorAba(_itens, 'concluidas', wosEmRetorno: wosRetorno).length;
    final nRasc = filtrarAtribuicoesPorAba(_itens, 'todas', wosEmRetorno: wosRetorno).where(_temRascunhoEmAndamento).length;

    return RefreshIndicator(
      color: c.accent,
      onRefresh: _carregar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
        children: [
          // Painel Hero do Técnico
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [c.heroGradStart, c.heroGradEnd],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: c.heroBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.18),
                  blurRadius: 10,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0EA5E9).withOpacity(0.22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.65)),
                  ),
                  child: const Icon(Icons.engineering_rounded, color: Color(0xFF7DD3FC), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _tecnico?.resourceId ?? 'TÉCNICO',
                        style: TextStyle(
                          fontSize: 13,
                          color: c.heroTitle,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Site ${_tecnico?.site ?? 'CGR'} · Org ${_tecnico?.orgCode ?? 'OCGR'}${nRasc > 0 ? ' · 🛡️ $nRasc em edição no aparelho' : ''}',
                        style: TextStyle(fontSize: 11, color: c.heroSubtitle, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () {
                    HapticFeedback.lightImpact();
                    _carregar(forcarDetalhes: true);
                  },
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0284C7).withOpacity(0.32),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFF38BDF8).withOpacity(0.55)),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.sync_rounded, size: 16, color: Color(0xFF7DD3FC)),
                        SizedBox(width: 4),
                        Text(
                          'Atualizar',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFFE0F2FE)),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 9),
          // 3 Cards KPI interativos de filtro
          Row(
            children: [
              _kpiTabCard(
                id: 'celular',
                icone: Icons.smartphone_rounded,
                titulo: 'No Celular',
                valor: nCel,
                corAtiva: const Color(0xFF0284C7),
                c: c,
              ),
              const SizedBox(width: 7),
              _kpiTabCard(
                id: 'todas',
                icone: Icons.assignment_rounded,
                titulo: 'Ativas',
                valor: nTod,
                corAtiva: const Color(0xFF7C3AED),
                c: c,
              ),
              const SizedBox(width: 7),
              _kpiTabCard(
                id: 'concluidas',
                icone: Icons.task_alt_rounded,
                titulo: 'Serv. Concl.',
                valor: nFim,
                corAtiva: const Color(0xFF059669),
                c: c,
              ),
            ],
          ),
          const SizedBox(height: 9),
          TextField(
            controller: _buscaCtrl,
            style: TextStyle(fontSize: 13, color: c.textPrimary),
            decoration: InputDecoration(
              isDense: true,
              hintText: 'Pesquisar por nº da OS, diretriz, TAG ou rua...',
              hintStyle: TextStyle(color: c.textMuted, fontSize: 12.5),
              prefixIcon: Icon(Icons.search_rounded, size: 19, color: c.accent),
              suffixIcon: _filtroTexto.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                      onPressed: () {
                        _buscaCtrl.clear();
                        _atualizarUi(() => _filtroTexto = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: c.surface,
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: c.borderSubtle),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(13),
                borderSide: BorderSide(color: c.accent, width: 1.4),
              ),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            ),
            onChanged: (v) => _atualizarUi(() => _filtroTexto = v),
          ),
          const SizedBox(height: 10),
          ValueListenableBuilder<SyncEngineState>(
            valueListenable: _syncEngine.state,
            builder: (_, syncState, __) {
              final mostrarBarra = _exibindoCacheOffline ||
                  _sessaoExpirada ||
                  _osOffline.isNotEmpty ||
                  syncState.pendentesCount > 0;
              if (!mostrarBarra) return const SizedBox.shrink();
              return SyncStatusBar(
                offlineOuCache: _exibindoCacheOffline,
                sessaoExpirada: _sessaoExpirada,
                sincronizando: _sincronizandoTudo || syncState.sincronizando,
                cacheAtualizadoEmIso: _cacheAtualizadoIso,
                osOfflineCount: _osOffline.length,
                outboxCount: syncState.pendentesCount,
                avisoExtra: syncState.ultimoAviso,
                onSincronizar: () => _sincronizarTudo(),
                onReconectar: _reconectarOuAutenticar,
              );
            },
          ),
          for (final off in _osOffline)
            OsOfflineCard(
              key: ValueKey('os_offline_${off.localId}'),
              registro: off,
              aberta: _aberta == off.localId,
              sincronizando: _sincronizandoTudo && _syncingOfflineId == off.localId,
              onToggle: () {
                HapticFeedback.selectionClick();
                _atualizarUi(() => _aberta = _aberta == off.localId ? '' : off.localId);
              },
              onAtualizar: (atualizado) async {
                final idx = _osOffline.indexWhere((x) => x.localId == atualizado.localId);
                if (idx >= 0) {
                  _atualizarUi(() => _osOffline[idx] = atualizado);
                }
                await _offlineRepo.salvarOuAtualizar(atualizado);
              },
              onSincronizarAgora: () => _sincronizarTudo(apenasOfflineId: off.localId),
              onVincularOsReal: () => _abrirSheetVincularOsOffline(off),
              onExcluir: () async {
                await _offlineRepo.remover(off.localId);
                final nov = await _offlineRepo.listar();
                if (mounted) {
                  _atualizarUi(() {
                    _osOffline = nov;
                    if (_aberta == off.localId) _aberta = '';
                  });
                }
                _msg('OS Offline ${off.localId} removida do aparelho.');
              },
              onMsg: _msg,
            ),
          if (filtrados.isEmpty && _osOffline.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
              decoration: BoxDecoration(
                color: c.surfaceAlt,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: c.border),
              ),
              child: Column(
                children: [
                  Icon(
                    q.isNotEmpty ? Icons.search_off_rounded : Icons.inbox_outlined,
                    size: 40,
                    color: c.accent.withOpacity(0.6),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    q.isNotEmpty
                        ? 'Nenhuma OS encontrada para "$q"'
                        : (_aba == 'celular'
                            ? 'Nenhuma OS pendente no seu celular'
                            : 'Nenhuma OS nesta aba'),
                    textAlign: TextAlign.center,
                    style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: c.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Use a aba "Abrir OS" abaixo para criar uma OS 0800 ou puxe para atualizar.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: c.textMuted),
                  ),
                ],
              ),
            )
              else ...[
                for (var i = 0; i < filtrados.length; i++)
                  if (ehOsDeRota(filtrados[i]))
                    OsRotaCard(
                      key: ValueKey('os_rota_${filtrados[i].chave}'),
                      item: filtrados[i],
                      index: i,
                      total: filtrados.length,
                      aberta: _aberta == filtrados[i].chave,
                      rascunho: _rascunhoDe(filtrados[i]),
                      tecnico: _tecnico!,
                      service: _service,
                      syncEngine: _syncEngine,
                      onToggle: () {
                        HapticFeedback.selectionClick();
                        _atualizarUi(() => _aberta = _aberta == filtrados[i].chave ? '' : filtrados[i].chave);
                      },
                      onMover: (subir) async {
                        await HapticFeedback.lightImpact();
                        final nova = moverOrdemLista(filtrados.map((e) => e.chave).toList(), filtrados[i].chave, subir);
                        _atualizarUi(() => _ordem = nova);
                        await _cofre.salvarOsOrdem(nova);
                      },
                      onChanged: () {
                        _atualizarUi(() {});
                        _agendarSalvarRascunhos();
                      },
                      onMsg: _msg,
                      onRecarregarLista: _carregar,
                      onSalvarAgora: _salvarRascunhosAgora,
                      onCancelada: () async {
                        _rascunhos.remove(filtrados[i].chave);
                        await _salvarRascunhosAgora();
                        if (mounted) {
                          _atualizarUi(() {
                            filtrados[i].woObjstate = 'CANCELLED';
                            filtrados[i].objstate = 'CANCELLED';
                            _aberta = '';
                          });
                        }
                      },
                    )
                  else
                    OsMovelCard(
                      key: ValueKey('os_card_${filtrados[i].chave}'),
                      item: filtrados[i],
                      index: i,
                      total: filtrados.length,
                      aberta: _aberta == filtrados[i].chave,
                      criadaNoApp: _wosCriadasNoApp.contains(filtrados[i].woNo),
                      rascunho: _rascunhoDe(filtrados[i]),
                      tecnico: _tecnico!,
                      service: _service,
                      syncEngine: _syncEngine,
                      onToggle: () {
                        HapticFeedback.selectionClick();
                        _atualizarUi(() => _aberta = _aberta == filtrados[i].chave ? '' : filtrados[i].chave);
                        if (_aberta == filtrados[i].chave) _carregarTarefas(filtrados[i]);
                      },
                      onMover: (subir) async {
                        await HapticFeedback.lightImpact();
                        final nova = moverOrdemLista(filtrados.map((e) => e.chave).toList(), filtrados[i].chave, subir);
                        _atualizarUi(() => _ordem = nova);
                        await _cofre.salvarOsOrdem(nova);
                      },
                      onChanged: () {
                        _atualizarUi(() {});
                        _agendarSalvarRascunhos();
                      },
                      onRecarregarTarefas: () => _carregarTarefas(filtrados[i], forcar: true),
                      onDiretrizAlterada: (nova) {
                        if (mounted) _atualizarUi(() => filtrados[i].titulo = nova);
                      },
                      onCancelada: () async {
                        _rascunhos.remove(filtrados[i].chave);
                        await _salvarRascunhosAgora();
                        if (mounted) {
                          _atualizarUi(() {
                            filtrados[i].woObjstate = 'CANCELLED';
                            filtrados[i].objstate = 'CANCELLED';
                            _aberta = '';
                          });
                        }
                      },
                      onMsg: _msg,
                      onFinalizada: () async {
                        await _salvarRascunhosAgora();
                        if (_tecnico != null) {
                          await _queueRepo.salvarSnapshot(tecnico: _tecnico!, ordens: _itens);
                        }
                        if (mounted) _atualizarUi(() => _aberta = '');
                      },
                    ),
              ],
        ],
      ),
    );
  }


  Widget _kpiTabCard({
    required String id,
    required IconData icone,
    required String titulo,
    required int valor,
    required Color corAtiva,
    required FieldOpsColors c,
  }) {
    final ativo = _aba == id;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          HapticFeedback.selectionClick();
          _atualizarUi(() => _aba = id);
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 8),
          decoration: BoxDecoration(
            gradient: ativo
                ? LinearGradient(
                    colors: [corAtiva, corAtiva.withOpacity(0.78)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  )
                : null,
            color: ativo ? null : c.surface,
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: ativo ? Colors.white.withOpacity(0.55) : c.border,
              width: ativo ? 1.2 : 1,
            ),
            boxShadow: ativo
                ? [
                    BoxShadow(
                      color: corAtiva.withOpacity(0.32),
                      blurRadius: 8,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, size: 16, color: ativo ? Colors.white : c.textMuted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  titulo,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
                    color: ativo ? Colors.white : c.textSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 5),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: ativo ? Colors.black26 : c.chipBg,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  '$valor',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: ativo ? Colors.white : c.accentSoft,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
