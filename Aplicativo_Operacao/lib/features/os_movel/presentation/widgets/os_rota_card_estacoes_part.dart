part of '../os_rota_card.dart';

extension _OsRotaCardEstacoesExt on _OsRotaCardState {
  Widget _chipFiltro(String id, String label, FieldOpsColors c) {
    final sel = _filtroLista == id;
    return ChoiceChip(
      selected: sel,
      showCheckmark: false,
      selectedColor: const Color(0xFF0EA5E9).withOpacity(0.24),
      backgroundColor: c.inputBg,
      side: BorderSide(color: sel ? const Color(0xFF0EA5E9) : c.borderSubtle),
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
          color: sel ? (c.isDark ? Colors.white : const Color(0xFF0284C7)) : c.textSecondary,
        ),
      ),
      onSelected: (_) => _atualizarUi(() => _filtroLista = id),
    );
  }

  Widget _buildEstacaoTile({
    required ExecucaoTarefaMovel exec,
    required int idx,
    required int totalVisivel,
    required List<ExecucaoTarefaMovel> atribuicoesCompletas,
    required String familia,
    required FieldOpsColors c,
  }) {
    final st = _estadoAtualExec(exec);
    final rot = rotuloEstadoExec(st);
    final cor = Color(rot.corHex);
    final expandida = _tarefaExpandida == exec.taskSeq;
    final ocupada = _ocupadoTaskSeq == exec.taskSeq;
    final horasAberto = calcularHorasEmAtendimento(exec.workStartIso, st);
    final falhasTar = _falhasDaTarefa(exec);
    final fotosTar = _fotosDaTarefa(exec.taskSeq);

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: expandida ? c.surface : c.surfaceAlt,
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: expandida ? const Color(0xFF0EA5E9) : c.borderSubtle,
          width: expandida ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () {
              HapticFeedback.selectionClick();
              _atualizarUi(() {
                _tarefaExpandida = expandida ? 0 : exec.taskSeq;
              });
              if (!expandida) {
                unawaited(_carregarDetalhesEstacao(exec));
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(
                children: [
                  if (_filtroLista == 'todas')
                    Column(
                      children: [
                        InkWell(
                          onTap: idx == 0
                              ? null
                              : () async {
                                  final atual = atribuicoesCompletas.map((a) => '${a.taskSeq}').toList();
                                  final nova = moverOrdemLista(atual, '${exec.taskSeq}', true);
                                  await _cofre.salvarOrdemTarefasRota(widget.item.woNo, nova);
                                  _atualizarUi(() {});
                                },
                          child: Icon(Icons.arrow_drop_up_rounded, size: 22, color: idx == 0 ? c.borderSubtle : c.textSecondary),
                        ),
                        InkWell(
                          onTap: idx == totalVisivel - 1
                              ? null
                              : () async {
                                  final atual = atribuicoesCompletas.map((a) => '${a.taskSeq}').toList();
                                  final nova = moverOrdemLista(atual, '${exec.taskSeq}', false);
                                  await _cofre.salvarOrdemTarefasRota(widget.item.woNo, nova);
                                  _atualizarUi(() {});
                                },
                          child: Icon(Icons.arrow_drop_down_rounded, size: 22, color: idx == totalVisivel - 1 ? c.borderSubtle : c.textSecondary),
                        ),
                      ],
                    ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (exec.actualObjectId.trim().isNotEmpty) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.chipBg,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  exec.actualObjectId,
                                  style: TextStyle(fontFamily: 'monospace', fontSize: 10.5, fontWeight: FontWeight.w900, color: c.accentSoft),
                                ),
                              ),
                              const SizedBox(width: 6),
                            ],
                            Text(
                              'Tar. ${exec.taskSeq}',
                              style: TextStyle(fontSize: 10.5, color: c.textMuted, fontWeight: FontWeight.w700),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                              decoration: BoxDecoration(
                                color: cor.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(color: cor.withOpacity(0.7)),
                              ),
                              child: Text(
                                rot.texto,
                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: c.isDark ? Colors.white : cor),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          exec.actualObjectDescription.isNotEmpty
                              ? exec.actualObjectDescription
                              : exec.description,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                        ),
                        if (falhasTar.isNotEmpty || fotosTar.isNotEmpty || horasAberto > 12) ...[
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (falhasTar.isNotEmpty)
                                Text(
                                  '⚠️ ${falhasTar.length} falha(s) p/ painel',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.warning),
                                ),
                              if (fotosTar.isNotEmpty)
                                Text(
                                  '📷 ${fotosTar.length} foto(s)',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.accentSoft),
                                ),
                              if (horasAberto > 12)
                                Text(
                                  '⏰ Aberto há ${horasAberto.toStringAsFixed(0)}h',
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: c.danger),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(expandida ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: c.accentSoft),
                ],
              ),
            ),
          ),
          if (expandida)
            _buildCorpoEstacaoExpandida(
              exec: exec,
              estadoExec: st,
              ocupada: ocupada,
              familia: familia,
              c: c,
            ),
        ],
      ),
    );
  }

  Widget _buildCorpoEstacaoExpandida({
    required ExecucaoTarefaMovel exec,
    required String estadoExec,
    required bool ocupada,
    required String familia,
    required FieldOpsColors c,
  }) {
    final desbloqueado = permitirPreenchimentoEstacaoRota(estadoExec);
    final temEstacao = exec.actualObjectId.trim().isNotEmpty;
    final resTipoInicial = _resolverTipoServico(exec: exec);
    final estBruta = temEstacao
        ? _resolverEstacaoTarefa(exec, tipoServico: resTipoInicial.efetivo)
        : null;
    final resTipo = _resolverTipoServico(exec: exec, est: estBruta);
    final perfil = perfilServicoOs(resTipo.efetivo);
    final est = estBruta == null
        ? null
        : sanitizarParametrosEstacaoDinamica(
            estBruta,
            removerFallbackRds: !perfil.permiteFallbackRdsPadrao,
          );
    final filtroOv = _filtroTpPorTask[exec.taskSeq];
    final ordemRds = est != null
        ? _aplicarOrdemRdsRota(
            est,
            filtrarParametrosPorFamiliaRota(
              est.parametros,
              perfil.id,
              filtroTestPointOverride: filtroOv,
            ),
          )
        : (ativos: const <ParametroRds>[], preservarOrdem: false);
    final paramsFiltrados = ordemRds.ativos;
    final valores = est != null ? _lerValoresTask(exec.taskSeq, est) : const <String, ValorParametroRds>{};
    final cvAberto = _cvAbertoPorTask[exec.taskSeq] ?? false;
    final etapas = _etapasPorTask[exec.taskSeq] ?? const <EtapaTarefaMovel>[];
    final finalizada = kEstadosFinaisExec.contains(estadoExec);

    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 0, 10, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 12),
          // 1. Barra de Ponto Real (WorkflowConfigId = 2) + Acesso rápido à Tela Focada
          Row(
            children: [
              Expanded(
                child: Text(
                  'PONTO EM CAMPO (TEMPO REAL)',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
                ),
              ),
              TextButton.icon(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  visualDensity: VisualDensity.compact,
                ),
                onPressed: () => _abrirTelaEstacao(exec),
                icon: Icon(Icons.open_in_full_rounded, size: 14, color: c.accent),
                label: Text(
                  'Abrir Tela Focada',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accent),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          if (!finalizada) ...[
            Row(
              children: [
                _btnPonto(
                  label: '1. Em Rota',
                  icone: Icons.directions_car_filled_rounded,
                  ativo: estadoExec == 'ONROUTE',
                  cor: const Color(0xFFD97706),
                  habilitado: !ocupada && {'ASSIGNED', 'ACCEPTED'}.contains(estadoExec),
                  onTap: () => _baterPonto(exec, 'em_rota'),
                  c: c,
                ),
                const SizedBox(width: 6),
                _btnPonto(
                  label: '2. Aguard. Local',
                  icone: Icons.place_rounded,
                  ativo: estadoExec == 'WAITINGATLOCATION',
                  cor: const Color(0xFF7C3AED),
                  habilitado: !ocupada && {'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(estadoExec),
                  onTap: () => _baterPonto(exec, 'cheguei'),
                  c: c,
                ),
                const SizedBox(width: 6),
                _btnPonto(
                  label: '3. Serviço Iniciado',
                  icone: Icons.play_circle_filled_rounded,
                  ativo: estadoExec == 'WORKSTARTED',
                  cor: const Color(0xFF16A34A),
                  habilitado: !ocupada && {'ASSIGNED', 'ACCEPTED', 'ONROUTE', 'WAITINGATLOCATION'}.contains(estadoExec),
                  onTap: () => _baterPonto(exec, 'iniciar'),
                  c: c,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if ({'ASSIGNED', 'ACCEPTED', 'ONROUTE'}.contains(estadoExec))
                  ActionChip(
                    avatar: const Icon(Icons.bolt_rounded, size: 15, color: Color(0xFF16A34A)),
                    label: const Text('Já estou no local · Serviço Iniciado', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800)),
                    backgroundColor: const Color(0xFF16A34A).withOpacity(0.16),
                    onPressed: ocupada ? null : () => _baterPonto(exec, 'iniciar_direto'),
                  ),
                if (estadoExec == 'ONROUTE' || estadoExec == 'WORKSTARTED')
                  ActionChip(
                    avatar: const Icon(Icons.pause_circle_outline_rounded, size: 15, color: Color(0xFFEA580C)),
                    label: const Text('Pausar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                    backgroundColor: const Color(0xFFEA580C).withOpacity(0.14),
                    onPressed: ocupada ? null : () => _baterPonto(exec, 'pausar'),
                  ),
                if (estadoExec == 'ONHOLD' || estadoExec == 'PENDING') ...[
                  () {
                    final ehViagem = _prePausaEfetivo(exec) == 'ONROUTE';
                    final corBtn = ehViagem ? const Color(0xFF0EA5E9) : const Color(0xFF16A34A);
                    return ActionChip(
                      avatar: Icon(
                        ehViagem ? Icons.directions_car_filled_rounded : Icons.play_arrow_rounded,
                        size: 15,
                        color: corBtn,
                      ),
                      label: Text(
                        ehViagem ? 'Retomar Viagem' : 'Retomar Serviço',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                      ),
                      backgroundColor: corBtn.withOpacity(0.18),
                      onPressed: ocupada ? null : () => _baterPonto(exec, 'retomar'),
                    );
                  }(),
                ],
                ActionChip(
                  avatar: Icon(Icons.assignment_late_outlined, size: 15, color: c.danger),
                  label: Text('Incompleta', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.danger)),
                  backgroundColor: c.danger.withOpacity(0.12),
                  onPressed: ocupada ? null : () => _marcarIncompleta(exec),
                ),
                ActionChip(
                  avatar: Icon(Icons.cancel_outlined, size: 15, color: c.danger),
                  label: Text('Cancelar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.danger)),
                  backgroundColor: c.danger.withOpacity(0.12),
                  onPressed: ocupada ? null : () => _cancelarTarefa(exec),
                ),
              ],
            ),
          ],

          if (!desbloqueado) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: c.warning.withOpacity(0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: c.warning.withOpacity(0.7)),
              ),
              child: Row(
                children: [
                  Icon(Icons.lock_outline_rounded, size: 18, color: c.warning),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      perfil.mensagemTrava,
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 10),
          AbsorbPointer(
            absorbing: !desbloqueado,
            child: Opacity(
              opacity: desbloqueado ? 1 : 0.45,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // 2. Medidas / Checklist do Objeto conforme o Tipo de Serviço
                  if (est != null) ...[
                    Row(
                      children: [
                        Icon(Icons.speed_rounded, size: 16, color: Color(perfil.corHex)),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${perfil.prefixoObjeto} ${est.tagPadrao} · ${perfil.rotulo.toUpperCase()}',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accentSoft),
                          ),
                        ),
                        if (_carregandoEstacao)
                          SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    if (perfil.exibeChipsTestPoint &&
                        est.parametros.map((p) => p.testPointPadrao.toUpperCase()).toSet().length > 1)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 7),
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              for (final opt in [
                                (id: '', lbl: 'Padrão (${perfil.rotuloCurto})'),
                                (id: 'RDS', lbl: 'RDS'),
                                (id: 'ODO', lbl: 'Odor / COG'),
                                (id: 'SPC', lbl: 'SPC'),
                                (id: 'TODOS', lbl: 'Todos (${est.parametros.length})'),
                              ])
                                Padding(
                                  padding: const EdgeInsets.only(right: 5),
                                  child: ChoiceChip(
                                    selected: (filtroOv ?? '') == opt.id,
                                    showCheckmark: false,
                                    label: Text(opt.lbl, style: const TextStyle(fontSize: 10.5)),
                                    onSelected: (_) => _atualizarUi(() {
                                      if (opt.id.isEmpty) {
                                        _filtroTpPorTask.remove(exec.taskSeq);
                                      } else {
                                        _filtroTpPorTask[exec.taskSeq] = opt.id;
                                      }
                                    }),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    StationMeasurementForm(
                      parametros: paramsFiltrados,
                      valores: valores,
                      preservarOrdemRecebida: ordemRds.preservarOrdem,
                      estacaoId: est.id,
                      compact: true,
                      cvAbertoInicial: cvAberto,
                      mensagemVazio: perfil.mensagemSemMedidas,
                      onCvAbertoChanged: (aberto) => _atualizarUi(() => _cvAbertoPorTask[exec.taskSeq] = aberto),
                      controllerBuilder: (p, valInit) => _controllerPara(exec.taskSeq, p, valInit),
                      onAlterarValor: (p, v, naoTem) {
                        _atualizarUi(() => _salvarValorParam(exec.taskSeq, p, v, naoTem));
                      },
                    ),
                  ] else
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Tarefa sem TAG de estação específica (${exec.description}).',
                        style: TextStyle(fontSize: 11.5, color: c.textMuted),
                      ),
                    ),

                  // 3. Etapas (JtTaskStepSet) — somente quando existir > 0
                  if (etapas.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      'ETAPAS / CHECKLIST (${etapas.length})',
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
                    ),
                    const SizedBox(height: 4),
                    for (final s in etapas)
                      CheckboxListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: s.objstate == 'DONE',
                        title: Text(
                          '${s.orderNo > 0 ? '${s.orderNo} · ' : ''}${s.description}',
                          style: TextStyle(fontSize: 12, color: c.textPrimary),
                        ),
                        onChanged: (v) async {
                          final ok = v == true;
                          try {
                            await widget.service.atualizarEtapaTarefaNoIfs(
                              taskSeq: exec.taskSeq,
                              taskStepSeq: s.taskStepSeq,
                              concluida: ok,
                            );
                            if (!mounted) return;
                            _atualizarUi(() {
                              _etapasPorTask[exec.taskSeq] = etapas.map((x) {
                                if (x.taskStepSeq != s.taskStepSeq) return x;
                                return EtapaTarefaMovel(
                                  taskSeq: x.taskSeq,
                                  taskStepSeq: x.taskStepSeq,
                                  orderNo: x.orderNo,
                                  description: x.description,
                                  objstate: ok ? 'DONE' : 'NOTDONE',
                                  inspectionNote: x.inspectionNote,
                                  remark: x.remark,
                                  objectId: x.objectId,
                                  objectSite: x.objectSite,
                                );
                              }).toList();
                            });
                          } catch (e) {
                            widget.onMsg('Erro ao atualizar etapa: ${limparPrefixoException(e.toString())}');
                          }
                        },
                      ),
                  ],

                  const SizedBox(height: 6),
                  // 4. Apontar Falha p/ Painel (`JtTask.InspectionNote`) + Foto na Tarefa (`JtTask`)
                  BlocoFalhaTarefaPainel(
                    woNo: widget.item.woNo,
                    taskSeq: exec.taskSeq,
                    estacaoTag: exec.actualObjectId,
                    habilitado: desbloqueado,
                    falhas: _falhasDaTarefa(exec),
                    fotos: _fotosDaTarefa(exec.taskSeq),
                    service: widget.service,
                    tecnicoNome: widget.tecnico.resourceId,
                    syncEngine: widget.syncEngine,
                    onFalhasAlteradas: (novas) {
                      _atualizarUi(() {
                        _falhasPorTask['${exec.taskSeq}'] = novas;
                      });
                      widget.onChanged();
                    },
                    onFotoAnexada: (foto) {
                      _atualizarUi(() {
                        final lista = _fotosPorTask.putIfAbsent('${exec.taskSeq}', () => <FotoMovelAnexada>[]);
                        lista.add(foto);
                      });
                      widget.onChanged();
                    },
                    onMsg: widget.onMsg,
                  ),

                  const SizedBox(height: 10),
                  if (!finalizada) ...[
                    CheckboxListTile(
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      contentPadding: EdgeInsets.zero,
                      value: _iniciarRetornoPorTask[exec.taskSeq] ?? false,
                      onChanged: ocupada
                          ? null
                          : (v) => _atualizarUi(() => _iniciarRetornoPorTask[exec.taskSeq] = v == true),
                      title: Text(
                        'Após concluir, iniciar retorno p/ MSGÁS (opcional)',
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                      ),
                      subtitle: Text(
                        'Deixe desmarcado se você ainda for continuar para outro ponto.',
                        style: TextStyle(fontSize: 10, color: c.textMuted),
                      ),
                    ),
                    if (exec.actualObjectId.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.accent,
                          side: BorderSide(color: c.accent),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: ocupada
                            ? null
                            : () async {
                                await widget.onSalvarAgora?.call();
                                if (!mounted) return;
                                await abrirTrocaLacreSheet(context, _ctxLacre(exec));
                              },
                        icon: const Icon(Icons.lock_rounded, size: 17),
                        label: const Text('Trocar lacre', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800)),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        if (est != null && paramsFiltrados.isNotEmpty)
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.textPrimary,
                                side: BorderSide(color: c.border),
                                padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 6),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: ocupada ? null : () => _preSalvarEstacaoOffline(exec, est),
                              icon: const Icon(Icons.save_alt_rounded, size: 16),
                              label: const Text('Pré-salvar', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        if (est != null && paramsFiltrados.isNotEmpty) const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.success,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            ),
                            onPressed: ocupada ? null : () => _enviarEConcluirEstacao(exec, est, paramsFiltrados),
                            icon: ocupada
                                ? const SizedBox(
                                    width: 15,
                                    height: 15,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                  )
                                : const Icon(Icons.check_circle_rounded, size: 17),
                            label: Text(
                              est != null ? perfil.labelBotaoConcluir : 'Concluir Tarefa',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 8),
                  FieldTechnicalDetailsTile(
                    items: {
                      'OS': '#${widget.item.woNo}',
                      'TaskSeq': '${exec.taskSeq}',
                      'ExecSeq': '${exec.executionInstanceSeq}',
                      'Site/Org': '${exec.site}/${exec.orgCode}',
                      if (exec.actualObjectId.isNotEmpty) 'Objeto': exec.actualObjectId,
                      if (widget.item.rounddefId.isNotEmpty) 'Rota': widget.item.rounddefId,
                    },
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _btnPonto({
    required String label,
    required IconData icone,
    required bool ativo,
    required Color cor,
    required bool habilitado,
    required VoidCallback onTap,
    required FieldOpsColors c,
  }) {
    return Expanded(
      child: InkWell(
        onTap: habilitado ? onTap : null,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(
            color: ativo ? cor.withOpacity(0.22) : c.inputBg,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: ativo ? cor : (habilitado ? cor.withOpacity(0.55) : c.borderSubtle),
              width: ativo ? 1.5 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icone, size: 17, color: ativo || habilitado ? cor : c.textMuted),
              const SizedBox(height: 3),
              Text(
                label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: ativo ? FontWeight.w900 : FontWeight.w700,
                  color: ativo ? (c.isDark ? Colors.white : cor) : (habilitado ? c.textPrimary : c.textMuted),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}
