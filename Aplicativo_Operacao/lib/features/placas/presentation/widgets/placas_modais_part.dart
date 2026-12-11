part of '../placas_screen.dart';

extension _PlacasModaisExt on _PlacasScreenState {
  void _abrirModalConfirmacaoDuplicidade({
    required String titulo,
    required String subtitulo,
    required List<Widget> detalhes,
    String textoConfirmar = '⚡ Sim, fazer mesmo assim',
    required Future<void> Function() onConfirmar,
  }) {
    final c = FieldOpsColors.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: c.warning.withOpacity(0.18),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(color: c.warning, width: 1.5),
                    ),
                    alignment: Alignment.center,
                    child: const Text('⚠️', style: TextStyle(fontSize: 22)),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          titulo,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: c.warning,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitulo,
                          style: TextStyle(fontSize: 12, color: c.textMuted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(13),
                decoration: BoxDecoration(
                  color: c.warning.withOpacity(0.10),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: c.warning.withOpacity(0.4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: detalhes,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Tem certeza que deseja executar esta ação novamente?',
                textAlign: TextAlign.center,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, color: c.textPrimary),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.warning,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () async {
                  Navigator.pop(ctx);
                  await onConfirmar();
                },
                child: Text(textoConfirmar, style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.textPrimary,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('✋ Não, cancelar operação'),
              ),
            ],
          ),
        );
      },
    );
  }

  /// Abre o Popup Passo a Passo em tempo real com botão "Cancelar e Apagar o que foi feito até aqui" (Rollback).
  Future<void> _abrirModalExecucaoComRollback({
    required String tituloInicial,
    required List<_PassoExecucao> passos,
    required Future<void> Function(
      bool Function() isCancelado,
      void Function(String id, String estado, [String? novoTexto]) atualizarPasso,
    ) executarFn,
    Future<void> Function(
      void Function(String id, String estado, [String? novoTexto]) atualizarPasso,
    )? rollbackFn,
    VoidCallback? onConcluir,
  }) async {
    bool cancelado = false;
    bool revertendo = false;
    bool finalizado = false;
    String tituloModal = tituloInicial;
    String? mensagemRollback;
    bool rollbackSucesso = false;
    void Function(void Function())? atualizarModalRef;

    void notificarModal() {
      if (atualizarModalRef != null) {
        try {
          atualizarModalRef!(() {});
        } on Object catch (e) { AppLogger.i.debug('PlacasScreen', 'Fallback em operação opcional', erro: e); }
      }
    }

    void atualizarPasso(String id, String estado, [String? novoTexto]) {
      for (final p in passos) {
        if (p.id == id) {
          p.estado = estado;
          if (novoTexto != null) p.texto = novoTexto;
          break;
        }
      }
      notificarModal();
    }

    Future<void> dispararRollback() async {
      if (revertendo) return;
      cancelado = true;
      revertendo = true;
      tituloModal = '⏳ Revertendo operação no IFS...';
      mensagemRollback = 'Parando execução e apagando tudo que já havia sido criado neste serviço...';
      notificarModal();

      try {
        if (rollbackFn != null) {
          await rollbackFn(atualizarPasso);
        }
        rollbackSucesso = true;
        tituloModal = '🛑 Operação Cancelada e Desfeita';
        mensagemRollback = '✅ Tudo o que havia sido criado neste serviço foi apagado do IFS com sucesso.';
      } catch (e) {
        rollbackSucesso = false;
        tituloModal = '⚠️ Cancelado com aviso';
        mensagemRollback = 'Aviso ao reverter: $e';
      }
      finalizado = true;
      notificarModal();
    }

    // Inicia execução em microtask logo após abrir o modal
    unawaited(Future.microtask(() async {
      try {
        await executarFn(() => cancelado, atualizarPasso);
      } on Object catch (e) { AppLogger.i.debug('PlacasScreen', 'Fallback em operação opcional', erro: e); }
      if (!cancelado && !revertendo) {
        finalizado = true;
        final temErro = passos.any((p) => p.estado == 'erro');
        tituloModal = temErro ? '⚠️ Concluído com alertas' : '✅ Operação Concluída!';
        notificarModal();
      }
    }));

    final c = FieldOpsColors.of(context);
    await showModalBottomSheet(
      context: context,
      isDismissible: false,
      enableDrag: false,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            atualizarModalRef = setModalState;
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      if (!finalizado) ...[
                        const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: Text(
                          tituloModal,
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: c.textPrimary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  ...passos.map((p) {
                    Color borda = c.borderSubtle;
                    Color fundo = c.inputBg;
                    Widget icone = const Text('⏸️', style: TextStyle(fontSize: 15));
                    if (p.estado == 'rodando') {
                      borda = c.accent;
                      fundo = c.accent.withOpacity(0.12);
                      icone = const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      );
                    } else if (p.estado == 'ok') {
                      borda = c.success.withOpacity(0.5);
                      fundo = c.success.withOpacity(0.1);
                      icone = const Text('✅', style: TextStyle(fontSize: 15));
                    } else if (p.estado == 'aviso') {
                      borda = c.warning.withOpacity(0.5);
                      fundo = c.warning.withOpacity(0.1);
                      icone = const Text('⚠️', style: TextStyle(fontSize: 15));
                    } else if (p.estado == 'erro') {
                      borda = c.danger.withOpacity(0.6);
                      fundo = c.danger.withOpacity(0.12);
                      icone = const Text('❌', style: TextStyle(fontSize: 15));
                    } else if (p.estado == 'revertido') {
                      borda = c.warning.withOpacity(0.5);
                      fundo = c.warning.withOpacity(0.12);
                      icone = const Text('↩️', style: TextStyle(fontSize: 15));
                    }

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: fundo,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: borda),
                      ),
                      child: Row(
                        children: [
                          icone,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              p.texto,
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: c.textPrimary),
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                  if (mensagemRollback != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: (rollbackSucesso ? c.success : c.warning).withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: rollbackSucesso ? c.success : c.warning,
                        ),
                      ),
                      child: Text(mensagemRollback!, style: TextStyle(fontSize: 12.5, color: c.textPrimary)),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (!finalizado && !revertendo)
                    ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.danger,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: dispararRollback,
                      icon: const Icon(Icons.cancel_outlined),
                      label: const Text(
                        '🛑 Cancelar e Apagar o que foi feito até aqui',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  if (finalizado) ...[
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: c.success,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      onPressed: () {
                        atualizarModalRef = null;
                        Navigator.pop(ctx);
                        if (onConcluir != null) onConcluir();
                      },
                      child: const Text(
                        '✅ Concluir',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    if (!cancelado && rollbackFn != null) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.danger,
                          side: BorderSide(color: c.danger),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: dispararRollback,
                        icon: const Icon(Icons.undo),
                        label: const Text('↩️ Desfazer / Apagar Tudo que Foi Feito Agora'),
                      ),
                    ],
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ================= CONFERIR & BUSCAR =================

  void _abrirModalOpcoesPlacaMapa(PlacaExistente pl) {
    final c = FieldOpsColors.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 26),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Placa ${pl.tag}',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: c.textPrimary),
              ),
              const SizedBox(height: 6),
              Text(
                'Placa já cadastrada no IFS (a ${pl.distancia.toStringAsFixed(1)} m). O que deseja fazer?',
                style: TextStyle(fontSize: 13, color: c.textMuted),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: c.success, foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  _atualizarUi(() {
                    placaSelecionada = pl;
                    estadoResultado = 'ignorada';
                  });
                },
                child: const Text('✓ É esta que eu ia cadastrar (Ignorar)'),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: c.warning, foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  final cPl = CoordenadaLida(lat: pl.lat, lon: pl.lon, formato: 'mapa', casas: 6);
                  _atualizarUi(() {
                    widget.onTrocarAba(1);
                    tagReposAlvo = pl.tag;
                    siteReposAlvo = pl.site;
                    tagReposController.text = pl.tag;
                    coordReposAntiga = cPl;
                    coordReposNova = cPl;
                    placasReposAoRedor = placasProximas;
                  });
                },
                child: const Text('📍 Reposicionar esta Placa'),
              ),
              const SizedBox(height: 8),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: c.danger, foregroundColor: Colors.white),
                onPressed: () {
                  Navigator.pop(ctx);
                  _selecionarPlacaProblema(pl, vizinhas: placasProximas);
                },
                child: const Text('⚠️ Reportar Problema / Abrir OS nesta Placa'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(foregroundColor: c.textPrimary, side: BorderSide(color: c.border)),
                onPressed: () {
                  Navigator.pop(ctx);
                  _atualizarUi(() {
                    placaSelecionada = pl;
                    estadoResultado = 'existe';
                  });
                },
                child: const Text('📷 Anexar Foto neste Objeto'),
              ),
            ],
          ),
        );
      },
    );
  }

  void _abrirConfirmacaoTriplaReposicionamento({
    required String tag,
    required String site,
    required CoordenadaLida? antiga,
    required CoordenadaLida nova,
  }) {
    final c = FieldOpsColors.of(context);
    final deslocM = antiga != null
        ? GeoUtils.calcularDistanciaMetros(antiga.lat, antiga.lon, nova.lat, nova.lon)
        : 999.0;

    void iniciarEtapasTriplas() {
      int etapa = 1;
      showModalBottomSheet(
        context: context,
        backgroundColor: c.surface,
        isScrollControlled: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        builder: (ctx) {
          return StatefulBuilder(
            builder: (ctx, setModalState) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(20, 22, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Confirmação $etapa de 3 · Reposicionar $tag',
                      style: TextStyle(fontSize: 17.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                    ),
                    const SizedBox(height: 12),
                    if (etapa == 1) ...[
                      if (antiga != null) _linhaKv('Posição atual', antiga.formatar()),
                      _linhaKv('Nova posição', nova.formatar()),
                      if (antiga != null)
                        _linhaKv('Deslocamento', '${deslocM.toStringAsFixed(1)} metros'),
                    ] else if (etapa == 2) ...[
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: c.warning.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: c.warning),
                        ),
                        child: Text(
                          '⚠️ Atenção: esta ação sobrescreverá o Mapear Posições e o Endereço 3 do ID Local ($tag) no IFS de produção.',
                          style: TextStyle(fontSize: 13, color: c.textPrimary),
                        ),
                      ),
                    ] else ...[
                      Text(
                        'Última verificação: confirma gravar definitivamente a nova coordenada da placa $tag no IFS?',
                        style: TextStyle(fontSize: 13.5, color: c.textPrimary),
                      ),
                    ],
                    const SizedBox(height: 16),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: etapa == 3 ? c.danger : c.warning,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: () async {
                        if (etapa < 3) {
                          setModalState(() => etapa++);
                        } else {
                          Navigator.pop(ctx);
                          await _abrirModalExecucaoComRollback(
                            tituloInicial: 'Reposicionando $tag...',
                            passos: [
                              _PassoExecucao(
                                id: 'rp1',
                                texto: 'Atualizar Mapear Posições (${nova.formatar()})',
                              ),
                              _PassoExecucao(
                                id: 'rp2',
                                texto: 'Atualizar Endereço 3 do ID Local $tag',
                              ),
                            ],
                            executarFn: (isCancelado, atualizarPasso) async {
                              if (isCancelado()) return;
                              atualizarPasso('rp1', 'rodando', 'Gravando nova coordenada em Mapear Posições...');
                              atualizarPasso('rp2', 'rodando', 'Atualizando Endereço 3 da Location $tag...');
                              final ok = await _placasService.renovarLocalizacaoIfs(
                                tag: tag,
                                site: site,
                                novaCoord: nova,
                              );
                              if (ok) {
                                atualizarPasso('rp1', 'ok', 'Mapear Posições atualizado');
                                atualizarPasso('rp2', 'ok', 'Endereço 3 de $tag atualizado');
                                await _adicionarHistorico({
                                  'tag': tag,
                                  'site': site,
                                  'acao': 'Reposicionada no IFS',
                                  'em': DateTime.now().toIso8601String(),
                                  'coord': nova.formatar(),
                                  if (antiga != null) 'coordAntiga': antiga.formatar(),
                                  if (antiga != null) 'deslocamentoM': deslocM.toStringAsFixed(1),
                                });
                                _atualizarUi(() => coordReposAntiga = nova);
                              } else {
                                atualizarPasso('rp1', 'erro', 'Falha ao atualizar posição no IFS');
                                atualizarPasso('rp2', 'erro', 'Não foi possível concluir a atualização');
                              }
                            },
                            rollbackFn: antiga != null
                                ? (atualizarPasso) async {
                                    await _placasService.renovarLocalizacaoIfs(
                                      tag: tag,
                                      site: site,
                                      novaCoord: antiga,
                                    );
                                    atualizarPasso('rp1', 'revertido', 'Posição original (${antiga.formatar()}) restaurada');
                                    atualizarPasso('rp2', 'revertido', 'Endereço 3 revertido para coordenada original');
                                    _atualizarUi(() => coordReposAntiga = antiga);
                                  }
                                : null,
                          );
                        }
                      },
                      child: Text(
                        etapa < 3
                            ? 'Confirmar e Avançar ($etapa/3) →'
                            : '✅ Confirmar e Gravar no IFS (3/3)',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancelar'),
                    ),
                  ],
                ),
              );
            },
          );
        },
      );
    }

    if (antiga != null && deslocM < 1.2) {
      _abrirModalConfirmacaoDuplicidade(
        titulo: 'Mesma Posição Detectada!',
        subtitulo: 'A placa $tag já está cadastrada nesta mesma coordenada.',
        detalhes: [
          Text('• Posição atual: ${antiga.formatar()}'),
          Text('• Nova posição: ${nova.formatar()}'),
        ],
        textoConfirmar: '⚡ Sim, regravar posição mesmo assim',
        onConfirmar: () async => iniciarEtapasTriplas(),
      );
    } else {
      iniciarEtapasTriplas();
    }
  }

  // ================= PROCESSAMENTO EM LOTE DA FILA OFFLINE =================
}
