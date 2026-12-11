part of '../placas_screen.dart';

extension _PlacasAcoesTabsX on _PlacasScreenState {
  // ================= ABA 2: REPOSICIONAR PLACA EXISTENTE =================
  Widget _buildAbaReposicionar() {
    final c = FieldOpsColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _secaoTituloPlacas(Icons.open_with_rounded, c.accent, 'REPOSICIONAR PLACA EXISTENTE'),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: tagReposController,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: c.textPrimary),
                      decoration: _inputDecoPlacas(hint: 'Digite a TAG (ex: CGR-PRO-0480)'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      final tag = tagReposController.text.trim().toUpperCase();
                      if (tag.isEmpty) return;
                      _atualizarUi(() => carregandoRepos = true);
                      final res = await _placasService.consultarPlacaPorTag(tag);
                      _atualizarUi(() => carregandoRepos = false);
                      if (res['ok'] == true) {
                        final pos = res['pos'] as Map?;
                        final cAnt = (pos != null && pos['Latitude'] != null)
                            ? CoordenadaLida(
                                lat: (pos['Latitude'] as num).toDouble(),
                                lon: (pos['Longitude'] as num).toDouble(),
                                formato: 'ifs',
                                casas: 6,
                              )
                            : null;
                        final cBase = cAnt ?? coordAtual ?? const CoordenadaLida(lat: -20.467679, lon: -54.635034, formato: 'padrao', casas: 6);
                        final viz = await _placasService.buscarPlacasProximas(cBase, 200.0);
                        _atualizarUi(() {
                          tagReposAlvo = tag;
                          siteReposAlvo = res['site']?.toString() ?? 'CGR';
                          coordReposAntiga = cAnt;
                          coordReposNova = cBase;
                          placasReposAoRedor = (viz['placas'] as List<PlacaExistente>?) ?? [];
                        });
                      } else if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Placa $tag não encontrada: ${res['erro']}')),
                        );
                      }
                    },
                    child: const Text('Buscar'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.accentSoft,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: () async {
                  _atualizarUi(() => carregandoRepos = true);
                  final coord = await _obterPosicaoGps();
                  if (coord == null) {
                    _atualizarUi(() => carregandoRepos = false);
                    return;
                  }
                  final viz = await _placasService.buscarPlacasProximas(coord, 200.0);
                  _atualizarUi(() => carregandoRepos = false);
                  final lista = (viz['placas'] as List<PlacaExistente>?) ?? [];
                  if (lista.isNotEmpty) {
                    final pl = lista.first;
                    final cPl = CoordenadaLida(lat: pl.lat, lon: pl.lon, formato: 'ifs', casas: 6);
                    _atualizarUi(() {
                      tagReposAlvo = pl.tag;
                      siteReposAlvo = pl.site;
                      tagReposController.text = pl.tag;
                      coordReposAntiga = cPl;
                      coordReposNova = cPl;
                      placasReposAoRedor = lista;
                    });
                  } else if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Nenhuma placa encontrada a até 200 m.')),
                    );
                  }
                },
                icon: const Icon(Icons.my_location),
                label: const Text('Buscar Placas Perto pelo GPS (200 m)'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (carregandoRepos)
          Padding(
            padding: const EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator(color: c.accent)),
          )
        else if (tagReposAlvo != null && coordReposNova != null)
          Container(
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '📍 Reposicionando: $tagReposAlvo',
                  style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                const SizedBox(height: 8),
                MapaPlacasInterativoWidget(
                  centro: coordReposAntiga ?? coordReposNova!,
                  placas: placasReposAoRedor,
                  tagSelecionada: tagReposAlvo,
                  pontoNovo: coordReposNova,
                  onPlacaTap: (pl) {
                    final cPl = CoordenadaLida(lat: pl.lat, lon: pl.lon, formato: 'ifs', casas: 6);
                    _atualizarUi(() {
                      tagReposAlvo = pl.tag;
                      siteReposAlvo = pl.site;
                      tagReposController.text = pl.tag;
                      coordReposAntiga = cPl;
                      coordReposNova = cPl;
                    });
                  },
                  onMapTap: (novoPonto) => _atualizarUi(() => coordReposNova = novoPonto),
                ),
                const SizedBox(height: 10),
                _linhaKv('Nova coordenada', coordReposNova!.formatar()),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.textPrimary,
                          side: BorderSide(color: c.border),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final coord = await _obterPosicaoGps();
                          if (coord != null) _atualizarUi(() => coordReposNova = coord);
                        },
                        icon: Icon(Icons.my_location_rounded, size: 16, color: c.accent),
                        label: const Text('Meu GPS', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.success,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _abrirConfirmacaoTriplaReposicionamento(
                          tag: tagReposAlvo!,
                          site: siteReposAlvo,
                          antiga: coordReposAntiga,
                          nova: coordReposNova!,
                        ),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Salvar Posição', style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  // ================= ABA 3: REPORTAR PROBLEMA (OS) =================
  Future<void> _carregarOsAnterioresDaPlaca(String tag) async {
    if (widget.modoOffline) {
      _atualizarUi(() {
        osAnterioresPlaca = [];
        carregandoOsPlaca = false;
      });
      return;
    }
    _atualizarUi(() => carregandoOsPlaca = true);
    final lista = await _placasService.buscarOsDaPlaca(tag);
    if (mounted) {
      _atualizarUi(() {
        osAnterioresPlaca = lista;
        carregandoOsPlaca = false;
      });
    }
  }

  Future<void> _selecionarPlacaProblema(
    PlacaExistente pl, {
    List<PlacaExistente>? vizinhas,
  }) async {
    _atualizarUi(() {
      widget.onTrocarAba(2);
      placaProblemaAlvo = pl;
      tagProblemaController.text = pl.tag;
      if (vizinhas != null) placasProblemaAoRedor = vizinhas;
      confirmandoPlacaProblema = true;
    });
    await _carregarOsAnterioresDaPlaca(pl.tag);
  }

  Future<void> _buscarPlacaAbaProblemaPorTexto() async {
    final txt = tagProblemaController.text.trim();
    if (txt.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Digite a TAG da placa (ex: CGR-PRO-0009) ou uma coordenada.')),
      );
      return;
    }
    _atualizarUi(() => buscandoPlacaProblema = true);
    final coordLida = GeoUtils.lerCoordenada(txt);
    if (coordLida != null) {
      coordAtual = coordLida;
      final v = await _placasService.buscarPlacasProximas(coordLida, 200.0);
      _atualizarUi(() => buscandoPlacaProblema = false);
      final lista = (v['placas'] as List<PlacaExistente>?) ?? [];
      if (lista.isNotEmpty) {
        await _selecionarPlacaProblema(lista.first, vizinhas: lista);
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Nenhuma placa encontrada a até 200 m dessa coordenada.')),
        );
      }
      return;
    }

    final tag = txt.toUpperCase();
    if (widget.modoOffline) {
      _atualizarUi(() => buscandoPlacaProblema = false);
      await _selecionarPlacaProblema(
        PlacaExistente(
          tag: tag,
          site: tag.startsWith('CRB') ? 'CRB' : (tag.startsWith('TLG') ? 'TLG' : 'CGR'),
          lat: coordAtual?.lat ?? -20.467679,
          lon: coordAtual?.lon ?? -54.635034,
          distancia: 0,
          regiao: regiaoDaTag(tag),
        ),
      );
      return;
    }

    final res = await _placasService.consultarPlacaPorTag(tag);
    _atualizarUi(() => buscandoPlacaProblema = false);
    if (res['ok'] != true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Placa $tag não encontrada no IFS: ${res['erro']}')),
        );
      }
      return;
    }
    final pos = res['pos'] as Map?;
    final lat = (pos?['Latitude'] as num?)?.toDouble() ?? (coordAtual?.lat ?? -20.467679);
    final lon = (pos?['Longitude'] as num?)?.toDouble() ?? (coordAtual?.lon ?? -54.635034);
    final cBase = CoordenadaLida(lat: lat, lon: lon, formato: 'ifs', casas: 6);
    final viz = await _placasService.buscarPlacasProximas(cBase, 200.0);
    final listaViz = (viz['placas'] as List<PlacaExistente>?) ?? [];
    await _selecionarPlacaProblema(
      PlacaExistente(
        tag: tag,
        site: res['site']?.toString() ?? 'CGR',
        lat: lat,
        lon: lon,
        distancia: 0,
        regiao: regiaoDaTag(tag),
      ),
      vizinhas: listaViz,
    );
  }

  Future<void> _dispararAberturaOsProblema() async {
    if (placaProblemaAlvo == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Primeiro busque ou selecione uma placa acima para vincular a OS!'),
        ),
      );
      return;
    }

    final pl = placaProblemaAlvo!;
    final obs = obsProblemaController.text.trim();

    if (widget.modoOffline) {
      Future<void> salvarOsOff() async {
        await _adicionarFilaOffline('PROBLEMA_OS', {
          'tag': pl.tag,
          'servico': servicoProblema,
          'obs': obs,
          'fotoBase64': fotoProblemaB64,
        });
        obsProblemaController.clear();
        _atualizarUi(() => fotoProblemaB64 = null);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('📦 OS da placa ${pl.tag} salva na Fila Offline!')),
          );
        }
      }

      final jaNaFila = filaOffline.where((i) {
        if (i['tipo'] != 'PROBLEMA_OS') return false;
        final p = i['payload'] as Map?;
        return p?['tag'] == pl.tag && p?['servico'] == servicoProblema;
      }).toList();

      if (jaNaFila.isNotEmpty) {
        _abrirModalConfirmacaoDuplicidade(
          titulo: 'OS Já Está na Fila Offline!',
          subtitulo: 'Você já adicionou uma OS de "$servicoProblema" para ${pl.tag}.',
          detalhes: [
            Text('• Placa: ${pl.tag}'),
            Text('• Serviço: $servicoProblema'),
          ],
          textoConfirmar: '⚡ Sim, salvar outra OS mesmo assim',
          onConfirmar: salvarOsOff,
        );
      } else {
        await salvarOsOff();
      }
      return;
    }

    Future<void> executarAberturaOsComRollback() async {
      int? woNoCriada;
      await _abrirModalExecucaoComRollback(
        tituloInicial: 'Abrindo OS em ${pl.tag}...',
        passos: [
          _PassoExecucao(id: 'os1', texto: 'Criar Ordem de Serviço ($servicoProblema) em ${pl.tag}'),
          _PassoExecucao(id: 'os2', texto: 'Gravar Observações e Coordenada na OS'),
          _PassoExecucao(
            id: 'os3',
            texto: (fotoProblemaB64 != null && fotoProblemaB64!.isNotEmpty)
                ? 'Anexar Foto na OS'
                : 'Foto (não selecionada)',
          ),
        ],
        executarFn: (isCancelado, atualizarPasso) async {
          final res = await _placasService.abrirOsPlaca(
            tag: pl.tag,
            site: pl.site,
            servico: servicoProblema,
            obs: obs,
            coord: coordAtual,
            fotoBase64: fotoProblemaB64,
            isCancelado: isCancelado,
            aoEtapa: (id, estado, texto) {
              if (id == 'os1' && estado == 'ok') {
                final m = RegExp(r'OS Nº\s*(\d+)').firstMatch(texto);
                if (m != null) woNoCriada = int.tryParse(m.group(1)!);
              }
              atualizarPasso(id, estado, texto);
            },
          );
          if (res['ok'] != true) {
            throw Exception(res['erro'] ?? 'Falha ao abrir OS na placa ${pl.tag}');
          }
          woNoCriada ??= (res['woNo'] as num?)?.toInt();

          if (!isCancelado() && woNoCriada != null) {
            await _adicionarHistorico({
              'tag': pl.tag,
              'site': pl.site,
              'woNo': woNoCriada,
              'servico': servicoProblema,
              if (obs.isNotEmpty) 'obs': obs,
              if (coordAtual != null) 'coord': coordAtual!.formatar(),
              if (fotoProblemaB64 != null && fotoProblemaB64!.isNotEmpty) 'temFoto': true,
              'acao': 'OS #$woNoCriada ($servicoProblema)',
              'em': DateTime.now().toIso8601String(),
            });
          }
        },
        rollbackFn: (atualizarPasso) async {
          if (woNoCriada != null) {
            await _placasService.excluirOsIfs(woNoCriada!);
            atualizarPasso('os3', 'revertido', 'Anexo cancelado');
            atualizarPasso('os2', 'revertido', 'Observações descartadas');
            atualizarPasso('os1', 'revertido', 'OS Nº $woNoCriada excluída do IFS');
          }
        },
        onConcluir: () {
          _carregarOsAnterioresDaPlaca(pl.tag);
        },
      );
    }

    final abertas = osAnterioresPlaca
        .where((o) => !kStatusOsFechados.contains(o['WoStatusId']?.toString()))
        .toList();

    if (abertas.isNotEmpty) {
      _abrirModalConfirmacaoDuplicidade(
        titulo: 'Já Existe OS Aberta para ${pl.tag}!',
        subtitulo: 'Encontramos ${abertas.length} OS(s) ativa(s) para esta placa no IFS.',
        detalhes: abertas
            .take(4)
            .map((o) => Text('• OS #${o['WoNo']}: ${o['ErrDescr'] ?? "Aberta"}'))
            .toList(),
        textoConfirmar: '⚡ Sim, abrir nova OS mesmo assim',
        onConfirmar: executarAberturaOsComRollback,
      );
    } else {
      await executarAberturaOsComRollback();
    }
  }

  Widget _buildAbaProblema() {
    final c = FieldOpsColors.of(context);
    final abertas = osAnterioresPlaca
        .where((o) => !kStatusOsFechados.contains(o['WoStatusId']?.toString()))
        .toList();

    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _secaoTituloPlacas(Icons.warning_amber_rounded, c.danger, 'REPORTAR PROBLEMA EM PLACA (ABRIR OS)'),
              const SizedBox(height: 6),
              Text(
                'Busque a placa pelo GPS (200 m) ou digite a TAG, confira OS abertas e abra a nova OS vinculada com foto.',
                style: TextStyle(fontSize: 12, color: c.textMuted),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: tagProblemaController,
                      style: TextStyle(fontFamily: 'monospace', fontSize: 13, color: c.textPrimary),
                      decoration: _inputDecoPlacas(hint: 'TAG (ex: CGR-PRO-0009) ou Coord'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.accent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: buscandoPlacaProblema ? null : _buscarPlacaAbaProblemaPorTexto,
                    child: const Text('Buscar', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: c.accentSoft,
                  side: BorderSide(color: c.border),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: buscandoPlacaProblema
                    ? null
                    : () async {
                        _atualizarUi(() => buscandoPlacaProblema = true);
                        final coord = coordAtual ?? await _obterPosicaoGps();
                        if (coord == null) {
                          _atualizarUi(() => buscandoPlacaProblema = false);
                          return;
                        }
                        coordAtual = coord;
                        if (!mounted) return;
                        if (widget.modoOffline) {
                          _atualizarUi(() => buscandoPlacaProblema = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Modo Offline: digite a TAG da placa no campo acima.')),
                          );
                          return;
                        }
                        final v = await _placasService.buscarPlacasProximas(coord, 200.0);
                        _atualizarUi(() => buscandoPlacaProblema = false);
                        final lista = (v['placas'] as List<PlacaExistente>?) ?? [];
                        if (lista.isNotEmpty) {
                          await _selecionarPlacaProblema(lista.first, vizinhas: lista);
                        } else if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Nenhuma placa encontrada a até 200 m.')),
                          );
                        }
                      },
                icon: buscandoPlacaProblema
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.my_location),
                label: Text(
                  buscandoPlacaProblema
                      ? 'Buscando placas próximas...'
                      : 'Buscar Placa Mais Próxima pelo GPS (200 m)',
                ),
              ),
              if (placasProblemaAoRedor.isNotEmpty && placaProblemaAlvo != null) ...[
                const SizedBox(height: 12),
                Text(
                  'MAPA AO REDOR (200 M · TOQUE NUMA PLACA PARA TROCAR)',
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.textMuted),
                ),
                const SizedBox(height: 6),
                MapaPlacasInterativoWidget(
                  centro: CoordenadaLida(
                    lat: placaProblemaAlvo!.lat,
                    lon: placaProblemaAlvo!.lon,
                    formato: 'ifs',
                    casas: 6,
                  ),
                  placas: placasProblemaAoRedor,
                  raioMesmaM: raioMesmaM,
                  tagSelecionada: placaProblemaAlvo!.tag,
                  onPlacaTap: (pl) => _selecionarPlacaProblema(pl, vizinhas: placasProblemaAoRedor),
                ),
              ],
              if (placaProblemaAlvo != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(13),
                  decoration: BoxDecoration(
                    color: c.accent.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.accent),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'É esta a placa? ${placaProblemaAlvo!.tag}',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: c.textPrimary),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        placaProblemaAlvo!.distancia > 0
                            ? 'Localizada a ~${placaProblemaAlvo!.distancia.toStringAsFixed(1)} m de você'
                            : 'Placa selecionada para abertura de OS',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                ),
                if (carregandoOsPlaca)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (abertas.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.danger.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.danger),
                    ),
                    child: Text(
                      '🚨 Atenção: já existe ${abertas.length} OS ABERTA para ${placaProblemaAlvo!.tag}!',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.danger),
                    ),
                  ),
                ] else if (!widget.modoOffline) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: c.success.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: c.success),
                    ),
                    child: Text(
                      '✅ Nenhuma OS aberta para ${placaProblemaAlvo!.tag}. Pode abrir normalmente.',
                      style: TextStyle(fontSize: 12.5, color: c.success, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                if (osAnterioresPlaca.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ...osAnterioresPlaca.take(5).map((o) {
                    final aberta = !kStatusOsFechados.contains(o['WoStatusId']?.toString());
                    return ListTile(
                      dense: true,
                      contentPadding: EdgeInsets.zero,
                      title: Text('OS #${o['WoNo']} · ${o['ErrDescr'] ?? ''}', style: TextStyle(color: c.textPrimary)),
                      subtitle: Text('Status: ${o['WoStatusId']} · Por: ${o['ReportedBy'] ?? ''}', style: TextStyle(color: c.textMuted)),
                      trailing: aberta
                          ? IconButton(
                              icon: Icon(Icons.delete_outline, color: c.danger),
                              onPressed: () async {
                                final wn = o['WoNo'] as int;
                                final snap = await _placasService.obterSnapshotOsIfs(wn);
                                final ok = await _placasService.excluirOsIfs(wn);
                                if (ok) {
                                  await _moverParaLixeira(snap);
                                  await _carregarOsAnterioresDaPlaca(placaProblemaAlvo!.tag);
                                }
                              },
                            )
                          : null,
                    );
                  }),
                ],
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: servicoProblema,
                dropdownColor: c.surface,
                style: TextStyle(color: c.textPrimary, fontSize: 13.5),
                items: kServicosOs
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) {
                  if (v != null) _atualizarUi(() => servicoProblema = v);
                },
                decoration: _inputDecoPlacas(label: 'Diretriz / Serviço'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: obsProblemaController,
                style: TextStyle(color: c.textPrimary),
                decoration: _inputDecoPlacas(label: 'Observações (Descr. da Falha)'),
              ),
              const SizedBox(height: 10),
              CaixaFotoPlacaWidget(
                titulo: '📷 Foto de Como Está a Placa',
                onFotoCapturada: (b64) => fotoProblemaB64 = b64.isEmpty ? null : b64,
              ),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.danger,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                ),
                onPressed: enviandoOs ? null : _dispararAberturaOsProblema,
                icon: const Icon(Icons.report_problem_rounded, size: 18),
                label: const Text(
                  'Abrir OS Vinculada à Placa',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
