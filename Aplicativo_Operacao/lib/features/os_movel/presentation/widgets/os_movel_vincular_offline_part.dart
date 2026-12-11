part of '../os_movel_screen.dart';

extension _OsMovelVincularOfflineExt on _OsMovelScreenState {
  Future<void> _abrirSheetVincularOsOffline(OsOfflineRegistro off) async {
    final candidatas = filtrarAtribuicoesPorAba(_itens, 'celular');
    if (candidatas.isEmpty) {
      _msg('Nenhuma OS ativa na aba "No Celular" para vincular ainda. Atualize a fila quando o programador enviar a OS.');
      return;
    }
    final c = FieldOpsColors.of(context);
    final escolha = await showModalBottomSheet<({OrdemMovelItem destino, bool concluirDireto})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        var concluirDireto = false;
        return StatefulBuilder(
          builder: (ctx, setSheet) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Vincular OS Offline a uma OS Real',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Transfere horários (somente para a Descrição), dados, relato, falhas e fotos sem duplicar OS no IFS10.',
                    style: TextStyle(fontSize: 11.5, color: c.textMuted),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    value: concluirDireto,
                    onChanged: (v) => setSheet(() => concluirDireto = v),
                    title: Text(
                      'Enviar fotos/falhas e concluir (WORKDONE) direto',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                    subtitle: Text(
                      concluirDireto
                          ? 'Sobe tudo no IFS10 imediatamente na OS selecionada.'
                          : 'Padrão seguro: carrega no rascunho da OS para você revisar antes.',
                      style: TextStyle(fontSize: 11, color: c.textMuted),
                    ),
                  ),
                  const SizedBox(height: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 320),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: candidatas.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (_, i) {
                        final os = candidatas[i];
                        return ListTile(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                            side: BorderSide(color: c.borderSubtle),
                          ),
                          tileColor: c.inputBg,
                          leading: CircleAvatar(
                            backgroundColor: c.success.withOpacity(0.18),
                            child: Icon(Icons.link_rounded, color: c.success, size: 19),
                          ),
                          title: Text(
                            'OS #${os.woNo} · ${os.titulo}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.textPrimary),
                          ),
                          subtitle: Text(
                            '${os.site}/${os.orgCode}${os.mchCode.isNotEmpty ? ' · ${os.mchCode}' : ''}',
                            style: TextStyle(fontSize: 11, color: c.textMuted),
                          ),
                          onTap: () => Navigator.pop(ctx, (destino: os, concluirDireto: concluirDireto)),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (escolha == null || !mounted) return;
    final destino = escolha.destino;

    if (escolha.concluirDireto) {
      _atualizarUi(() {
        _sincronizandoTudo = true;
        _syncingOfflineId = off.localId;
      });
      try {
        final res = await _orchestrator.vincularESincronizarEmOsReal(
          registro: off,
          osDestino: destino,
          concluirEmWorkdone: true,
          tecnicoOnline: _tecnico,
        );
        final nov = await _offlineRepo.listar();
        if (mounted) {
          _atualizarUi(() => _osOffline = nov);
          _msg(res.mensagem);
          if (res.sincronizada) {
            await _carregar();
          }
        }
      } finally {
        if (mounted) {
          _atualizarUi(() {
            _sincronizandoTudo = false;
            _syncingOfflineId = null;
          });
        }
      }
      return;
    }

    final rascDestino = _rascunhoDe(destino);
    final resLink = mesclarOsOfflineNoRascunhoReal(
      offline: off,
      rascunhoDestino: rascDestino,
      woNoDestino: destino.woNo,
      taskSeqDestino: destino.taskSeq,
    );

    final fotosDestino = (rascDestino['fotos'] as List<FotoMovelAnexada>?) ?? <FotoMovelAnexada>[];
    rascDestino['fotos'] = fotosDestino;
    for (final foto in off.fotos) {
      final fLocal = File(foto.localPath);
      if (!fLocal.existsSync()) continue;
      if (!fotosDestino.any((x) => x.localPath == foto.localPath)) {
        fotosDestino.add(FotoMovelAnexada(
          itemId: foto.itemIdRemoto ?? 0,
          nome: foto.nomeArquivo,
          localPath: foto.localPath,
        ));
      }
      await _syncEngine.enfileirar(
        SyncJob(
          id: 'LINK_${DateTime.now().microsecondsSinceEpoch}',
          tipo: foto.destino == 'tarefa' ? SyncJobTipo.fotoTarefa : SyncJobTipo.fotoOs,
          idempotencyKey: 'LINK_FOTO_${destino.woNo}_${foto.shaHash}',
          chaveAlvo: 'WO_${destino.woNo}',
          descricaoHumana: 'Foto vinculada na OS #${destino.woNo}',
          criadoEmIso: DateTime.now().toIso8601String(),
          payload: {
            'woNo': destino.woNo,
            if (destino.taskSeq > 0) 'taskSeq': destino.taskSeq,
            'localPath': foto.localPath,
          },
        ),
      );
    }

    await _salvarRascunhosAgora();
    await _cofre.registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_OFFLINE_VINCULADA',
      titulo: 'OS Offline ${off.localId} vinculada à OS #${destino.woNo}',
      subtitulo: '${resLink.qtdPontosTransferidos} horário(s) na Descrição · ${resLink.qtdFotosPendentes} foto(s) · ${resLink.qtdFalhasTransferidas} falha(s)',
      status: 'ok',
      referencia: 'OS #${destino.woNo}',
      usuarioOverride: _tecnico?.resourceId ?? '',
    );
    await _offlineRepo.remover(off.localId);
    final nov = await _offlineRepo.listar();
    if (mounted) {
      _atualizarUi(() {
        _osOffline = nov;
        _aberta = destino.chave;
      });
      _msg('✅ Dados vinculados à OS #${destino.woNo}! Revise os horários na Descrição e conclua quando quiser.');
    }
  }

}
