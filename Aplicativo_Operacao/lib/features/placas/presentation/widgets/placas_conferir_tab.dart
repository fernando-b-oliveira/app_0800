part of '../placas_screen.dart';

extension _PlacasConferirTabExt on _PlacasScreenState {
  Widget _buildAbaConferir() {
    final reg = _regiaoEfetiva();
    return ListView(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF0C1D36), Color(0xFF132D52)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: const Color(0xFF28466E)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.24),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            children: [
              GestureDetector(
                onTap: _usarGpsConferir,
                child: Container(
                  width: 142,
                  height: 142,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const RadialGradient(
                      colors: [Color(0xFF38BDF8), Color(0xFF0284C7), Color(0xFF004B87)],
                    ),
                    border: Border.all(color: const Color(0xFF7DD3FC).withOpacity(0.7), width: 2),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF0EA5E9).withOpacity(0.45),
                        blurRadius: 24,
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      buscandoGps
                          ? const CircularProgressIndicator(color: Colors.white)
                          : const Icon(Icons.location_on_rounded, color: Colors.white, size: 40),
                      const SizedBox(height: 6),
                      Text(
                        buscandoGps ? 'Buscando\nsatélite...' : 'Usar minha\nlocalização',
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13.5),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                erroGps ??
                    (precisaoGps != null
                        ? 'Última leitura: ±${precisaoGps!.round()} m'
                        : 'Fique junto da placa, em lugar aberto'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: erroGps != null ? const Color(0xFFFCA5A5) : const Color(0xFF93C5FD),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: textoController,
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 13),
                      decoration: _inputDecoPlacas(hint: 'Coordenada, Link Maps ou TAG'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF0284C7),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _buscarTextoConferir,
                    icon: const Icon(Icons.search_rounded, size: 18),
                    label: const Text('Buscar', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 11),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _chipRegiao('AUTO', 'Automática'),
              ...kRegioes.map((r) => _chipRegiao(r.id, r.nome)),
            ],
          ),
        ),
        const SizedBox(height: 11),
        if (widget.modoOffline) _buildCardCapturaOffline() else _buildResultadoOnline(reg),
      ],
    );
  }

  Widget _chipRegiao(String id, String rotulo) {
    final c = FieldOpsColors.of(context);
    final ativo = regiaoId == id;
    return Padding(
      padding: const EdgeInsets.only(right: 7),
      child: InkWell(
        borderRadius: BorderRadius.circular(99),
        onTap: () async {
          await HapticFeedback.selectionClick();
          _atualizarUi(() => regiaoId = id);
          await _cofre.atualizarPreferencias((p) => p.copyWith(placasRegiao: id));
          if (!widget.modoOffline && coordAtual != null) {
            await _conferirCoordenada(coordAtual!, origem: origemCoord);
          }
        },
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7.5),
          decoration: BoxDecoration(
            color: ativo ? c.accent : c.surface,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: ativo ? c.accentSoft : c.border,
            ),
          ),
          child: Text(
            rotulo,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: ativo ? FontWeight.w800 : FontWeight.w600,
              color: ativo ? Colors.white : c.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCardCapturaOffline() {
    final c = FieldOpsColors.of(context);
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.warning.withOpacity(0.65)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _secaoTituloPlacas(Icons.inventory_2_rounded, c.warning, 'CAPTURA OFFLINE (PRÉ-PROCESSAMENTO)'),
          const SizedBox(height: 8),
          Text(
            'Pegue a coordenada pelo GPS acima (ou digite), tire a foto e salve. Com internet, o app cria a placa + ID Local no IFS.',
            style: TextStyle(fontSize: 12, color: c.textSecondary),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: ruaOfflineController,
            decoration: _inputDecoPlacas(hint: 'Rua / referência da placa (opcional)'),
          ),
          const SizedBox(height: 10),
          CaixaFotoPlacaWidget(
            titulo: '📷 Foto da Placa (Salva junto na fila)',
            onFotoCapturada: (b64) => fotoOfflineB64 = b64.isEmpty ? null : b64,
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFD97706),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
            ),
            onPressed: () async {
              final c = GeoUtils.lerCoordenada(textoController.text.trim()) ??
                  coordAtual ??
                  await _obterPosicaoGps();
              if (c == null) return;
              textoController.text = c.formatar();

              Future<void> salvarPonto() async {
                await _adicionarFilaOffline('PONTO_PLACA', {
                  'lat': c.lat,
                  'lon': c.lon,
                  'regiaoId': regiaoId,
                  'obs': ruaOfflineController.text.trim(),
                  'fotoBase64': fotoOfflineB64,
                });
                ruaOfflineController.clear();
                fotoOfflineB64 = null;
                if (mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('📦 Coordenada salva na Fila Offline para pré-processamento!'),
                    ),
                  );
                }
              }

              final duplicado = filaOffline.where((i) {
                if (i['tipo'] != 'PONTO_PLACA') return false;
                final pl = i['payload'] as Map?;
                final lat = (pl?['lat'] as num?)?.toDouble();
                final lon = (pl?['lon'] as num?)?.toDouble();
                if (lat == null || lon == null) return false;
                return GeoUtils.calcularDistanciaMetros(lat, lon, c.lat, c.lon) < 8.0;
              }).toList();

              if (duplicado.isNotEmpty) {
                _abrirModalConfirmacaoDuplicidade(
                  titulo: 'Ponto Offline Já Salvo!',
                  subtitulo: 'Já existe um ponto a menos de 8 metros salvo na sua Fila Offline.',
                  detalhes: [
                    Text('• Coordenada: ${c.formatar()}'),
                  ],
                  textoConfirmar: '⚡ Sim, salvar outro ponto mesmo assim',
                  onConfirmar: salvarPonto,
                );
              } else {
                await salvarPonto();
              }
            },
            icon: const Icon(Icons.save_alt),
            label: const Text('Salvar Coordenada + Foto na Fila Offline'),
          ),
        ],
      ),
    );
  }

  Widget _buildResultadoOnline(RegiaoPlaca? reg) {
    final c = FieldOpsColors.of(context);
    if (estadoResultado == null) {
      return Container(
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: c.border),
        ),
        child: Column(
          children: [
            Icon(Icons.explore_outlined, size: 36, color: c.accent.withOpacity(0.7)),
            const SizedBox(height: 8),
            Text(
              'Toque em "Usar minha localização" ou busque uma coordenada/TAG acima para abrir o mapa de 200 m.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12.5, color: c.textMuted),
            ),
          ],
        ),
      );
    }
    if (estadoResultado == 'conferindo') {
      return Padding(
        padding: const EdgeInsets.all(28),
        child: Center(child: CircularProgressIndicator(color: c.accent)),
      );
    }
    if (estadoResultado == 'erro') {
      return Container(
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: c.danger.withOpacity(0.14),
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: c.danger),
        ),
        child: Text('⚠️ ${erroResultado ?? "Erro"}', style: TextStyle(color: c.danger, fontWeight: FontWeight.w600)),
      );
    }

    final p = placaSelecionada ?? maisProxima;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (coordAtual != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.border),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'MAPA AO REDOR (200 M · ${placasProximas.length} PLACAS)',
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.textMuted),
                    ),
                    TextButton(
                      onPressed: () => _atualizarUi(() => verRadarEmVezDeMapa = !verRadarEmVezDeMapa),
                      child: Text(verRadarEmVezDeMapa ? '🗺️ Ver Mapa' : '🎯 Ver Radar'),
                    ),
                  ],
                ),
                if (verRadarEmVezDeMapa)
                  RadarPlacasWidget(centro: coordAtual!, placas: placasProximas, raioMesmaM: raioMesmaM)
                else
                  MapaPlacasInterativoWidget(
                    centro: coordAtual!,
                    placas: placasProximas,
                    raioMesmaM: raioMesmaM,
                    tagSelecionada: p?.tag,
                    onPlacaTap: _abrirModalOpcoesPlacaMapa,
                    onMapTap: (novoPonto) {
                      if (estadoResultado == 'nao_existe') {
                        _atualizarUi(() {
                          coordAtual = novoPonto;
                          textoController.text = novoPonto.formatar();
                        });
                      }
                    },
                  ),
              ],
            ),
          ),
        const SizedBox(height: 12),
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
              _linhaKv('Ponto / Coordenada', coordAtual?.formatar() ?? '—'),
              _linhaKv('Região', reg?.nome ?? '—'),
              if (p != null)
                _linhaKv('Placa selecionada', '${p.tag} (${p.distancia.toStringAsFixed(1)} m)'),
              const SizedBox(height: 12),
              if (estadoResultado == 'nao_existe' && reg != null && tagPrevista != null) ...[
                TextField(
                  controller: ruaNovaPlacaController,
                  style: TextStyle(color: c.textPrimary),
                  decoration: _inputDecoPlacas(hint: 'Rua / cruzamento para Endereço 1 (opcional)'),
                ),
                const SizedBox(height: 10),
                CaixaFotoPlacaWidget(
                  titulo: '📷 Foto da Nova Placa ($tagPrevista)',
                  onFotoCapturada: (b64) => fotoNovaPlacaB64 = b64.isEmpty ? null : b64,
                ),
                const SizedBox(height: 10),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.purple,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                  ),
                  onPressed: () => _iniciarFluxoCriarPlacaOnline(reg),
                  icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                  label: Text(
                    'Criar Placa no IFS ($tagPrevista)',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ] else if (p != null) ...[
                CaixaFotoPlacaWidget(
                  titulo: '📷 Anexar Foto no Objeto (${p.tag})',
                  onFotoCapturada: (b64) => _atualizarUi(() => fotoExistenteB64 = b64.isEmpty ? null : b64),
                ),
                if (fotoExistenteB64 != null) ...[
                  const SizedBox(height: 8),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () async {
                      await _abrirModalExecucaoComRollback(
                        tituloInicial: 'Anexando Foto em ${p.tag}...',
                        passos: [
                          _PassoExecucao(id: 'f1', texto: 'Enviar e vincular foto no Objeto ${p.tag}'),
                        ],
                        executarFn: (isCancelado, atualizarPasso) async {
                          atualizarPasso('f1', 'rodando', 'Enviando foto binária para ${p.tag}...');
                          final ok = await _placasService.anexarFotoIfs(
                            luName: 'EquipmentObject',
                            keyRef: PlacasService.keyRefDaPlaca(p.site, p.tag),
                            dataUrlOuBase64: fotoExistenteB64!,
                            nomeArquivo: '${p.tag}.jpg',
                          );
                          atualizarPasso(
                            'f1',
                            ok ? 'ok' : 'erro',
                            ok ? 'Foto anexada com sucesso em ${p.tag}' : 'Falha ao anexar foto em ${p.tag}',
                          );
                          if (ok) {
                            await _adicionarHistorico({
                              'tag': p.tag,
                              'site': p.site,
                              'tipo': 'PLACA_FOTO_ANEXADA',
                              'acao': 'Foto anexada no IFS',
                              'em': DateTime.now().toIso8601String(),
                              'temFoto': true,
                            });
                            _atualizarUi(() => fotoExistenteB64 = null);
                          }
                        },
                      );
                    },
                    icon: const Icon(Icons.cloud_upload_rounded, size: 18),
                    label: const Text('Enviar Foto para o Objeto no IFS', style: TextStyle(fontWeight: FontWeight.w800)),
                  ),
                ],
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
                        onPressed: () {
                          final cPl = CoordenadaLida(lat: p.lat, lon: p.lon, formato: 'mapa', casas: 6);
                          _atualizarUi(() {
                            widget.onTrocarAba(1);
                            tagReposAlvo = p.tag;
                            siteReposAlvo = p.site;
                            tagReposController.text = p.tag;
                            coordReposAntiga = cPl;
                            coordReposNova = cPl;
                            placasReposAoRedor = placasProximas;
                          });
                        },
                        icon: Icon(Icons.open_with_rounded, size: 16, color: c.accent),
                        label: const Text('Reposicionar', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.danger,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () => _selecionarPlacaProblema(p, vizinhas: placasProximas),
                        icon: const Icon(Icons.warning_amber_rounded, size: 16),
                        label: const Text('Problema', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
                      ),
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
                  icon: const Icon(Icons.add_location_alt_outlined, size: 17),
                  onPressed: () {
                    if (reg == null) return;
                    _abrirModalConfirmacaoDuplicidade(
                      titulo: 'Placa ${p.tag} Já Existe Aqui!',
                      subtitulo: 'Há uma placa cadastrada a ${p.distancia.toStringAsFixed(1)} m deste ponto.',
                      detalhes: [
                        Text('• Placa existente: ${p.tag}'),
                        Text('• Distância: ${p.distancia.toStringAsFixed(1)} m'),
                      ],
                      textoConfirmar: '⚡ Sim, cadastrar outra placa mesmo assim',
                      onConfirmar: () async {
                        final tags = await _placasService.listarTagsDaRegiao(reg);
                        final numPrev = PlacasService.proximoNumero(tags, reg);
                        final tPrev = PlacasService.tagDaPlaca(reg, numPrev);
                        _atualizarUi(() {
                          estadoResultado = 'nao_existe';
                          numeroPrevisto = numPrev;
                          tagPrevista = tPrev;
                        });
                      },
                    );
                  },
                  label: const Text('Cadastrar Nova Placa Mesmo Assim', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }


}
