import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../network/ifs_client.dart';
import '../storage/cofre_dispositivo_service.dart';
import '../storage/historico_hidratacao_service.dart';
import '../theme/app_theme.dart';

class HistoricoDispositivoView extends StatefulWidget {
  final String modulo; // 'os_movel' | 'medidas_rds' | 'placas'
  final Widget? headerExtra;
  final Future<void> Function(EventoHistoricoDispositivo ev)? onExcluirEvento;
  final bool mostrarLista;

  const HistoricoDispositivoView({
    super.key,
    required this.modulo,
    this.headerExtra,
    this.onExcluirEvento,
    this.mostrarLista = true,
  });

  @override
  State<HistoricoDispositivoView> createState() => _HistoricoDispositivoViewState();
}

class _HistoricoDispositivoViewState extends State<HistoricoDispositivoView> {
  final TextEditingController _buscaCtrl = TextEditingController();
  String _busca = '';
  String _filtroPeriodo = 'todos'; // todos | hoje | semana | mes
  String _filtroStatus = 'todos'; // todos | ok | pendente | erro
  final Set<String> _expandidos = {};
  bool _ocultarBannerProtecao = false;
  String? _processandoExclusaoId;
  final HistoricoHidratacaoService _hidratacaoService = HistoricoHidratacaoService();
  DateTime? _dataEspecificaIfs;
  bool _hidratandoIfs = false;
  String? _statusHidratacaoIfs;
  String? _erroHidratacaoIfs;

  bool get _suportaHistoricoIfs => widget.modulo == 'os_movel' || widget.modulo == 'medidas_rds';

  @override
  void initState() {
    super.initState();
    if (_suportaHistoricoIfs) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(_hidratarInicialSeNecessario());
      });
    }
  }

  Future<void> _hidratarInicialSeNecessario() async {
    final meta = await _hidratacaoService.lerMetaCache();
    if (mounted && meta != null) {
      final hh = meta.atualizadoEm.hour.toString().padLeft(2, '0');
      final mi = meta.atualizadoEm.minute.toString().padLeft(2, '0');
      setState(() => _statusHidratacaoIfs = 'Em cache · $hh:$mi');
    }
    if (!IfsClient().temCookies) return;
    final cofre = CofreDispositivoService();
    await cofre.inicializarERestaurar();
    if (cofre.listarHistorico(modulo: widget.modulo).isNotEmpty) return;
    if (!mounted) return;
    setState(() {
      _hidratandoIfs = true;
      _erroHidratacaoIfs = null;
    });
    final res = await _hidratacaoService.hidratarInicialSeVazio(
      modulo: widget.modulo,
      diasPadrao: 15,
    );
    if (!mounted) return;
    if (res != null && res.ok && res.atualizadoEm != null) {
      final hh = res.atualizadoEm!.hour.toString().padLeft(2, '0');
      final mi = res.atualizadoEm!.minute.toString().padLeft(2, '0');
      setState(() {
        _hidratandoIfs = false;
        _statusHidratacaoIfs = res.doCache ? 'Em cache · $hh:$mi' : 'Atualizado do IFS10';
      });
    } else {
      setState(() => _hidratandoIfs = false);
    }
  }

  int _diasParaFiltroAtual() {
    switch (_filtroPeriodo) {
      case 'hoje':
        return 1;
      case 'semana':
        return 7;
      case 'mes':
        return 30;
      case 'quinzena':
      default:
        return 15;
    }
  }

  Future<void> _acionarHidratacaoIfs({
    int? dias,
    DateTime? dataUnica,
    bool forcar = false,
  }) async {
    if (_hidratandoIfs) return;
    if (!IfsClient().temCookies) {
      if (mounted) {
        setState(() => _erroHidratacaoIfs = 'Conecte ao IFS10 para puxar histórico da nuvem.');
      }
      return;
    }
    setState(() {
      _hidratandoIfs = true;
      _erroHidratacaoIfs = null;
    });
    final res = dataUnica != null
        ? await _hidratacaoService.hidratarDiaEspecifico(
            dataUnica,
            forcar: forcar,
            modulo: widget.modulo,
          )
        : await _hidratacaoService.hidratarUltimosDias(
            dias ?? _diasParaFiltroAtual(),
            forcar: forcar,
            modulo: widget.modulo,
          );
    if (!mounted) return;
    String? msgStatus;
    if (res.ok && res.atualizadoEm != null) {
      final hh = res.atualizadoEm!.hour.toString().padLeft(2, '0');
      final mi = res.atualizadoEm!.minute.toString().padLeft(2, '0');
      msgStatus = res.doCache ? 'Em cache · $hh:$mi' : 'Atualizado do IFS10';
    }
    setState(() {
      _hidratandoIfs = false;
      if (msgStatus != null) _statusHidratacaoIfs = msgStatus;
      _erroHidratacaoIfs = res.ok ? null : (res.erro ?? 'Falha ao consultar histórico no IFS10');
    });
  }

  Future<void> _escolherDataHistoricoIfs() async {
    final agora = DateTime.now();
    final escolhida = await showDatePicker(
      context: context,
      initialDate: _dataEspecificaIfs ?? agora,
      firstDate: DateTime(2020),
      lastDate: agora,
      helpText: 'Selecionar dia do histórico IFS10',
    );
    if (escolhida == null || !mounted) return;
    setState(() {
      _dataEspecificaIfs = escolhida;
      _filtroPeriodo = 'data';
    });
    await _acionarHidratacaoIfs(dataUnica: escolhida);
  }

  @override
  void dispose() {
    _buscaCtrl.dispose();
    super.dispose();
  }

  List<EventoHistoricoDispositivo> _filtrar(List<EventoHistoricoDispositivo> lista) {
    final agora = DateTime.now();
    final inicioHoje = DateTime(agora.year, agora.month, agora.day);
    final q = _busca.trim().toLowerCase();

    return lista.where((ev) {
      if (_filtroPeriodo != 'todos') {
        final dt = DateTime.tryParse(ev.em)?.toLocal();
        if (dt != null) {
          if (_filtroPeriodo == 'hoje' && dt.isBefore(inicioHoje)) return false;
          if (_filtroPeriodo == 'semana' &&
              dt.isBefore(inicioHoje.subtract(const Duration(days: 6)))) {
            return false;
          }
          if (_filtroPeriodo == 'quinzena' &&
              dt.isBefore(inicioHoje.subtract(const Duration(days: 14)))) {
            return false;
          }
          if (_filtroPeriodo == 'mes' &&
              dt.isBefore(inicioHoje.subtract(const Duration(days: 29)))) {
            return false;
          }
          if (_filtroPeriodo == 'data' && _dataEspecificaIfs != null) {
            final d = _dataEspecificaIfs!;
            if (dt.year != d.year || dt.month != d.month || dt.day != d.day) return false;
          }
        }
      }
      if (_filtroStatus == 'ok' && ev.status != 'ok') return false;
      if (_filtroStatus == 'pendente' && ev.status != 'pendente' && ev.status != 'parcial') {
        return false;
      }
      if (_filtroStatus == 'erro' && ev.status != 'erro' && ev.status != 'cancelado') {
        return false;
      }
      if (q.isNotEmpty) {
        final blob = [
          ev.titulo,
          ev.subtitulo,
          ev.referencia,
          ev.usuario,
          ev.tipo,
          ev.detalhes.values.map((v) => '$v').join(' '),
        ].join(' ').toLowerCase();
        if (!blob.contains(q)) return false;
      }
      return true;
    }).toList();
  }

  String _fmtCurto(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    return '$dd/$mm $hh:$mi';
  }

  String _fmtCompleto(String iso) {
    final dt = DateTime.tryParse(iso);
    if (dt == null) return iso;
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final hh = dt.hour.toString().padLeft(2, '0');
    final mi = dt.minute.toString().padLeft(2, '0');
    final ss = dt.second.toString().padLeft(2, '0');
    return '$dd/$mm/${dt.year} $hh:$mi:$ss';
  }

  ({Color cor, String label, IconData icone}) _metaStatus(
    EventoHistoricoDispositivo ev,
    FieldOpsColors c,
  ) {
    switch (ev.status) {
      case 'pendente':
        return (cor: c.accent, label: 'Pré-salvo', icone: Icons.schedule_rounded);
      case 'parcial':
        return (cor: c.warning, label: 'Parcial', icone: Icons.timelapse_rounded);
      case 'erro':
        return (cor: c.danger, label: 'Erro', icone: Icons.error_outline_rounded);
      case 'cancelado':
        return (cor: c.danger, label: 'Cancelado', icone: Icons.block_rounded);
      default:
        return (cor: c.success, label: 'Registrado', icone: _iconePorTipo(ev.tipo));
    }
  }

  IconData _iconePorTipo(String tipo) {
    if (tipo.contains('OS_CRIADA')) return Icons.add_task_rounded;
    if (tipo.contains('PONTO')) return Icons.timer_outlined;
    if (tipo.contains('HORARIO')) return Icons.edit_calendar_rounded;
    if (tipo.contains('DIRETRIZ')) return Icons.edit_note_rounded;
    if (tipo.contains('FOTO')) return Icons.photo_camera_outlined;
    if (tipo.contains('CONCLUIDA')) return Icons.task_alt_rounded;
    if (tipo.contains('CANCELADA') || tipo.contains('EXCLUID')) return Icons.delete_sweep_rounded;
    if (tipo.contains('RDS')) return Icons.speed_rounded;
    if (tipo.contains('REPOSICION')) return Icons.open_with_rounded;
    if (tipo.contains('RESTAUR')) return Icons.restore_from_trash_rounded;
    return Icons.location_on_outlined;
  }

  void _toast(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(s, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final cofre = CofreDispositivoService();

    return ValueListenableBuilder<int>(
      valueListenable: cofre.versaoDadosNotifier,
      builder: (context, _, __) {
        final info = cofre.info;
        final todos = cofre.listarHistorico(modulo: widget.modulo);
        final filtrados = _filtrar(todos);

        return ListView(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 40),
          children: [
            if (widget.headerExtra != null) ...[
              widget.headerExtra!,
              const SizedBox(height: 10),
            ],
            if (!widget.mostrarLista) const SizedBox.shrink(),
            if (widget.mostrarLista) ...[
              if (!info.temPermissaoArmazenamento && !_ocultarBannerProtecao)
                Container(
                  margin: const EdgeInsets.only(bottom: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: c.warning.withOpacity(c.isDark ? 0.14 : 0.10),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: c.warning.withOpacity(0.7)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.shield_outlined, color: c.warning, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Proteção pós-desinstalação inativa',
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w800,
                                color: c.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Ative para salvar em Documentos e manter o histórico mesmo se apagar o app.',
                              style: TextStyle(fontSize: 11, color: c.textSecondary),
                            ),
                            const SizedBox(height: 6),
                            InkWell(
                              onTap: () async {
                                final ok = await cofre.solicitarPermissaoProtecao();
                                _toast(ok
                                    ? '✅ Proteção ativada e histórico sincronizado com Documentos!'
                                    : 'Permissão pendente. Ative em Configurações quando desejar.');
                              },
                              child: Text(
                                'Ativar agora →',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: c.accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                        onPressed: () => setState(() => _ocultarBannerProtecao = true),
                      ),
                    ],
                  ),
                ),

              // Cabeçalho de Filtros e Busca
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
                      children: [
                        Icon(Icons.history_rounded, size: 18, color: c.accent),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'HISTÓRICO DO DISPOSITIVO',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.5,
                              color: c.accentSoft,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: c.accent.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(color: c.accent.withOpacity(0.45)),
                          ),
                          child: Text(
                            '${filtrados.length}/${todos.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: c.accent,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 9),
                    TextField(
                      controller: _buscaCtrl,
                      style: TextStyle(fontSize: 13, color: c.textPrimary),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'Buscar por OS, estação, placa, usuário ou detalhe...',
                        hintStyle: TextStyle(color: c.textMuted, fontSize: 12),
                        prefixIcon: Icon(Icons.search_rounded, size: 19, color: c.accent),
                        suffixIcon: _busca.isNotEmpty
                            ? IconButton(
                                icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                                onPressed: () {
                                  _buscaCtrl.clear();
                                  setState(() => _busca = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: c.inputBg,
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: c.borderSubtle),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(color: c.accent, width: 1.4),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      ),
                      onChanged: (v) => setState(() => _busca = v),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final p in const [
                            ['todos', 'Todos'],
                            ['hoje', 'Hoje'],
                            ['semana', '7 dias'],
                            ['mes', '30 dias'],
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _chipFiltro(
                                label: p[1],
                                selecionado: _filtroPeriodo == p[0],
                                c: c,
                                cor: c.accent,
                                onTap: () => setState(() => _filtroPeriodo = p[0]),
                              ),
                            ),
                          Container(width: 1, height: 18, color: c.border, margin: const EdgeInsets.symmetric(horizontal: 4)),
                          for (final st in [
                            ['todos', 'Tudo', c.purple],
                            ['ok', 'OK', c.success],
                            ['pendente', 'Pendentes', c.warning],
                            ['erro', 'Erros', c.danger],
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: _chipFiltro(
                                label: st[1] as String,
                                selecionado: _filtroStatus == st[0],
                                c: c,
                                cor: st[2] as Color,
                                onTap: () => setState(() => _filtroStatus = st[0] as String),
                              ),
                            ),
                        ],
                      ),
                    ),
                    if (_suportaHistoricoIfs) ...[
                      const SizedBox(height: 10),
                      Divider(height: 1, color: c.borderSubtle),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Icons.cloud_download_outlined, size: 16, color: c.accent),
                          const SizedBox(width: 6),
                          Text(
                            'Histórico IFS10',
                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                          ),
                          const SizedBox(width: 8),
                          if (_hidratandoIfs)
                            SizedBox(
                              width: 12,
                              height: 12,
                              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                            )
                          else if (_statusHidratacaoIfs != null)
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: c.accent.withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  _statusHidratacaoIfs!,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: c.accent),
                                ),
                              ),
                            ),
                          const Spacer(),
                          InkWell(
                            onTap: _hidratandoIfs
                                ? null
                                : () => _acionarHidratacaoIfs(
                                      dataUnica: _filtroPeriodo == 'data' ? _dataEspecificaIfs : null,
                                      dias: _filtroPeriodo == 'data' ? null : _diasParaFiltroAtual(),
                                      forcar: true,
                                    ),
                            borderRadius: BorderRadius.circular(8),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Icon(Icons.refresh_rounded, size: 18, color: c.accent),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            for (final op in const [
                              ('semana', '7d', 7),
                              ('quinzena', '15d', 15),
                              ('mes', '30d', 30),
                            ])
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: _chipFiltro(
                                  label: op.$2,
                                  selecionado: _filtroPeriodo == op.$1,
                                  c: c,
                                  cor: c.accent,
                                  onTap: () {
                                    setState(() => _filtroPeriodo = op.$1);
                                    _acionarHidratacaoIfs(dias: op.$3);
                                  },
                                ),
                              ),
                            _chipFiltro(
                              label: _dataEspecificaIfs != null && _filtroPeriodo == 'data'
                                  ? '📅 ${_dataEspecificaIfs!.day.toString().padLeft(2, '0')}/${_dataEspecificaIfs!.month.toString().padLeft(2, '0')}'
                                  : '📅 Data',
                              selecionado: _filtroPeriodo == 'data',
                              c: c,
                              cor: c.accent,
                              onTap: _escolherDataHistoricoIfs,
                            ),
                          ],
                        ),
                      ),
                      if (_erroHidratacaoIfs != null) ...[
                        const SizedBox(height: 5),
                        Text(
                          _erroHidratacaoIfs!,
                          style: TextStyle(fontSize: 11, color: c.warning, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              if (filtrados.isEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 30, horizontal: 20),
                  decoration: BoxDecoration(
                    color: c.surfaceAlt,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: c.border),
                  ),
                  child: Column(
                    children: [
                      Icon(Icons.history_toggle_off_rounded, size: 42, color: c.accent.withOpacity(0.6)),
                      const SizedBox(height: 10),
                      Text(
                        todos.isEmpty
                            ? 'Nenhum registro ainda neste módulo'
                            : 'Nenhum registro encontrado no filtro atual',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14, color: c.textPrimary),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Todas as ações realizadas neste aparelho ficam salvas aqui com autoria e detalhes completos.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                    ],
                  ),
                )
              else
                for (final ev in filtrados) _buildCardEvento(ev, c),
            ],
          ],
        );
      },
    );
  }

  Widget _chipFiltro({
    required String label,
    required bool selecionado,
    required FieldOpsColors c,
    required Color cor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: () {
        HapticFeedback.selectionClick();
        onTap();
      },
      borderRadius: BorderRadius.circular(99),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: selecionado ? cor.withOpacity(c.isDark ? 0.25 : 0.14) : c.inputBg,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(color: selecionado ? cor : c.borderSubtle),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: selecionado ? FontWeight.w800 : FontWeight.w600,
            color: selecionado ? (c.isDark ? Colors.white : cor) : c.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildCardEvento(EventoHistoricoDispositivo ev, FieldOpsColors c) {
    final expandido = _expandidos.contains(ev.id);
    final meta = _metaStatus(ev, c);
    final d = ev.detalhes;
    final podeExcluir = widget.onExcluirEvento != null &&
        ev.modulo == 'placas' &&
        ev.status != 'cancelado' &&
        d['excluidoNoIfs'] != true &&
        (d['woNo'] != null || (d['tag'] ?? '').toString().isNotEmpty) &&
        ev.tipo != 'PLACA_EXCLUIDA' &&
        ev.tipo != 'PLACA_LIXEIRA';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: expandido ? meta.cor.withOpacity(0.7) : c.border),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: meta.cor, width: 4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cabeçalho sempre compacto (minimizado por padrão)
            InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                setState(() {
                  if (expandido) {
                    _expandidos.remove(ev.id);
                  } else {
                    _expandidos.add(ev.id);
                  }
                });
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: meta.cor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      alignment: Alignment.center,
                      child: Icon(meta.icone, size: 17, color: meta.cor),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            ev.titulo,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: c.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Text(
                                _fmtCurto(ev.em),
                                style: TextStyle(fontSize: 11, color: c.textMuted, fontWeight: FontWeight.w600),
                              ),
                              if (ev.referencia.isNotEmpty) ...[
                                Text(' · ', style: TextStyle(fontSize: 11, color: c.textMuted)),
                                Flexible(
                                  child: Text(
                                    ev.referencia,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: c.accentSoft,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                              const SizedBox(width: 6),
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: c.chipBg,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '👤 ${ev.usuario}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: c.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: meta.cor.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: meta.cor.withOpacity(0.6)),
                      ),
                      child: Text(
                        meta.label,
                        style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: meta.cor),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      expandido ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                      color: c.textMuted,
                      size: 20,
                    ),
                  ],
                ),
              ),
            ),

            // Corpo expandido sob demanda
            if (expandido)
              Container(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: c.borderSubtle)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        _pillAudit(Icons.person_outline, 'Feito por: ${ev.usuario}', c),
                        _pillAudit(Icons.smartphone_rounded, ev.dispositivo, c),
                        _pillAudit(Icons.access_time_rounded, _fmtCompleto(ev.em), c),
                      ],
                    ),
                    if (ev.subtitulo.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        ev.subtitulo,
                        style: TextStyle(fontSize: 12, color: c.textSecondary),
                      ),
                    ],
                    if (ev.modulo == 'os_movel') ..._buildDetalhesOs(d, c),
                    if (ev.modulo == 'medidas_rds') ..._buildDetalhesRds(d, c),
                    if (ev.modulo == 'placas') ..._buildDetalhesPlacas(d, c),
                    if (podeExcluir) ...[
                      const SizedBox(height: 10),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: c.danger,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onPressed: _processandoExclusaoId == ev.id
                            ? null
                            : () async {
                                setState(() => _processandoExclusaoId = ev.id);
                                try {
                                  await widget.onExcluirEvento!(ev);
                                } finally {
                                  if (mounted) setState(() => _processandoExclusaoId = null);
                                }
                              },
                        icon: _processandoExclusaoId == ev.id
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.delete_outline_rounded, size: 16),
                        label: Text(
                          d['woNo'] != null ? 'Excluir OS #${d['woNo']} no IFS' : 'Excluir Placa no IFS',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pillAudit(IconData icone, String txt, FieldOpsColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.inputBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 13, color: c.accentSoft),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              txt,
              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: c.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _buildDetalhesOs(Map<String, dynamic> d, FieldOpsColors c) {
    final out = <Widget>[];
    final pts = d['pontos'] is Map ? Map<String, dynamic>.from(d['pontos'] as Map) : const <String, dynamic>{};
    if (pts.isNotEmpty) {
      out.add(const SizedBox(height: 9));
      out.add(
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.inputBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'HORÁRIOS REGISTRADOS',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final e in const [
                    ['saida', 'Saída MSGÁS'],
                    ['chegada', 'Chegada'],
                    ['inicio', 'Diagnóstico'],
                    ['fim', 'Finalização'],
                  ])
                    if ((pts[e[0]] ?? '').toString().trim().isNotEmpty)
                      _kvPill(e[1], pts[e[0]].toString(), c),
                ],
              ),
            ],
          ),
        ),
      );
    }

    if (d['ajusteManual'] == true || (d['pontosEditados'] is List && (d['pontosEditados'] as List).isNotEmpty)) {
      final edits = d['pontosEditados'] is List ? (d['pontosEditados'] as List).join(', ') : 'Horários';
      out.add(const SizedBox(height: 8));
      out.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
          decoration: BoxDecoration(
            color: c.warning.withOpacity(0.14),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: c.warning.withOpacity(0.6)),
          ),
          child: Text(
            '⚠️ Horário ajustado manualmente: $edits',
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.warning),
          ),
        ),
      );
    }

    final d08 = d['dados0800'] is Map ? Map<String, dynamic>.from(d['dados0800'] as Map) : const <String, dynamic>{};
    if (d08.isNotEmpty) {
      final itens = d08.entries.where((e) => e.value.toString().trim().isNotEmpty).toList();
      if (itens.isNotEmpty) {
        out.add(const SizedBox(height: 8));
        out.add(
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [for (final kv in itens) _kvPill(kv.key, '${kv.value}', c)],
          ),
        );
      }
    }

    final desc = (d['descricaoEnviada'] ?? '').toString().trim();
    if (desc.isNotEmpty) {
      out.add(const SizedBox(height: 9));
      out.add(
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.inputBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'DESCRIÇÃO ENVIADA NO IFS',
                    style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
                  ),
                  InkWell(
                    onTap: () {
                      Clipboard.setData(ClipboardData(text: desc));
                      _toast('Descrição copiada!');
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      child: Row(
                        children: [
                          Icon(Icons.copy_rounded, size: 13, color: c.accent),
                          const SizedBox(width: 4),
                          Text('Copiar', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: c.accent)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              SelectableText(
                desc,
                style: TextStyle(fontSize: 11.5, fontFamily: 'monospace', color: c.textSecondary, height: 1.35),
              ),
            ],
          ),
        ),
      );
    } else if ((d['relato'] ?? '').toString().trim().isNotEmpty) {
      out.add(const SizedBox(height: 8));
      out.add(_kvPill('Relato', d['relato'].toString(), c));
    }

    if (d['temFoto'] == true || d['fotoNome'] != null) {
      out.add(const SizedBox(height: 6));
      out.add(_kvPill('Foto', (d['fotoNome'] ?? 'Anexada no envio').toString(), c));
    }

    return out;
  }

  List<Widget> _buildDetalhesRds(Map<String, dynamic> d, FieldOpsColors c) {
    final out = <Widget>[];
    if ((d['dataHoraColetaIso'] ?? '').toString().isNotEmpty) {
      out.add(const SizedBox(height: 8));
      out.add(_kvPill('Coleta marcada para', _fmtCompleto(d['dataHoraColetaIso'].toString()), c));
    }

    final meds = d['medicoes'];
    if (meds is List && meds.isNotEmpty) {
      out.add(const SizedBox(height: 9));
      out.add(
        Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: c.inputBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: c.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'MEDIÇÕES DA ESTAÇÃO',
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: c.accentSoft),
              ),
              const SizedBox(height: 6),
              for (final item in meds.whereType<Map>())
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 3),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${item['codigo'] ?? ''} · ${item['nome'] ?? ''}',
                          style: TextStyle(fontSize: 11.5, color: c.textSecondary, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        item['naoTem'] == true
                            ? 'Não tem'
                            : '${item['valor'] ?? ''} ${(item['unidade'] ?? '') == '*' ? '' : (item['unidade'] ?? '')}'.trim(),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: item['enviado'] == true ? c.success : c.textPrimary,
                        ),
                      ),
                      if (item['enviado'] == true) ...[
                        const SizedBox(width: 4),
                        Icon(Icons.check_circle_rounded, size: 13, color: c.success),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
    }

    final err = (d['erros'] ?? d['aviso'] ?? '').toString().trim();
    if (err.isNotEmpty) {
      out.add(const SizedBox(height: 8));
      out.add(
        Container(
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: c.danger.withOpacity(0.14),
            borderRadius: BorderRadius.circular(9),
            border: Border.all(color: c.danger.withOpacity(0.55)),
          ),
          child: Text(
            'Aviso / Erro: $err',
            style: TextStyle(fontSize: 11.5, color: c.danger, fontWeight: FontWeight.w600),
          ),
        ),
      );
    }
    return out;
  }

  List<Widget> _buildDetalhesPlacas(Map<String, dynamic> d, FieldOpsColors c) {
    final out = <Widget>[];
    final pares = <List<String>>[
      if ((d['tag'] ?? '').toString().isNotEmpty) ['TAG', '${d['tag']}'],
      if ((d['site'] ?? '').toString().isNotEmpty) ['Site', '${d['site']}'],
      if (d['woNo'] != null) ['OS Nº', '#${d['woNo']}'],
      if ((d['servico'] ?? '').toString().isNotEmpty) ['Serviço', '${d['servico']}'],
      if ((d['coord'] ?? '').toString().isNotEmpty) ['Coordenada', '${d['coord']}'],
      if ((d['coordAntiga'] ?? '').toString().isNotEmpty) ['Coord. Anterior', '${d['coordAntiga']}'],
      if (d['deslocamentoM'] != null) ['Deslocamento', '${d['deslocamentoM']} m'],
      if ((d['obs'] ?? '').toString().isNotEmpty) ['Observação', '${d['obs']}'],
      if (d['temFoto'] == true) ['Foto', 'Anexada no envio (não ocupa espaço aqui)'],
    ];
    if (pares.isNotEmpty) {
      out.add(const SizedBox(height: 9));
      out.add(
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [for (final kv in pares) _kvPill(kv[0], kv[1], c)],
        ),
      );
    }
    return out;
  }

  Widget _kvPill(String k, String v, FieldOpsColors c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: c.inputBg,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: c.borderSubtle),
      ),
      child: RichText(
        text: TextSpan(
          style: TextStyle(fontSize: 11.5, color: c.textPrimary),
          children: [
            TextSpan(text: '$k: ', style: TextStyle(color: c.textMuted, fontWeight: FontWeight.w700)),
            TextSpan(text: v, style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700)),
          ],
        ),
      ),
    );
  }
}
