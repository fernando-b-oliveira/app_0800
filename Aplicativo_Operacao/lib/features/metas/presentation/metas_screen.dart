import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_error.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/ui/field_components.dart';
import '../data/metas_service.dart';
import '../domain/metas_regras.dart';
import 'widgets/metas_data_input.dart';
import 'widgets/metas_erros_lista_card.dart';
import 'widgets/metas_graficos_widgets.dart';

/// Módulo **Minhas Metas**: painel visual individual do técnico logado.
/// Exibe exclusivamente os apontamentos do usuário autenticado, com filtros enxutos de Ano e Período.
class MetasScreen extends StatefulWidget {
  final String employeeId;
  final bool modoOffline;
  final MetasService? service;

  const MetasScreen({
    super.key,
    required this.employeeId,
    required this.modoOffline,
    this.service,
  });

  @override
  State<MetasScreen> createState() => _MetasScreenState();
}

class _MetasScreenState extends State<MetasScreen> {
  late final MetasService _service = widget.service ?? MetasService();

  late int _ano = DateTime.now().year;
  String _periodo = 'ANO'; // 'ANO' | 'M<n>' | 'T<1..4>' | 'PERS'
  DateTime? _dataDe;
  DateTime? _dataAte;
  bool _ateHoje = false;
  String _filtroErro = 'todos'; // 'todos' | 'sem_viagem' | 'longo'

  late final TextEditingController _deCtrl = TextEditingController();
  late final TextEditingController _ateCtrl = TextEditingController();

  bool _carregando = false;
  String? _erro;
  ResultadoConsultaMetas? _resultado;

  @override
  void initState() {
    super.initState();
    _sincronizarControllersDatas();
    _inicializar();
  }

  @override
  void dispose() {
    _deCtrl.dispose();
    _ateCtrl.dispose();
    super.dispose();
  }

  Future<void> _inicializar() async {
    await _restaurarPreferenciaFiltro();
    await _carregar();
  }

  String _chavePrefsFiltro(String emp) =>
      'metas_filtro_periodo_v1_${emp.trim().toUpperCase()}';

  DateTime _hojeSemHora() {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  void _sincronizarControllersDatas() {
    final ateEfetivo = _ateHoje ? _hojeSemHora() : _dataAte;
    final iv = intervaloPeriodoMeta(
      ano: _ano,
      periodo: _periodo,
      de: _dataDe,
      ate: ateEfetivo,
    );
    final deTxt = formatarDataPtBr(_periodo == 'PERS' && _dataDe != null ? _dataDe! : iv.de);
    final ateTxt = formatarDataPtBr(
      _periodo == 'PERS' && ateEfetivo != null
          ? ateEfetivo
          : iv.ate.subtract(const Duration(days: 1)),
    );
    if (_deCtrl.text != deTxt) _deCtrl.text = deTxt;
    if (_ateCtrl.text != ateTxt) _ateCtrl.text = ateTxt;
  }

  Future<void> _restaurarPreferenciaFiltro() async {
    final emp = widget.employeeId.trim().toUpperCase();
    if (emp.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_chavePrefsFiltro(emp));
      if (raw == null || raw.isEmpty) return;
      final m = jsonDecode(raw);
      if (m is! Map) return;
      final anoSalvo = int.tryParse('${m['ano'] ?? ''}') ?? _ano;
      final perSalvo = (m['periodo'] ?? 'ANO').toString();
      final deSalvo = DateTime.tryParse('${m['deIso'] ?? ''}');
      final ateSalvo = DateTime.tryParse('${m['ateIso'] ?? ''}');
      final ateHojeSalvo = m['ateHoje'] == true;
      if (!mounted) return;
      setState(() {
        _ano = anoSalvo;
        _periodo = perSalvo;
        _dataDe = deSalvo;
        _ateHoje = ateHojeSalvo;
        _dataAte = ateHojeSalvo ? _hojeSemHora() : ateSalvo;
        _sincronizarControllersDatas();
      });
    } on Object catch (e) {
      AppLogger.i.warn('MetasScreen', 'Falha ao restaurar filtro de metas', erro: e);
    }
  }

  Future<void> _salvarPreferenciaFiltro() async {
    final emp = widget.employeeId.trim().toUpperCase();
    if (emp.isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _chavePrefsFiltro(emp),
        jsonEncode({
          'ano': _ano,
          'periodo': _periodo,
          'deIso': _dataDe?.toIso8601String(),
          'ateIso': _dataAte?.toIso8601String(),
          'ateHoje': _ateHoje,
        }),
      );
    } on Object catch (e) {
      AppLogger.i.warn('MetasScreen', 'Falha ao salvar filtro de metas', erro: e);
    }
  }

  @override
  void didUpdateWidget(covariant MetasScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.employeeId.trim().toUpperCase() !=
        widget.employeeId.trim().toUpperCase()) {
      _resultado = null;
      _inicializar();
    }
  }

  Future<void> _carregar({bool forcarRede = false}) async {
    final emp = widget.employeeId.trim().toUpperCase();
    if (emp.isEmpty) {
      setState(() {
        _erro = 'Faça login no IFS10 para consultar suas metas individuais.';
      });
      return;
    }

    setState(() {
      _carregando = true;
      _erro = null;
    });

    try {
      // Se não forçou rede, tenta mostrar cache imediatamente e depois atualiza online se possível
      if (!forcarRede) {
        final cache = await _service.lerCache(employeeId: emp, ano: _ano);
        if (cache != null && mounted) {
          setState(() => _resultado = cache);
        }
      }
      if (widget.modoOffline) {
        if (_resultado == null) {
          final cache = await _service.lerCache(employeeId: emp, ano: _ano);
          if (mounted) {
            setState(() {
              _resultado = cache;
              if (cache == null) {
                _erro = 'Sem cache offline de $_ano para $emp. Conecte-se para atualizar.';
              }
            });
          }
        }
        return;
      }

      final res = await _service.carregarMetas(
        employeeId: emp,
        ano: _ano,
        forcarRede: true,
      );
      if (!mounted) return;
      setState(() {
        _resultado = res;
        _erro = null;
      });
    } on IfsError catch (e) {
      if (!mounted) return;
      setState(() {
        if (_resultado == null) {
          _erro = e.message;
        }
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        if (_resultado == null) {
          _erro = '$e';
        }
      });
    } finally {
      if (mounted) setState(() => _carregando = false);
    }
  }

  Future<void> _escolherData({required bool inicial, required IntervaloPeriodoMeta intervaloAtual}) async {
    final atualDe = _dataDe ?? intervaloAtual.de;
    final atualAte = _ateHoje ? _hojeSemHora() : (_dataAte ?? intervaloAtual.ate.subtract(const Duration(days: 1)));
    final initial = inicial ? atualDe : atualAte;
    final escolhida = await showDatePicker(
      context: context,
      initialDate: initial.year == _ano ? initial : DateTime(_ano, 1, 1),
      firstDate: DateTime(_ano, 1, 1),
      lastDate: DateTime(_ano, 12, 31),
      initialEntryMode: DatePickerEntryMode.calendarOnly,
      helpText: inicial ? 'Data inicial (De)' : 'Data final (Até)',
      cancelText: 'Cancelar',
      confirmText: 'Confirmar',
    );
    if (escolhida == null || !mounted) return;
    setState(() {
      if (inicial) {
        _dataDe = escolhida;
        _dataAte ??= atualAte;
      } else {
        _dataAte = escolhida;
        _dataDe ??= atualDe;
        _ateHoje = false;
      }
      _periodo = 'PERS';
      _sincronizarControllersDatas();
    });
    unawaited(_salvarPreferenciaFiltro());
  }

  void _aplicarDesdeAbril() {
    final hoje = _hojeSemHora();
    setState(() {
      _ano = hoje.year;
      _dataDe = DateTime(_ano, 4, 1);
      _dataAte = hoje;
      _ateHoje = true;
      _periodo = 'PERS';
      _sincronizarControllersDatas();
    });
    unawaited(_salvarPreferenciaFiltro());
  }

  void _alternarAteHoje() {
    final hoje = _hojeSemHora();
    setState(() {
      _ateHoje = !_ateHoje;
      if (_ateHoje) {
        _ano = hoje.year;
        _dataDe ??= DateTime(_ano, 1, 1);
        _dataAte = hoje;
        _periodo = 'PERS';
      }
      _sincronizarControllersDatas();
    });
    unawaited(_salvarPreferenciaFiltro());
  }

  String _fmtDataHora(DateTime dt) {
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$d/$m às $h:$min';
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final emp = widget.employeeId.trim().toUpperCase();
    final anoAtual = DateTime.now().year;
    final anosDisponiveis = [anoAtual, anoAtual - 1, anoAtual - 2];

    final ateEfetivo = _ateHoje ? _hojeSemHora() : _dataAte;
    final intervalo = intervaloPeriodoMeta(
      ano: _ano,
      periodo: _periodo,
      de: _dataDe,
      ate: ateEfetivo,
    );

    final todosAno = _resultado?.apontamentos ?? const <ApontamentoMeta>[];
    final doPeriodo = todosAno
        .where((a) => !a.inicio.isBefore(intervalo.de) && a.inicio.isBefore(intervalo.ate))
        .toList();
    final indicadores = calcularIndicadoresMeta(doPeriodo);
    final resumoMeses = resumoPorMesMeta(todosAno, _ano);

    final errosPeriodo = doPeriodo.where((a) => !a.valido).where((a) {
      if (_filtroErro == 'sem_viagem') return a.semViagem;
      if (_filtroErro == 'longo') return a.foraDoTempo;
      return true;
    }).toList()
      ..sort((a, b) => b.inicio.compareTo(a.inicio));

    final mesAtualSel = _periodo.startsWith('M') ? int.tryParse(_periodo.substring(1)) : null;

    return RefreshIndicator(
      color: c.accent,
      onRefresh: () => _carregar(forcarRede: true),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 28),
        children: [
          // Cabeçalho compacto: Técnico + Ano + Atualizar
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.borderSubtle),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.person_pin_rounded, size: 18, color: c.accent),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            emp.isNotEmpty ? 'Minhas Metas · $emp' : 'Minhas Metas',
                            style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                          ),
                          if (_resultado != null)
                            Text(
                              '${_resultado!.veioDeCache ? 'Em cache' : 'Atualizado IFS'} · ${_fmtDataHora(_resultado!.atualizadoEm)}',
                              style: TextStyle(fontSize: 10.5, color: c.textMuted),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: c.inputBg,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: c.borderSubtle),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: anosDisponiveis.contains(_ano) ? _ano : anosDisponiveis.first,
                          dropdownColor: c.surface,
                          isDense: true,
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                          items: [
                            for (final a in anosDisponiveis)
                              DropdownMenuItem(value: a, child: Text('$a')),
                          ],
                          onChanged: (v) {
                            if (v == null || v == _ano) return;
                            setState(() {
                              _ano = v;
                              _periodo = 'ANO';
                              _dataDe = null;
                              _dataAte = null;
                              _ateHoje = false;
                              _sincronizarControllersDatas();
                            });
                            unawaited(_salvarPreferenciaFiltro());
                            _carregar();
                          },
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      tooltip: 'Atualizar do IFS',
                      onPressed: _carregando ? null : () => _carregar(forcarRede: true),
                      icon: _carregando
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: c.accent),
                            )
                          : Icon(Icons.refresh_rounded, color: c.accent),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _chipPeriodo('ANO', 'Ano $_ano', c),
                      const SizedBox(width: 6),
                      ChoiceChip(
                        label: Text(
                          'Desde 01/04',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _periodo == 'PERS' &&
                                    _dataDe?.month == 4 &&
                                    _dataDe?.day == 1
                                ? Colors.white
                                : c.textPrimary,
                          ),
                        ),
                        selected: _periodo == 'PERS' &&
                            _dataDe?.month == 4 &&
                            _dataDe?.day == 1,
                        selectedColor: c.accent,
                        backgroundColor: c.inputBg,
                        onSelected: (_) => _aplicarDesdeAbril(),
                      ),
                      const SizedBox(width: 6),
                      FilterChip(
                        label: Text(
                          'Até hoje',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: _ateHoje ? Colors.white : c.textPrimary,
                          ),
                        ),
                        selected: _ateHoje,
                        selectedColor: c.accent,
                        backgroundColor: c.inputBg,
                        onSelected: (_) => _alternarAteHoje(),
                      ),
                      const SizedBox(width: 6),
                      _chipPeriodo('M${DateTime.now().month}', 'Mês atual', c),
                      const SizedBox(width: 6),
                      _chipPeriodo('T1', '1º Tri', c),
                      const SizedBox(width: 6),
                      _chipPeriodo('T2', '2º Tri', c),
                      const SizedBox(width: 6),
                      _chipPeriodo('T3', '3º Tri', c),
                      const SizedBox(width: 6),
                      _chipPeriodo('T4', '4º Tri', c),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: CampoDataMetaInput(
                        rotulo: 'DE',
                        controller: _deCtrl,
                        destaqueAtivo: _periodo == 'PERS',
                        onDataDigitada: (dt) {
                          setState(() {
                            _ano = dt.year;
                            _dataDe = dt;
                            _dataAte ??= _ateHoje ? _hojeSemHora() : intervalo.ate.subtract(const Duration(days: 1));
                            _periodo = 'PERS';
                          });
                          unawaited(_salvarPreferenciaFiltro());
                        },
                        onAbrirCalendario: () => _escolherData(inicial: true, intervaloAtual: intervalo),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: CampoDataMetaInput(
                        rotulo: 'ATÉ',
                        controller: _ateCtrl,
                        destaqueAtivo: _periodo == 'PERS',
                        somentehHoje: _ateHoje,
                        onDataDigitada: (dt) {
                          setState(() {
                            _ano = dt.year;
                            _dataAte = dt;
                            _dataDe ??= intervalo.de;
                            _ateHoje = false;
                            _periodo = 'PERS';
                          });
                          unawaited(_salvarPreferenciaFiltro());
                        },
                        onAbrirCalendario: () => _escolherData(inicial: false, intervaloAtual: intervalo),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          if (_erro != null) ...[
            const SizedBox(height: 12),
            FieldSectionCard(
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, color: c.warning),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(_erro!, style: TextStyle(fontSize: 12.5, color: c.textPrimary)),
                  ),
                ],
              ),
            ),
          ] else if (_resultado == null && _carregando) ...[
            const SizedBox(height: 40),
            Center(
              child: Column(
                children: [
                  CircularProgressIndicator(color: c.accent),
                  const SizedBox(height: 12),
                  Text('Consultando seus apontamentos no IFS10...', style: TextStyle(color: c.textSecondary)),
                ],
              ),
            ),
          ] else ...[
            const SizedBox(height: 10),
            MetaHeroGaugeCard(
              indicadores: indicadores,
              periodoRotulo: intervalo.rotulo,
              employeeId: emp,
            ),
            const SizedBox(height: 10),
            MetaKpiGrid(
              indicadores: indicadores,
              resumoMeses: resumoMeses,
            ),
            const SizedBox(height: 10),
            MetaDiagnosticoAneisRow(indicadores: indicadores),
            const SizedBox(height: 10),
            MetaGraficoMensalCard(
              ano: _ano,
              resumoMeses: resumoMeses,
              mesSelecionado: mesAtualSel,
              onSelecionarMes: (m) {
                setState(() {
                  _periodo = m == null ? 'ANO' : 'M$m';
                });
              },
            ),
            const SizedBox(height: 10),
            MetasErrosListaCard(
              erros: errosPeriodo,
              filtroErro: _filtroErro,
              onSelecionarFiltroErro: (id) => setState(() => _filtroErro = id),
            ),
          ],
        ],
      ),
    );
  }

  Widget _chipPeriodo(String id, String label, FieldOpsColors c) {
    final ativo = _periodo == id;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: ativo ? Colors.white : c.textPrimary,
        ),
      ),
      selected: ativo,
      selectedColor: c.accent,
      backgroundColor: c.inputBg,
      onSelected: (_) {
        setState(() {
          _periodo = id;
          _ateHoje = false;
          _sincronizarControllersDatas();
        });
        unawaited(_salvarPreferenciaFiltro());
      },
    );
  }
}
