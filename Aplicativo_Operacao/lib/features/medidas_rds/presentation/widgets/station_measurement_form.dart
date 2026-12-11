import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/estacoes_primordiais.dart';
import '../../domain/validacao_rds.dart';

/// Formulário unificado de medições RDS/SPC/ODO na ordem física oficial de campo:
/// - Parâmetros principais (com `SIOP` sempre em destaque acima, fora da aba do CV);
/// - Parâmetros do Corretor de Vazão (CV) isolados em seção expansível dedicada,
///   na sequência fixa `Volume Corrigido -> Volume Não Corrigido -> Pressão CV -> Temperatura CV -> Bateria`.
class StationMeasurementForm extends StatefulWidget {
  final List<ParametroRds> parametros;
  final Map<String, ValorParametroRds> valores;
  final TextEditingController Function(ParametroRds param, String valorInicial) controllerBuilder;
  final void Function(ParametroRds param, String valor, bool naoTem) onAlterarValor;
  final void Function(ParametroRds param, String meterId)? onAlterarMeterId;
  final Set<String> chavesJaEnviadas;
  final bool preservarOrdemRecebida;
  final String? estacaoId;
  final bool cvAbertoInicial;
  final ValueChanged<bool>? onCvAbertoChanged;
  final bool compact;
  final String? mensagemVazio;

  const StationMeasurementForm({
    super.key,
    required this.parametros,
    required this.valores,
    required this.controllerBuilder,
    required this.onAlterarValor,
    this.onAlterarMeterId,
    this.chavesJaEnviadas = const {},
    this.preservarOrdemRecebida = false,
    this.estacaoId,
    this.cvAbertoInicial = false,
    this.onCvAbertoChanged,
    this.compact = false,
    this.mensagemVazio,
  });

  @override
  State<StationMeasurementForm> createState() => _StationMeasurementFormState();
}

class _StationMeasurementFormState extends State<StationMeasurementForm> {
  late bool _cvAberto;

  @override
  void initState() {
    super.initState();
    _cvAberto = widget.cvAbertoInicial;
  }

  @override
  void didUpdateWidget(covariant StationMeasurementForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.cvAbertoInicial != widget.cvAbertoInicial) {
      _cvAberto = widget.cvAbertoInicial;
    }
  }

  String? _fmtDataCurtaIfs(String? iso) {
    if (iso == null || iso.trim().isEmpty) return null;
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(iso.trim());
    if (m != null) return '${m.group(3)}/${m.group(2)}';
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    if (widget.parametros.isEmpty) {
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
        decoration: BoxDecoration(
          color: c.surfaceAlt,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: c.borderSubtle),
        ),
        child: Row(
          children: [
            Icon(Icons.info_outline_rounded, size: 16, color: c.textMuted),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                widget.mensagemVazio ??
                    'Nenhum parâmetro de medição configurado no IFS10 para este objeto. Use Etapas, Falhas ou Fotos abaixo.',
                style: TextStyle(fontSize: 11.5, color: c.textSecondary, height: 1.3),
              ),
            ),
          ],
        ),
      );
    }
    final org = organizarParametrosEstacaoRds(
      widget.parametros,
      preservarOrdemRecebida: widget.preservarOrdemRecebida,
      estacaoId: widget.estacaoId,
    );
    var cvPreenchidos = 0;
    for (final p in org.corretorVazao) {
      final v = widget.valores[p.chaveParametro];
      final temTxt = (v?.valor ?? '').trim().isNotEmpty;
      if (v?.naoTem == true || temTxt) cvPreenchidos++;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in org.principais)
          _buildParametroCard(
            p: p,
            c: c,
            temDuplicataCodigo:
                widget.parametros.where((x) => x.codigo.toUpperCase() == p.codigo.toUpperCase()).length > 1,
          ),
        if (org.corretorVazao.isNotEmpty) ...[
          const SizedBox(height: 4),
          Container(
            margin: EdgeInsets.only(bottom: widget.compact ? 8 : 10),
            decoration: BoxDecoration(
              color: widget.compact ? c.inputBg : c.surface,
              borderRadius: BorderRadius.circular(widget.compact ? 12 : 14),
              border: Border.all(
                color: _cvAberto ? c.accent : c.accent.withOpacity(0.5),
                width: _cvAberto ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(widget.compact ? 12 : 14),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _cvAberto = !_cvAberto);
                    widget.onCvAbertoChanged?.call(_cvAberto);
                  },
                  child: Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: widget.compact ? 11 : 13,
                      vertical: widget.compact ? 11 : 12,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: c.accent.withOpacity(0.16),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(Icons.speed_rounded, size: 17, color: c.accent),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Corretor de Vazão (CV)',
                                style: TextStyle(
                                  fontSize: widget.compact ? 12.5 : 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.textPrimary,
                                ),
                              ),
                              Text(
                                'Volume Corrigido → Não Corrigido → Pressão → Temp. → Bateria',
                                style: TextStyle(fontSize: 10.5, color: c.textMuted),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: cvPreenchidos == org.corretorVazao.length
                                ? c.success.withOpacity(0.18)
                                : c.chipBg,
                            borderRadius: BorderRadius.circular(99),
                          ),
                          child: Text(
                            '$cvPreenchidos/${org.corretorVazao.length}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: cvPreenchidos == org.corretorVazao.length ? c.success : c.accentSoft,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(
                          _cvAberto ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                          color: c.accentSoft,
                        ),
                      ],
                    ),
                  ),
                ),
                if (_cvAberto)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(9, 0, 9, 8),
                    child: Column(
                      children: [
                        for (final p in org.corretorVazao)
                          _buildParametroCard(
                            p: p,
                            c: c,
                            temDuplicataCodigo: widget.parametros
                                    .where((x) => x.codigo.toUpperCase() == p.codigo.toUpperCase())
                                    .length >
                                1,
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildParametroCard({
    required ParametroRds p,
    required FieldOpsColors c,
    bool temDuplicataCodigo = false,
  }) {
    final chave = p.chaveParametro;
    final atual = widget.valores[chave] ?? ValorParametroRds(codigo: p.codigo);
    final desabilitado = atual.naoTem;
    final ctrl = widget.controllerBuilder(p, atual.valor);
    final textoAtual = (ctrl.text.trim().isNotEmpty ? ctrl.text : atual.valor).trim();
    final temValor = !desabilitado && textoAtual.isNotEmpty;

    final corBordaEsquerda = desabilitado
        ? c.warning
        : (temValor ? c.success : c.border);

    void setNaoTem(bool marcar) {
      HapticFeedback.selectionClick();
      if (marcar) ctrl.clear();
      widget.onAlterarValor(p, marcar ? '' : atual.valor, marcar);
    }

    void setValor(String v) {
      HapticFeedback.selectionClick();
      if (ctrl.text != v) ctrl.text = v;
      widget.onAlterarValor(p, v, false);
    }

    final dtCurta = _fmtDataCurtaIfs(p.ultimaData);
    final jaEnviado = widget.chavesJaEnviadas.contains(chave) ||
        widget.chavesJaEnviadas.contains(chave.toUpperCase());
    final aceitaNegativo = ehParametroAceitaNegativo(p);
    final alertaSanidade = (!desabilitado && textoAtual.isNotEmpty)
        ? avaliarSanidadeMedidaRds(p, textoAtual)
        : null;
    final precisaMeterManual = p.meterIdRequired && (p.meterId ?? '').trim().isEmpty;

    return Container(
      margin: EdgeInsets.only(bottom: widget.compact ? 7 : 9),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: desabilitado ? c.surfaceAlt : c.surface,
        borderRadius: BorderRadius.circular(widget.compact ? 11 : 14),
        border: Border.all(
          color: desabilitado
              ? c.warning.withOpacity(0.45)
              : (temValor ? c.success.withOpacity(0.55) : c.border),
        ),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: Border(left: BorderSide(color: corBordaEsquerda, width: 4)),
        ),
        padding: EdgeInsets.all(widget.compact ? 9.5 : 11.5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.nome,
                        style: TextStyle(
                          fontSize: widget.compact ? 12.5 : 13.5,
                          fontWeight: FontWeight.w800,
                          color: desabilitado ? c.textMuted : c.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Wrap(
                        spacing: 6,
                        runSpacing: 2,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: c.chipBg,
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              p.codigo,
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: c.accentSoft,
                              ),
                            ),
                          ),
                          if (p.unidade != '*')
                            Text(
                              p.unidade,
                              style: TextStyle(fontSize: 10.5, color: c.textMuted, fontWeight: FontWeight.w600),
                            ),
                          if (p.testPointPadrao != 'RDS_PRES' || temDuplicataCodigo)
                            Text(
                              '· ${p.testPointPadrao}',
                              style: TextStyle(fontSize: 9.5, color: c.textMuted, fontWeight: FontWeight.w700),
                            ),
                          if ((p.ultimaLeitura ?? '').trim().isNotEmpty)
                            Text(
                              '· Últ: ${p.ultimaLeitura}${dtCurta != null ? ' ($dtCurta)' : ''}',
                              style: TextStyle(fontSize: 10.5, color: c.accentSoft, fontWeight: FontWeight.w700),
                            ),
                          if (jaEnviado)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                              decoration: BoxDecoration(
                                color: c.success.withOpacity(0.18),
                                borderRadius: BorderRadius.circular(5),
                                border: Border.all(color: c.success.withOpacity(0.6)),
                              ),
                              child: Text(
                                'Já enviado',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: c.success,
                                ),
                              ),
                            ),
                          if ((p.meterId ?? '').trim().isNotEmpty)
                            Text(
                              '· Medidor: ${p.meterId}',
                              style: TextStyle(fontSize: 9.5, color: c.textMuted, fontWeight: FontWeight.w700),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => setNaoTem(!desabilitado),
                  borderRadius: BorderRadius.circular(8),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 22,
                          height: 22,
                          child: Checkbox(
                            value: desabilitado,
                            activeColor: c.warning,
                            onChanged: (v) => setNaoTem(v == true),
                          ),
                        ),
                        const SizedBox(width: 2),
                        Text(
                          'Não tem',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: desabilitado ? c.warning : c.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (desabilitado)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Text(
                  'Marcado como "Não tem" — não será lançado no IFS.',
                  style: TextStyle(fontSize: 11.5, color: c.warning, fontWeight: FontWeight.w600),
                ),
              )
            else if (p.tipo == TipoCampoRds.valvula)
              Row(
                children: [
                  _btnOpcao(
                    'Aberta (1)',
                    Icons.lock_open_rounded,
                    c.success,
                    atual.valor == '1',
                    () => setValor(atual.valor == '1' ? '' : '1'),
                    c,
                  ),
                  const SizedBox(width: 8),
                  _btnOpcao(
                    'Fechada (0)',
                    Icons.lock_outline_rounded,
                    c.danger,
                    atual.valor == '0',
                    () => setValor(atual.valor == '0' ? '' : '0'),
                    c,
                  ),
                ],
              )
            else if (p.tipo == TipoCampoRds.binario)
              () {
                final ehPergunta = p.nome.trim().endsWith('?');
                final nLow = p.nome.toLowerCase();
                final simIndicaProblema = ehPergunta &&
                    (nLow.contains('barro') ||
                        nLow.contains('inund') ||
                        nLow.contains('encobert') ||
                        nLow.contains('recapead') ||
                        nLow.contains('problem') ||
                        nLow.contains('vazament') ||
                        nLow.contains('constatado'));
                final corSim = simIndicaProblema ? c.warning : c.success;
                final corNao = simIndicaProblema ? c.success : c.danger;
                final lblSim = ehPergunta ? 'Sim (1)' : 'Sim / OK (1)';
                return Row(
                  children: [
                    _btnOpcao(
                      lblSim,
                      simIndicaProblema
                          ? Icons.warning_amber_rounded
                          : Icons.check_circle_outline_rounded,
                      corSim,
                      atual.valor == '1',
                      () => setValor(atual.valor == '1' ? '' : '1'),
                      c,
                    ),
                    const SizedBox(width: 8),
                    _btnOpcao(
                      'Não (0)',
                      simIndicaProblema ? Icons.check_circle_outline_rounded : Icons.cancel_outlined,
                      corNao,
                      atual.valor == '0',
                      () => setValor(atual.valor == '0' ? '' : '0'),
                      c,
                    ),
                  ],
                );
              }()
            else if (p.tipo == TipoCampoRds.odor)
              Row(
                children: [
                  _btnOpcao(
                    'Fraco (0)',
                    Icons.circle_outlined,
                    c.accent,
                    atual.valor == '0',
                    () => setValor(atual.valor == '0' ? '' : '0'),
                    c,
                  ),
                  const SizedBox(width: 6),
                  _btnOpcao(
                    'Mod (1)',
                    Icons.adjust_rounded,
                    c.warning,
                    atual.valor == '1',
                    () => setValor(atual.valor == '1' ? '' : '1'),
                    c,
                  ),
                  const SizedBox(width: 6),
                  _btnOpcao(
                    'Forte (2)',
                    Icons.warning_amber_rounded,
                    c.danger,
                    atual.valor == '2',
                    () => setValor(atual.valor == '2' ? '' : '2'),
                    c,
                  ),
                ],
              )
            else ...[
              TextField(
                controller: ctrl,
                textInputAction: TextInputAction.next,
                keyboardType: TextInputType.numberWithOptions(decimal: true, signed: aceitaNegativo),
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
                decoration: InputDecoration(
                  isDense: widget.compact,
                  hintText: aceitaNegativo ? 'Ex: -1250,5' : 'Digite a leitura...',
                  hintStyle: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w400, color: c.textMuted),
                  suffixText: p.unidade != '*' ? p.unidade : null,
                  suffixStyle: TextStyle(color: c.accentSoft, fontWeight: FontWeight.w700),
                  suffixIcon: textoAtual.isNotEmpty
                      ? IconButton(
                          tooltip: 'Limpar leitura',
                          icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                          onPressed: () {
                            ctrl.clear();
                            widget.onAlterarValor(p, '', false);
                          },
                        )
                      : null,
                  filled: true,
                  fillColor: c.inputBg,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(color: alertaSanidade != null ? c.warning : c.border, width: 1.2),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(11),
                    borderSide: BorderSide(color: c.accent, width: 1.8),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onChanged: (v) => widget.onAlterarValor(p, v, false),
              ),
              if (alertaSanidade != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: c.warning.withOpacity(0.14),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.warning.withOpacity(0.65)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, size: 15, color: c.warning),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          alertaSanidade.mensagem,
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: c.warning),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
            if (!desabilitado && precisaMeterManual && widget.onAlterarMeterId != null) ...[
              const SizedBox(height: 8),
              TextFormField(
                initialValue: atual.meterIdOverride ?? '',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                decoration: InputDecoration(
                  isDense: true,
                  labelText: 'ID do Medidor (obrigatório no IFS)',
                  hintText: 'Informe o MeterId',
                  labelStyle: TextStyle(fontSize: 11.5, color: c.accentSoft),
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
                onChanged: (m) => widget.onAlterarMeterId!(p, m),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _btnOpcao(
    String label,
    IconData icone,
    Color corAtiva,
    bool selecionado,
    VoidCallback onTap,
    FieldOpsColors c,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(11),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: selecionado ? corAtiva.withOpacity(c.isDark ? 0.26 : 0.14) : c.inputBg,
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selecionado ? corAtiva : c.border,
              width: selecionado ? 1.5 : 1,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icone, size: 15, color: selecionado ? corAtiva : c.textMuted),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: selecionado ? FontWeight.w800 : FontWeight.w600,
                    color: selecionado ? (c.isDark ? Colors.white : corAtiva) : c.textSecondary,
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
