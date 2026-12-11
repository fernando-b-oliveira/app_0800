part of '../os_movel_card.dart';

extension OsMovelCardAcoesExt on OsMovelCard {
  String _horaAgora() {
    final d = DateTime.now();
    return '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  String _somarMinutos(String hm, int deltaMin) {
    if (!ehHoraValida(hm)) hm = _horaAgora();
    final p = hm.split(':');
    var totalMin = (int.parse(p[0]) * 60 + int.parse(p[1]) + deltaMin) % (24 * 60);
    if (totalMin < 0) totalMin += 24 * 60;
    final hh = (totalMin ~/ 60).toString().padLeft(2, '0');
    final mm = (totalMin % 60).toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  Map<String, String> get _pontos => (rascunho['pontos'] as Map<String, String>);
  Map<String, bool> get _pontosNaoTem {
    final m = (rascunho['pontosNaoTem'] as Map<String, bool>?) ?? <String, bool>{};
    rascunho['pontosNaoTem'] = m;
    return m;
  }

  Map<String, String> get _pontosBatidos {
    final m = (rascunho['pontosBatidos'] as Map<String, String>?) ?? <String, String>{};
    rascunho['pontosBatidos'] = m;
    return m;
  }

  Map<String, bool> get _pontosEditadosManual {
    final m = (rascunho['pontosEditadosManual'] as Map<String, bool>?) ?? <String, bool>{};
    rascunho['pontosEditadosManual'] = m;
    return m;
  }

  void _marcarEdicaoManualHorario(String campo) {
    final atual = (_pontos[campo] ?? '').trim();
    final batido = (_pontosBatidos[campo] ?? '').trim();
    final naoTem = _pontosNaoTem[campo] == true;
    if (naoTem) {
      _pontosEditadosManual[campo] = batido.isNotEmpty;
    } else if (atual.isEmpty) {
      _pontosEditadosManual[campo] = false;
    } else {
      _pontosEditadosManual[campo] = batido.isEmpty || atual != batido;
    }
  }

  Map<String, dynamic> get _d0800 => (rascunho['dados0800'] as Map<String, dynamic>);
  Map<String, dynamic> get _dAcomp => (rascunho['dadosAcomp'] as Map<String, dynamic>);
  List<FotoMovelAnexada> get _fotos => (rascunho['fotos'] as List<FotoMovelAnexada>);
  Set<String> get _faltantes =>
      (rascunho['faltantes'] as Set<String>?) ?? <String>{};

  bool _temErro(String chave) => _faltantes.contains(chave);

  void _limparErro(String chave) {
    final setF = rascunho['faltantes'];
    if (setF is Set<String>) setF.remove(chave);
  }

  Future<void> _executarPassoPonto(BuildContext context, String passoId) async {
    await HapticFeedback.mediumImpact();
    final campo = _chavePontoPorPasso(passoId);
    final agora = _horaAgora();
    _pontos[campo] = agora;
    _pontosNaoTem[campo] = false;
    _limparErro('ponto_$campo');

    if (item.taskSeq > 0 && item.executionInstanceSeq > 0) {
      final estadoAntes = item.objstate;
      if (syncEngine != null) {
        final stOtimista = passoId == 'saida'
            ? 'ONROUTE'
            : (passoId == 'chegada'
                ? 'WAITINGATLOCATION'
                : (passoId == 'inicio_bo' ? 'WORKSTARTED' : 'COMPLETED'));
        item.objstate = stOtimista;
        _pontosBatidos[campo] = agora;
        _pontosEditadosManual[campo] = false;
        onChanged();
        await syncEngine!.enfileirar(
          SyncJob(
            id: 'PONTO_${item.woNo}_${passoId}_${DateTime.now().millisecondsSinceEpoch}',
            idempotencyKey: 'OSPONTO_${item.woNo}_${item.taskSeq}_$passoId',
            tipo: SyncJobTipo.osMovelPonto,
            chaveAlvo: 'WO_${item.woNo}',
            descricaoHumana: 'Ponto ${_nomeAmigavelPonto(campo)} · OS #${item.woNo}',
            payload: {
              'taskSeq': item.taskSeq,
              'execSeq': item.executionInstanceSeq,
              'passo': passoId,
              'currentState': estadoAntes,
            },
            criadoEmIso: DateTime.now().toIso8601String(),
          ),
        );
        await CofreDispositivoService().registrarEvento(
          modulo: 'os_movel',
          tipo: 'OS_PONTO_BATIDO',
          titulo: '${_nomeAmigavelPonto(campo)} ($agora) · ${item.titulo}',
          subtitulo: 'Ponto salvo · enviando em segundo plano',
          status: 'pendente',
          referencia: 'OS #${item.woNo}',
          usuarioOverride: tecnico.resourceId,
          detalhes: _detalhesHistoricoOs(),
        );
        AppLogger.i.info('OsMovelCard', 'Ponto ${_nomeAmigavelPonto(campo)} enfileirado (OS #${item.woNo})');
        onMsg('Ponto salvo · enviando');
        unawaited(syncEngine!.sincronizarPendentes(filtrarChaveAlvo: 'WO_${item.woNo}'));
        if (passoId == 'inicio_bo' && context.mounted) {
          acionarModoFocoOsAvulsa(context: context, item: item, onSalvarSegundoPlano: onChanged, cardExpandidoBuilder: (_) => this);
        }
      } else {
        try {
          onMsg('Enviando ponto...');
          final novoSt = await service.executarPontoCampo(
            item.taskSeq,
            item.executionInstanceSeq,
            passoId,
            estadoAntes,
          );
          item.objstate = novoSt;
          _pontosBatidos[campo] = agora;
          _pontosEditadosManual[campo] = false;
          onChanged();
          await CofreDispositivoService().registrarEvento(
            modulo: 'os_movel',
            tipo: 'OS_PONTO_BATIDO',
            titulo: '${_nomeAmigavelPonto(campo)} ($agora) · ${item.titulo}',
            subtitulo: 'Registrado em tempo real no IFS10 ($novoSt)',
            status: 'ok',
            referencia: 'OS #${item.woNo}',
            usuarioOverride: tecnico.resourceId,
            detalhes: _detalhesHistoricoOs(),
          );
          onMsg('Ponto registrado');
          if (passoId == 'inicio_bo' && context.mounted) {
            acionarModoFocoOsAvulsa(context: context, item: item, onSalvarSegundoPlano: onChanged, cardExpandidoBuilder: (_) => this);
          }
        } catch (e) {
          AppLogger.i.warn('OsMovelCard', 'Erro no ponto $campo OS #${item.woNo}', erro: e);
          _pontosEditadosManual[campo] = true;
          onChanged();
          onMsg('Erro no ponto · ver terminal');
        }
      }
    } else {
      _pontosEditadosManual[campo] = true;
      onChanged();
      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'OS_PONTO_BATIDO',
        titulo: '${_nomeAmigavelPonto(campo)} ($agora) · ${item.titulo}',
        subtitulo: 'Horário salvo localmente (OS provisória)',
        status: 'pendente',
        referencia: 'OS #${item.woNo}',
        usuarioOverride: tecnico.resourceId,
        detalhes: _detalhesHistoricoOs(),
      );
      onMsg('Horário salvo localmente!');
    }
  }

  String _chavePontoPorPasso(String passoId) {
    switch (passoId) {
      case 'saida':
        return 'saida';
      case 'chegada':
        return 'chegada';
      case 'inicio_bo':
        return 'inicioBo';
      default:
        return 'fim';
    }
  }

  String _nomeAmigavelPonto(String campo) {
    switch (campo) {
      case 'saida':
        return '1. Saída da MSGÁS';
      case 'chegada':
        return '2. Chegada no Local';
      case 'inicioBo':
        return '3. Início do Diagnóstico';
      default:
        return '4. Saída do Local (Fim)';
    }
  }

  Map<String, dynamic> _detalhesHistoricoOs({String? descricaoEnviada, String? fotoNome, int? fotoItemId}) {
    final editados = listarPontosEditadosManualmente(
      pontos: _pontos,
      pontosBatidos: _pontosBatidos,
      pontosEditadosManual: _pontosEditadosManual,
      pontosNaoTem: _pontosNaoTem,
    );
    return {
      'woNo': item.woNo,
      'taskSeq': item.taskSeq,
      'titulo': item.titulo,
      'site': item.site,
      'orgCode': item.orgCode,
      'mchCode': item.mchCode,
      'mchDesc': item.mchDesc,
      'pontos': {
        'saida': _pontosNaoTem['saida'] == true ? 'Não tem' : (_pontos['saida'] ?? ''),
        'chegada': _pontosNaoTem['chegada'] == true ? 'Não tem' : (_pontos['chegada'] ?? ''),
        'inicio': _pontosNaoTem['inicioBo'] == true ? 'Não tem' : (_pontos['inicioBo'] ?? ''),
        'fim': _pontosNaoTem['fim'] == true ? 'Não tem' : (_pontos['fim'] ?? ''),
      },
      'ajusteManual': editados.isNotEmpty,
      if (editados.isNotEmpty) 'pontosEditados': editados,
      if (rascunho['is0800'] == true) 'dados0800': Map<String, dynamic>.from(_d0800),
      if (rascunho['isAcomp'] == true) 'dadosAcomp': Map<String, dynamic>.from(_dAcomp),
      'relato': (rascunho['relatoCampo'] ?? '').toString(),
      if (_fotos.isNotEmpty) 'qtdFotos': _fotos.length,
      if (fotoNome != null) 'fotoNome': fotoNome,
      if (fotoItemId != null) 'fotoItemId': fotoItemId,
      if (_fotos.isNotEmpty || fotoNome != null) 'temFoto': true,
      if (descricaoEnviada != null && descricaoEnviada.isNotEmpty)
        'descricaoEnviada': descricaoEnviada,
    };
  }

  Future<void> _selecionarHoraPicker(
    BuildContext context, {
    required String? valorAtual,
    required ValueChanged<String> aoEscolher,
  }) async {
    TimeOfDay inicial = TimeOfDay.now();
    if (valorAtual != null && ehHoraValida(valorAtual)) {
      final p = valorAtual.split(':');
      inicial = TimeOfDay(hour: int.parse(p[0]), minute: int.parse(p[1]));
    }
    final picked = await showTimePicker(
      context: context,
      initialTime: inicial,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null) return;
    final hh = picked.hour.toString().padLeft(2, '0');
    final mm = picked.minute.toString().padLeft(2, '0');
    aoEscolher('$hh:$mm');
  }

  Future<void> _selecionarDataPicker(
    BuildContext context,
    Map<String, dynamic> map,
    String keyVal,
    String chaveErro,
  ) async {
    final atual = DateTime.tryParse((map[keyVal] ?? '').toString()) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: atual,
      firstDate: DateTime(2024),
      lastDate: DateTime(2032),
    );
    if (picked == null) return;
    final ymd =
        '${picked.year}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
    map[keyVal] = ymd;
    // Sincroniza data entre 0800 e Acomp para evitar divergência acidental
    _d0800['data'] = ymd;
    _dAcomp['data'] = ymd;
    _limparErro(chaveErro);
    onChanged();
  }

  String _fmtDataBr(String? ymd) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch((ymd ?? '').trim());
    if (m != null) return '${m.group(3)}/${m.group(2)}/${m.group(1)}';
    return 'Selecionar data';
  }

  Future<void> _abrirRotaMaps() async {
    final destino = item.mchDesc.isNotEmpty
        ? item.mchDesc
        : (item.mchCode.isNotEmpty ? item.mchCode : item.titulo);
    final url = 'https://www.google.com/maps/search/?api=1&query=${Uri.encodeComponent(destino)}';
    try {
      await InAppBrowser.openWithSystemBrowser(url: WebUri(url));
    } on Object catch (e) {
      AppLogger.i.debug('OsMovelCard', 'Fallback acionado', erro: e);
      await Clipboard.setData(ClipboardData(text: destino));
      onMsg('📍 Endereço copiado: $destino');
    }
  }

  Future<void> _tirarOuEscolherFoto(BuildContext context) async {
    final c = FieldOpsColors.of(context);
    final fonte = await showModalBottomSheet<ImageSource>(
      context: context,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
              Text(
                'Anexar Foto na Ordem de Serviço (IFS10)',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: c.textPrimary),
              ),
              const SizedBox(height: 4),
              Text(
                'OS #${item.woNo} · Salva no IFS10 e pronta para enviar no Teams',
                style: TextStyle(fontSize: 11, color: c.textMuted),
              ),
              const SizedBox(height: 6),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: c.accent.withOpacity(0.18),
                  child: Icon(Icons.camera_alt_rounded, color: c.accent),
                ),
                title: Text('Tirar foto agora com a câmera', style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
                subtitle: Text('Abre a câmera direto no atendimento', style: TextStyle(fontSize: 11.5, color: c.textMuted)),
                onTap: () => Navigator.pop(ctx, ImageSource.camera),
              ),
              ListTile(
                leading: CircleAvatar(
                  backgroundColor: c.success.withOpacity(0.18),
                  child: Icon(Icons.photo_library_rounded, color: c.success),
                ),
                title: Text('Escolher imagem da galeria', style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
                onTap: () => Navigator.pop(ctx, ImageSource.gallery),
              ),
            ],
          ),
        ),
      ),
    );
    if (fonte == null) return;
    await ModoFocoController.instance.suprimirProximoPip();
    final picked = await ImagePicker().pickImage(source: fonte, imageQuality: 82);
    if (picked == null) return;
    try {
      onMsg('📷 Anexando foto na OS #${item.woNo} (IFS10)...');
      final f = await service.enviarFotoParaOsETarefa(
        woNo: item.woNo,
        file: File(picked.path),
      );
      _fotos.add(f);
      onChanged();
      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'OS_FOTO_ANEXADA',
        titulo: 'Foto #${f.itemId} anexada · ${item.titulo}',
        subtitulo: 'Arquivo ${f.nome} vinculado à OS #${item.woNo} no IFS10',
        status: 'ok',
        referencia: 'OS #${item.woNo}',
        usuarioOverride: tecnico.resourceId,
        detalhes: _detalhesHistoricoOs(fotoNome: f.nome, fotoItemId: f.itemId),
      );
      await HapticFeedback.mediumImpact();
      onMsg('✅ Foto #${f.itemId} anexada à OS ${item.woNo}!');
    } catch (e) {
      AppLogger.i.warn('OsMovelCard', 'Foto da OS #${item.woNo} não enviada online', erro: e);
      if (syncEngine != null && erroRecuperavelOffline(e)) {
        try {
          final salva = await MediaLocalStore().preservarFotoOffline(
            arquivoOrigem: File(picked.path),
            chaveReferencia: 'WO${item.woNo}_OS',
          );
          final localFoto = FotoMovelAnexada(
            itemId: 0,
            nome: salva.nomeArquivo,
            localPath: salva.caminhoPermanente,
          );
          _fotos.add(localFoto);
          onChanged();
          await syncEngine!.enfileirar(
            SyncJob(
              id: 'FO_${item.woNo}_${DateTime.now().millisecondsSinceEpoch}',
              idempotencyKey: 'FOTOOS_${item.woNo}_${salva.hashDeterministico}',
              tipo: SyncJobTipo.fotoOs,
              chaveAlvo: 'WO_${item.woNo}',
              descricaoHumana: 'Foto OS #${item.woNo} · ${item.titulo}',
              payload: {
                'woNo': item.woNo,
                'localPath': salva.caminhoPermanente,
                'hash': salva.hashDeterministico,
              },
              criadoEmIso: DateTime.now().toIso8601String(),
            ),
          );
          await CofreDispositivoService().registrarEvento(
            modulo: 'os_movel',
            tipo: 'OS_FOTO_ANEXADA',
            titulo: 'Foto offline salva · ${item.titulo}',
            subtitulo: 'Na fila de sincronização (${salva.nomeArquivo})',
            status: 'pendente',
            referencia: 'OS #${item.woNo}',
            usuarioOverride: tecnico.resourceId,
            detalhes: _detalhesHistoricoOs(fotoNome: salva.nomeArquivo, fotoItemId: 0),
          );
          await HapticFeedback.mediumImpact();
          onMsg('📥 Foto salva offline (${salva.nomeArquivo}). Será anexada ao sincronizar.');
          return;
        } catch (errLocal) {
          AppLogger.i.error('OsMovelCard', 'Erro ao salvar foto offline da OS #${item.woNo}', erro: errLocal);
        }
      }
      onMsg('❌ Erro ao enviar foto: ${limparPrefixoException(e.toString())}');
    }
  }

  String _textoIdenticoOsAtual() {
    final salvo = (rascunho['ultimoTextoEnviado'] ?? '').toString();
    if (salvo.trim().isNotEmpty) return salvo;
    final tecNome = (rascunho['tecnicoNome'] ?? tecnico.resourceId).toString();
    return montarTextoFalhaCampo(
      falhaOriginal: item.falhaOriginal,
      tecnicoNome: tecNome,
      pontos: _pontos,
      pontosNaoTem: _pontosNaoTem,
      pontosBatidos: _pontosBatidos,
      pontosEditadosManual: _pontosEditadosManual,
      is0800: rascunho['is0800'] == true,
      isAcomp: rascunho['isAcomp'] == true,
      dados0800: _d0800,
      dadosAcomp: _dAcomp,
      relatoCampo: (rascunho['relatoCampo'] ?? '').toString(),
      semRelato: rascunho['semRelato'] == true,
    );
  }

  Future<void> _compartilharNoTeams(
    BuildContext context, {
    String? textoOverride,
    List<FotoMovelAnexada>? fotosOverride,
  }) async {
    final textoBruto = (textoOverride != null && textoOverride.trim().isNotEmpty)
        ? textoOverride
        : _textoIdenticoOsAtual();
    final textoFinal = removerObservacaoHorariosParaTeams(textoBruto);
    final listaFotos = fotosOverride ?? _fotos;
    final caminhos = listaFotos
        .where((f) => f.localPath != null && File(f.localPath!).existsSync())
        .map((f) => f.localPath!)
        .toList();

    await Clipboard.setData(ClipboardData(text: textoFinal));
    final res = await CofreDispositivoService().compartilharParaTeams(
      texto: textoFinal,
      caminhosFotos: caminhos,
      titulo: 'OS #${item.woNo} — ${item.titulo}',
    );
    if (res['ok'] == true) {
      final tecNome = (rascunho['tecnicoNome'] ?? tecnico.resourceId).toString();
      await CofreDispositivoService().registrarEvento(
        modulo: 'os_movel',
        tipo: 'OS_ENVIADA_TEAMS',
        titulo: 'Enviada ao Teams — ${item.titulo}',
        subtitulo: '${caminhos.length} foto(s) + descrição idêntica da OS',
        status: 'ok',
        referencia: 'OS #${item.woNo}',
        usuarioOverride: tecNome.isNotEmpty ? tecNome : tecnico.resourceId,
        detalhes: _detalhesHistoricoOs(descricaoEnviada: textoFinal),
      );
      await HapticFeedback.mediumImpact();
      final abriuDireto = res['abriuTeamsDireto'] == true;
      onMsg(
        '📤 ${abriuDireto ? 'Abrindo Microsoft Teams' : 'Escolha o Microsoft Teams'} com a descrição da OS #${item.woNo}'
        '${caminhos.isNotEmpty ? ' e ${caminhos.length} foto(s)' : ''} (texto também copiado)!',
      );
    } else {
      onMsg('❌ Não foi possível abrir o Teams: ${res['erro'] ?? 'tente colar o texto copiado manualmente'}.');
    }
  }

  Future<void> _mostrarModalPosConclusaoTeams(
    BuildContext context, {
    required String textoOs,
    required List<FotoMovelAnexada> fotos,
  }) =>
      mostrarModalPosConclusaoTeams(
        context,
        woNo: item.woNo,
        fotos: fotos,
        labelEnviar: 'Enviar para o Teams',
        onEnviarTeams: () => _compartilharNoTeams(
          context,
          textoOverride: textoOs,
          fotosOverride: fotos,
        ),
      );

  Future<void> _abrirPreviewFoto(BuildContext context, FotoMovelAnexada f) =>
      abrirPreviewFotoOsMovel(context, f);

  Future<void> _abrirPainelTodosHorarios(BuildContext context) =>
      abrirPainelTodosHorariosSheet(
        context,
        item: item,
        tecnico: tecnico,
        rascunho: rascunho,
        pontos: _pontos,
        pontosNaoTem: _pontosNaoTem,
        d0800: _d0800,
        dAcomp: _dAcomp,
        metaPontos: OsMovelCard._metaPontos,
        nomeAmigavelPonto: _nomeAmigavelPonto,
        fmtDataBr: _fmtDataBr,
        horaAgora: _horaAgora,
        somarMinutos: _somarMinutos,
        selecionarHoraPicker: _selecionarHoraPicker,
        selecionarDataPicker: _selecionarDataPicker,
        marcarEdicaoManualHorario: _marcarEdicaoManualHorario,
        limparErro: _limparErro,
        detalhesHistoricoOs: () => _detalhesHistoricoOs(),
        onChanged: onChanged,
      );

  Future<void> _editarPontoDialog(BuildContext context, String titulo, String campo) =>
      editarPontoDialogOsMovel(
        context,
        item: item,
        tecnico: tecnico,
        titulo: titulo,
        campo: campo,
        pontos: _pontos,
        pontosNaoTem: _pontosNaoTem,
        horaAgora: _horaAgora,
        nomeAmigavelPonto: _nomeAmigavelPonto,
        selecionarHoraPicker: _selecionarHoraPicker,
        marcarEdicaoManualHorario: _marcarEdicaoManualHorario,
        limparErro: _limparErro,
        detalhesHistoricoOs: () => _detalhesHistoricoOs(),
        onChanged: onChanged,
      );

  Future<void> _selecionarOcorrencia0800Sheet(BuildContext context) =>
      selecionarOcorrencia0800Sheet(
        context,
        rascunho: rascunho,
        d0800: _d0800,
        iconeOcorrencia: OsMovelCard._iconeOcorrencia,
        limparErro: _limparErro,
        onChanged: onChanged,
      );


  Future<void> _abrirDialogNovaTarefa(BuildContext context) =>
      abrirDialogNovaTarefaOs(
        context,
        item: item,
        tecnico: tecnico,
        service: service,
        onRecarregarTarefas: onRecarregarTarefas,
        onMsg: onMsg,
      );

  Future<void> _abrirDialogEditarDiretriz(BuildContext context) async {
    if (!criadaNoApp) {
      onMsg('Edição de diretriz permitida apenas para OS criadas neste dispositivo.');
      return;
    }
    await abrirDialogEditarDiretrizOs(
      context,
      item: item,
      tecnico: tecnico,
      service: service,
      detalhesHistoricoOs: () => _detalhesHistoricoOs(),
      onDiretrizAlterada: onDiretrizAlterada,
      onMsg: onMsg,
    );
  }

  Future<void> _confirmarECancelarOs(BuildContext context) async {
    await confirmarECancelarOsApp(
      context,
      item: item,
      tecnico: tecnico,
      service: service,
      detalhesHistoricoOs: () => _detalhesHistoricoOs(),
      onCancelada: onCancelada,
      onMsg: onMsg,
    );
  }

  Future<void> _anexarPdf(BuildContext context) async {
    await anexarPdfComRenomeacaoOs(
      context,
      woNo: item.woNo,
      taskSeq: item.taskSeq > 0 ? item.taskSeq : null,
      tituloOs: item.titulo,
      tecnicoId: tecnico.resourceId,
      service: service,
      syncEngine: syncEngine,
      onMsg: onMsg,
    );
  }

  Future<void> _finalizarComValidacao(BuildContext context) async {
    while (true) {
      if (!context.mounted) return;
      final c = FieldOpsColors.of(context);
      final tecNome = (rascunho['tecnicoNome'] ?? tecnico.resourceId).toString();
      final is0800 = rascunho['is0800'] == true;
      final isAcomp = rascunho['isAcomp'] == true;
      final relato = (rascunho['relatoCampo'] ?? '').toString();
      final semRelato = rascunho['semRelato'] == true;

      final validacao = validarFinalizacaoOsCampo(
        tecnicoNome: tecNome,
        pontos: _pontos,
        pontosNaoTem: _pontosNaoTem,
        is0800: is0800,
        isAcomp: isAcomp,
        dados0800: _d0800,
        dadosAcomp: _dAcomp,
        relatoCampo: relato,
        semRelato: semRelato,
      );

      if (!validacao.valido) {
        await HapticFeedback.heavyImpact();
        rascunho['faltantes'] = validacao.chavesFaltantes;
        onChanged();
        if (!context.mounted) return;
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            backgroundColor: c.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
              side: BorderSide(color: c.warning),
            ),
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: c.warning),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Campos pendentes antes de concluir',
                    style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                  ),
                ),
              ],
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Preencha os itens destacados em vermelho ou marque "Não tem":',
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary),
                    ),
                    const SizedBox(height: 10),
                    for (final m in validacao.mensagens)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 5),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('• ', style: TextStyle(color: c.danger, fontWeight: FontWeight.bold)),
                            Expanded(child: Text(m, style: TextStyle(fontSize: 12.5, color: c.danger))),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _abrirPainelTodosHorarios(context);
                },
                child: const Text('Editar Horários'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: c.accent, foregroundColor: Colors.white),
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Preencher Agora'),
              ),
            ],
          ),
        );
        return;
      }

      final txt = montarTextoFalhaCampo(
        falhaOriginal: item.falhaOriginal,
        tecnicoNome: tecNome,
        pontos: _pontos,
        pontosNaoTem: _pontosNaoTem,
        pontosBatidos: _pontosBatidos,
        pontosEditadosManual: _pontosEditadosManual,
        is0800: is0800,
        isAcomp: isAcomp,
        dados0800: _d0800,
        dadosAcomp: _dAcomp,
        relatoCampo: relato,
        semRelato: semRelato,
      );

      final dataBase = (_d0800['data'] ?? _dAcomp['data'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();
      final seq = resolverSequenciaCronologicaIso(
        dataYmd: dataBase,
        horaChamada: is0800 ? _d0800['horaChamada']?.toString() : null,
        semHoraChamada: !is0800 || _d0800['semHoraChamada'] == true,
        pontos: _pontos,
        pontosNaoTem: _pontosNaoTem,
      );

      final acaoModal = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: c.success, width: 1.2),
          ),
          titlePadding: const EdgeInsets.fromLTRB(16, 16, 16, 6),
          contentPadding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
          title: Row(
            children: [
              Icon(Icons.verified_outlined, color: c.success, size: 22),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Confirmar Serviço Concluído · OS ${item.woNo}',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
            ],
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      'Os horários confirmados serão enviados de uma vez para o Lançamento e Descrição da Falha. A OS ficará como Serviço Concluído e sairá da sua fila.',
                      style: TextStyle(fontSize: 11.5, color: c.success, height: 1.3, fontWeight: FontWeight.w600),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.inputBg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              '⏱️ HORÁRIOS (${_fmtDataBr(dataBase)})',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
                            ),
                            InkWell(
                              onTap: () => Navigator.pop(ctx, 'editar_horarios'),
                              child: Row(
                                children: [
                                  Icon(Icons.edit_calendar_rounded, size: 14, color: c.accent),
                                  const SizedBox(width: 3),
                                  Text('Ajustar horários', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accent)),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 7),
                        if (is0800)
                          _linhaResumoHoraModal(
                            c,
                            'Chamada 0800',
                            _d0800['semHoraChamada'] == true ? 'Não tem' : (_d0800['horaChamada']?.toString() ?? '-'),
                          ),
                        _linhaResumoHoraModal(
                          c,
                          '1. Saída MSGÁS',
                          _pontosNaoTem['saida'] == true ? 'Não tem' : (_pontos['saida'] ?? '-'),
                        ),
                        _linhaResumoHoraModal(
                          c,
                          '2. Chegada Local',
                          _pontosNaoTem['chegada'] == true ? 'Não tem' : (_pontos['chegada'] ?? '-'),
                        ),
                        _linhaResumoHoraModal(
                          c,
                          '3. Início do Diagnóstico',
                          _pontosNaoTem['inicioBo'] == true ? 'Não tem' : (_pontos['inicioBo'] ?? '-'),
                        ),
                        _linhaResumoHoraModal(
                          c,
                          '4. Saída / Fim',
                          _pontosNaoTem['fim'] == true ? 'Não tem' : (_pontos['fim'] ?? '-'),
                        ),
                        if (seq.virouMeiaNoite)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              '🌙 Inclui virada de meia-noite (+1 dia automático no IFS).',
                              style: TextStyle(fontSize: 10.5, color: c.purple, fontWeight: FontWeight.w600),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    '📄 PRÉVIA DA DESCRIÇÃO DA FALHA (1 ITEM POR LINHA):',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.textMuted),
                  ),
                  const SizedBox(height: 5),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.inputBg,
                      borderRadius: BorderRadius.circular(11),
                      border: Border.all(color: c.borderSubtle),
                    ),
                    child: SelectableText(
                      txt.replaceAll('\r\n', '\n'),
                      style: TextStyle(fontFamily: 'monospace', fontSize: 11, color: c.textSecondary, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'cancelar'),
              child: const Text('Voltar'),
            ),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: c.success,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
              ),
              icon: const Icon(Icons.cloud_done_rounded, size: 18),
              label: const Text('Confirmar · Serviço Concluído', style: TextStyle(fontWeight: FontWeight.w800)),
              onPressed: () => Navigator.pop(ctx, 'confirmar'),
            ),
          ],
        ),
      );

      if (acaoModal == 'editar_horarios') {
        if (!context.mounted) return;
        await _abrirPainelTodosHorarios(context);
        if (!context.mounted) return;
        continue;
      }
      if (acaoModal != 'confirmar') return;

      if (!context.mounted) return;
      final etapaNotifier = ValueNotifier<String>('Iniciando sincronização com o IFS10...');
      unawaited(showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (ctx) => PopScope(
          canPop: false,
          child: AlertDialog(
            backgroundColor: c.surface,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            content: ValueListenableBuilder<String>(
              valueListenable: etapaNotifier,
              builder: (_, etapa, __) => Row(
                children: [
                  SizedBox(
                    width: 26,
                    height: 26,
                    child: CircularProgressIndicator(strokeWidth: 2.6, color: c.success),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      etapa,
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ));

      try {
        await service.sincronizarHorariosEConcluirNoIFS(
          item: item,
          textoErrDescrLo: txt,
          is0800: is0800,
          isAcomp: isAcomp,
          dados0800: _d0800,
          dadosAcomp: _dAcomp,
          pontos: _pontos,
          pontosNaoTem: _pontosNaoTem,
          aoProgresso: (etapa) => etapaNotifier.value = etapa,
        );
        if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
        etapaNotifier.dispose();
        rascunho['ultimoTextoEnviado'] = txt;
        await CofreDispositivoService().registrarEvento(
          modulo: 'os_movel',
          tipo: 'OS_CONCLUIDA',
          titulo: 'Serviço Concluído — ${item.titulo}',
          subtitulo: relato.trim().isNotEmpty ? relato.trim() : 'Finalizada em campo',
          status: 'ok',
          referencia: 'OS #${item.woNo}',
          usuarioOverride: tecNome.isNotEmpty ? tecNome : tecnico.resourceId,
          detalhes: _detalhesHistoricoOs(descricaoEnviada: txt),
        );
        await HapticFeedback.heavyImpact();
        if (context.mounted) {
          await _mostrarModalPosConclusaoTeams(
            context,
            textoOs: txt,
            fotos: List<FotoMovelAnexada>.from(_fotos),
          );
        }
        item.woObjstate = 'WORKDONE';
        item.objstate = 'COMPLETED';
        unawaited(ModoFocoController.instance.encerrarFoco(woNo: item.woNo, taskSeq: item.taskSeq));
        onFinalizada();
        onMsg('✅ OS ${item.woNo} marcada como Serviço Concluído e removida da sua fila!');
      } catch (e) {
        if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
        etapaNotifier.dispose();
        final errLimpo = limparPrefixoException(e.toString());
        if (syncEngine != null && erroRecuperavelOffline(e)) {
          rascunho['ultimoTextoEnviado'] = txt;
          onChanged();
          await syncEngine!.enfileirar(
            SyncJob(
              id: 'CONC_${item.woNo}_${DateTime.now().millisecondsSinceEpoch}',
              idempotencyKey: 'OSCONC_${item.woNo}',
              tipo: SyncJobTipo.osMovelConcluir,
              chaveAlvo: 'WO_${item.woNo}',
              descricaoHumana: 'Concluir OS #${item.woNo} · ${item.titulo}',
              payload: {
                'item': item.toJson(),
                'textoErrDescrLo': txt,
                'is0800': is0800,
                'isAcomp': isAcomp,
                'dados0800': Map<String, dynamic>.from(_d0800),
                'dadosAcomp': Map<String, dynamic>.from(_dAcomp),
                'pontos': Map<String, String>.from(_pontos),
                'pontosNaoTem': Map<String, bool>.from(_pontosNaoTem),
              },
              criadoEmIso: DateTime.now().toIso8601String(),
            ),
          );
          await CofreDispositivoService().registrarEvento(
            modulo: 'os_movel',
            tipo: 'OS_CONCLUIDA',
            titulo: 'Concluída offline — ${item.titulo}',
            subtitulo: 'Enfileirada para sincronizar ($errLimpo)',
            status: 'pendente',
            referencia: 'OS #${item.woNo}',
            usuarioOverride: tecNome.isNotEmpty ? tecNome : tecnico.resourceId,
            detalhes: _detalhesHistoricoOs(descricaoEnviada: txt),
          );
          await HapticFeedback.heavyImpact();
          if (context.mounted) {
            await _mostrarModalPosConclusaoTeams(
              context,
              textoOs: txt,
              fotos: List<FotoMovelAnexada>.from(_fotos),
            );
          }
          item.woObjstate = 'WORKDONE';
          item.objstate = 'COMPLETED';
          onFinalizada();
          onMsg('📥 OS ${item.woNo} finalizada offline! Toque em "Sincronizar OS" ao reconectar.');
          return;
        }
        await CofreDispositivoService().registrarEvento(
          modulo: 'os_movel',
          tipo: 'OS_CONCLUIDA',
          titulo: 'Erro ao concluir — ${item.titulo}',
          subtitulo: errLimpo,
          status: 'erro',
          referencia: 'OS #${item.woNo}',
          usuarioOverride: tecNome.isNotEmpty ? tecNome : tecnico.resourceId,
          detalhes: _detalhesHistoricoOs(descricaoEnviada: txt),
        );
        onMsg('❌ Erro ao concluir OS no IFS: $errLimpo');
      }
      return;
    }
  }

  Widget _linhaResumoHoraModal(FieldOpsColors c, String rotulo, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(rotulo, style: TextStyle(fontSize: 12, color: c.textSecondary)),
          Text(
            valor,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: valor == 'Não tem' ? c.warning : c.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

}
