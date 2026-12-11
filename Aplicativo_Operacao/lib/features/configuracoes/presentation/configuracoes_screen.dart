import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/focus/modo_foco_overlay.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/network/ifs_client.dart';
import '../../../core/platform/energia_notificacao_service.dart';
import '../../../core/security/app_lock_service.dart';
import '../../../core/storage/cofre_dispositivo_service.dart';
import '../../../core/theme/app_theme.dart';

class ConfiguracoesScreen extends StatelessWidget {
  final bool modoOffline;
  final VoidCallback? onAlternarOffline;
  final VoidCallback? onAbrirPortaoOuTrocarConta;
  final String statusSessao;
  final int latenciaMs;

  const ConfiguracoesScreen({
    super.key,
    required this.modoOffline,
    this.onAlternarOffline,
    this.onAbrirPortaoOuTrocarConta,
    this.statusSessao = 'verificando',
    this.latenciaMs = 0,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    return Scaffold(
      backgroundColor: c.bg,
      appBar: AppBar(
        backgroundColor: c.heroGradStart,
        foregroundColor: Colors.white,
        title: const Text(
          'Configurações do Dispositivo',
          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16.5),
        ),
      ),
      body: ConfiguracoesContent(
        modoOffline: modoOffline,
        onAlternarOffline: onAlternarOffline,
        onAbrirPortaoOuTrocarConta: onAbrirPortaoOuTrocarConta == null
            ? null
            : () {
                Navigator.pop(context);
                onAbrirPortaoOuTrocarConta!();
              },
        statusSessao: statusSessao,
        latenciaMs: latenciaMs,
      ),
    );
  }
}

class ConfiguracoesContent extends StatefulWidget {
  final bool modoOffline;
  final VoidCallback? onAlternarOffline;
  final VoidCallback? onAbrirPortaoOuTrocarConta;
  final String statusSessao;
  final int latenciaMs;

  const ConfiguracoesContent({
    super.key,
    required this.modoOffline,
    this.onAlternarOffline,
    this.onAbrirPortaoOuTrocarConta,
    this.statusSessao = 'verificando',
    this.latenciaMs = 0,
  });

  @override
  State<ConfiguracoesContent> createState() => _ConfiguracoesContentState();
}

class _ConfiguracoesContentState extends State<ConfiguracoesContent> with WidgetsBindingObserver {
  final CofreDispositivoService _cofre = CofreDispositivoService();
  final AppLockService _appLock = AppLockService();
  AppLockConfig? _lockCfg;
  bool _bioDisponivel = false;
  StatusEnergiaNotificacao _statusEnergia = const StatusEnergiaNotificacao(
    bateriaSemRestricao: false,
    notificacoesPermitidas: false,
    sdkInt: 0,
  );
  bool _carregandoEnergia = true;
  bool _exportandoExcel = false;
  bool _trocandoIcone = false;
  bool _processandoBackup = false;
  String? _ultimoExcelCaminho;
  int _ultimoExcelLinhas = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_carregarLock());
    unawaited(_carregarStatusEnergia());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_carregarStatusEnergia());
    }
  }

  Future<void> _carregarStatusEnergia() async {
    final st = await EnergiaNotificacaoService().consultarStatus();
    if (mounted) {
      setState(() {
        _statusEnergia = st;
        _carregandoEnergia = false;
      });
    }
  }

  Future<void> _carregarLock() async {
    final cfg = await _appLock.carregar();
    final bio = await _appLock.biometriaDisponivel();
    if (mounted) {
      setState(() {
        _lockCfg = cfg;
        _bioDisponivel = bio;
      });
    }
  }

  Future<void> _abrirConfigAcessoRapido() async {
    final usuario = (IfsClient().usuarioSessao.trim().isNotEmpty
            ? IfsClient().usuarioSessao
            : _cofre.obterUsuarioSessaoAtual())
        .trim()
        .toUpperCase();
    if (usuario.isEmpty) {
      _msg('Faça login no IFS10 primeiro para vincular o acesso rápido ao seu usuário.');
      return;
    }
    final c = FieldOpsColors.of(context);
    final pinCtrl = TextEditingController();
    var usarBio = _lockCfg?.usuario == usuario ? _lockCfg!.biometriaAtiva : _bioDisponivel;
    String? erroPin;

    final salvou = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: c.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
          title: Text(
            'Acesso Rápido · $usuario',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Vinculado somente a 1 usuário por vez. Permite entrar e lançar no app mesmo sem internet.',
                style: TextStyle(fontSize: 11.5, color: c.textMuted),
              ),
              const SizedBox(height: 10),
              if (_bioDisponivel)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  value: usarBio,
                  onChanged: (v) => setDlg(() => usarBio = v),
                  title: Text(
                    'Usar Digital / Senha do celular',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                  ),
                ),
              const SizedBox(height: 6),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  labelText: 'PIN ou senha rápida (qualquer texto, mín. 4)',
                  hintText: _lockCfg?.temPin == true ? 'Deixe vazio para manter atual' : 'Ex.: 1234 ou msg@26',
                  errorText: erroPin,
                  filled: true,
                  fillColor: c.inputBg,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(11)),
                ),
                onChanged: (_) {
                  if (erroPin != null) setDlg(() => erroPin = null);
                },
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
            ElevatedButton(
              onPressed: () async {
                final pinTxt = pinCtrl.text.trim();
                if (pinTxt.isNotEmpty) {
                  final err = AppLockService.validarNovoPin(pinTxt);
                  if (err != null) {
                    setDlg(() => erroPin = err);
                    return;
                  }
                } else if (!usarBio && !(_lockCfg?.usuario == usuario && _lockCfg!.temPin)) {
                  setDlg(() => erroPin = 'Defina um PIN (mín. 4 caracteres) ou ative a digital.');
                  return;
                }
                await _appLock.configurar(
                  usuario: usuario,
                  pinLivre: pinTxt.isEmpty ? null : pinTxt,
                  biometriaAtiva: usarBio && _bioDisponivel,
                );
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Salvar'),
            ),
          ],
        ),
      ),
    );
    pinCtrl.dispose();
    if (salvou == true) {
      await _carregarLock();
      _msg('✅ Acesso rápido configurado para $usuario (funciona offline)!');
    }
  }

  void _msg(String s) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        content: Text(s, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  Future<void> _exportarExcel() async {
    if (_exportandoExcel) return;
    setState(() => _exportandoExcel = true);
    try {
      final res = await _cofre.exportarExcel();
      if (!mounted) return;
      if (res['ok'] == true) {
        final cam = (res['caminho'] ?? '').toString();
        final lin = int.tryParse('${res['totalLinhas'] ?? 0}') ?? 0;
        await HapticFeedback.mediumImpact();
        setState(() {
          _ultimoExcelCaminho = cam;
          _ultimoExcelLinhas = lin;
        });
        _msg('✅ Excel gerado ($lin linhas) em Documents/MSGAS_Servico_Campo/exports!');
      } else {
        _msg('❌ Não foi possível gerar o Excel: ${res['erro'] ?? 'erro desconhecido'}');
      }
    } finally {
      if (mounted) setState(() => _exportandoExcel = false);
    }
  }

  Future<void> _selecionarIcone(IconeAppOption opt) async {
    if (_trocandoIcone) return;
    setState(() => _trocandoIcone = true);
    try {
      await HapticFeedback.selectionClick();
      final ok = await _cofre.trocarIconeApp(opt.id);
      if (!mounted) return;
      if (ok) {
        _msg('✅ Ícone "${opt.titulo}" aplicado! A tela inicial do celular atualiza em 1 a 2 segundos.');
      } else {
        _msg('⚠️ Não foi possível trocar o ícone neste aparelho.');
      }
    } finally {
      if (mounted) setState(() => _trocandoIcone = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);

    return ValueListenableBuilder<PreferenciasApp>(
      valueListenable: _cofre.preferenciasNotifier,
      builder: (context, prefs, _) {
        return ValueListenableBuilder<int>(
          valueListenable: _cofre.versaoDadosNotifier,
          builder: (context, _, __) {
            final info = _cofre.info;
            final kbInt = (info.tamanhoBytesInterno / 1024).toStringAsFixed(1);

            return ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 48),
              children: [
                // 0. ACESSO RÁPIDO (BIOMETRIA / PIN LIVRE OFFLINE — AUTH-01..03)
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.fingerprint_rounded, c.success, 'ACESSO RÁPIDO (DIGITAL / PIN OFFLINE)', c),
                      const SizedBox(height: 8),
                      Text(
                        _lockCfg != null && _lockCfg!.ativo
                            ? 'Ativo exclusivamente para ${_lockCfg!.usuario} · ${_lockCfg!.biometriaAtiva ? 'Digital/Dispositivo' : ''}${_lockCfg!.biometriaAtiva && _lockCfg!.temPin ? ' + ' : ''}${_lockCfg!.temPin ? 'PIN livre' : ''}. Funciona sem internet.'
                            : 'Cadastre sua digital/senha do celular ou um PIN livre (qualquer texto, mín. 4 caracteres) para entrar rápido e trabalhar sem internet. Apenas 1 usuário por vez.',
                        style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: c.success,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                            ),
                            onPressed: _abrirConfigAcessoRapido,
                            icon: const Icon(Icons.lock_open_rounded, size: 17),
                            label: Text(
                              _lockCfg != null && _lockCfg!.ativo ? 'Alterar Digital / PIN' : 'Configurar Digital / PIN',
                              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
                            ),
                          ),
                          if (_lockCfg != null && _lockCfg!.ativo)
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.danger,
                                side: BorderSide(color: c.danger.withOpacity(0.7)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                              ),
                              onPressed: () async {
                                await _appLock.desativar();
                                await _carregarLock();
                                _msg('Acesso rápido removido deste aparelho.');
                              },
                              icon: const Icon(Icons.delete_outline_rounded, size: 17),
                              label: const Text('Desativar', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12.5)),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // 0B. SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(
                        Icons.battery_saver_rounded,
                        c.accent,
                        'SEGUNDO PLANO, BATERIA & NOTIFICAÇÕES',
                        c,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Economia inteligente: o app pausa checagens em segundo plano quando não há pendências e só ativa a rede ao enviar suas OS.',
                        style: TextStyle(fontSize: 12, color: c.textSecondary, height: 1.35),
                      ),
                      const SizedBox(height: 12),
                      _buildLinhaPermissaoSistema(
                        c: c,
                        icone: _statusEnergia.bateriaSemRestricao
                            ? Icons.battery_charging_full_rounded
                            : Icons.battery_alert_rounded,
                        titulo: 'Bateria em segundo plano',
                        badgeTexto: _carregandoEnergia
                            ? 'Verificando...'
                            : (_statusEnergia.bateriaSemRestricao ? 'Sem restrições' : 'Restrita pelo Android'),
                        badgeOk: _statusEnergia.bateriaSemRestricao,
                        botaoTexto: _statusEnergia.bateriaSemRestricao
                            ? 'Gerenciar bateria'
                            : 'Não restringir bateria',
                        aoClicar: () async {
                          final ok = await EnergiaNotificacaoService().solicitarBateriaSemRestricao();
                          if (!mounted) return;
                          await _carregarStatusEnergia();
                          _msg(
                            ok
                                ? 'Selecione "Sem restrições" na tela de bateria do Android.'
                                : 'Abra Ajustes > Apps > MSGÁS > Bateria e marque "Sem restrições".',
                          );
                        },
                      ),
                      const SizedBox(height: 10),
                      _buildLinhaPermissaoSistema(
                        c: c,
                        icone: _statusEnergia.notificacoesPermitidas
                            ? Icons.notifications_active_rounded
                            : Icons.notifications_off_rounded,
                        titulo: 'Notificações no topo da tela',
                        badgeTexto: _carregandoEnergia
                            ? 'Verificando...'
                            : (_statusEnergia.notificacoesPermitidas ? 'Ativadas' : 'Desativadas'),
                        badgeOk: _statusEnergia.notificacoesPermitidas,
                        botaoTexto: _statusEnergia.notificacoesPermitidas
                            ? 'Testar aviso no topo'
                            : 'Ativar notificações',
                        aoClicar: () async {
                          if (_statusEnergia.notificacoesPermitidas) {
                            await EnergiaNotificacaoService().mostrarNotificacaoTeste();
                            if (!mounted) return;
                            _msg('🔔 Aviso de teste enviado para o topo da tela.');
                          } else {
                            await EnergiaNotificacaoService().solicitarPermissaoNotificacoes(
                              abrirConfigSeNegado: true,
                            );
                            if (!mounted) return;
                            await _carregarStatusEnergia();
                          }
                        },
                      ),
                      const SizedBox(height: 12),
                      Divider(height: 1, color: c.border),
                      const SizedBox(height: 6),
                      const ModoFocoConfigSwitches(),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // 1. APARÊNCIA E TAMANHO DA LETRA
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.palette_outlined, c.accent, 'APARÊNCIA & TAMANHO DA LETRA', c),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (final t in [
                            ['escuro', 'Escuro', Icons.dark_mode_rounded],
                            ['claro', 'Claro', Icons.light_mode_rounded],
                            ['sistema', 'Sistema', Icons.brightness_auto_rounded],
                          ])
                            Expanded(
                              child: Padding(
                                padding: EdgeInsets.only(right: t[0] == 'sistema' ? 0 : 6),
                                child: InkWell(
                                  onTap: () {
                                    HapticFeedback.selectionClick();
                                    _cofre.atualizarPreferencias((p) => p.copyWith(tema: t[0] as String));
                                  },
                                  borderRadius: BorderRadius.circular(11),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                                    decoration: BoxDecoration(
                                      color: prefs.tema == t[0]
                                          ? c.accent.withOpacity(c.isDark ? 0.25 : 0.14)
                                          : c.inputBg,
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: prefs.tema == t[0] ? c.accent : c.borderSubtle,
                                        width: prefs.tema == t[0] ? 1.5 : 1,
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          t[2] as IconData,
                                          size: 16,
                                          color: prefs.tema == t[0] ? c.accent : c.textMuted,
                                        ),
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            t[1] as String,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: prefs.tema == t[0] ? FontWeight.w800 : FontWeight.w600,
                                              color: prefs.tema == t[0] ? c.textPrimary : c.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Tamanho da letra',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: c.textPrimary),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                            decoration: BoxDecoration(
                              color: c.accent.withOpacity(0.16),
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              '${(prefs.escalaFonte * 100).round()}%',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: c.accent),
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: prefs.escalaFonte,
                        min: 0.85,
                        max: 1.40,
                        divisions: 11,
                        activeColor: c.accent,
                        onChanged: (v) {
                          _cofre.atualizarPreferencias((p) => p.copyWith(escalaFonte: v));
                        },
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final v in const [0.90, 1.0, 1.15, 1.30])
                            ChoiceChip(
                              label: Text('${(v * 100).round()}%${v == 1.0 ? ' (Padrão)' : ''}'),
                              selected: (prefs.escalaFonte - v).abs() < 0.02,
                              onSelected: (_) {
                                HapticFeedback.selectionClick();
                                _cofre.atualizarPreferencias((p) => p.copyWith(escalaFonte: v));
                              },
                            ),
                        ],
                      ),
                      const SizedBox(height: 10),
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
                              'Prévia em tempo real — OS #38240 · ERP',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Texto de apoio, medições e botões acompanham esta escala em todo o app.',
                              style: TextStyle(fontSize: 11.5, color: c.textMuted),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 2. ÍCONE DO APLICATIVO
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.apps_rounded, c.purple, 'ÍCONE DO APLICATIVO', c),
                      const SizedBox(height: 6),
                      Text(
                        'Escolha o estilo do ícone exibido na tela inicial do seu celular:',
                        style: TextStyle(fontSize: 12, color: c.textMuted),
                      ),
                      const SizedBox(height: 12),
                      GridView.count(
                        crossAxisCount: 3,
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 0.78,
                        children: [
                          for (final opt in kIconesAppDisponiveis)
                            _buildCardIcone(opt, prefs.iconeApp == opt.id, c),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 3. HISTÓRICO GERAL DO DISPOSITIVO & EXCEL (.XLSX)
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.table_chart_outlined, c.success, 'HISTÓRICO GERAL & EXPORTAÇÃO EXCEL', c),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          _kpiResumo('OS Móvel', info.totalOsMovel, c.accent, c),
                          const SizedBox(width: 6),
                          _kpiResumo('RDS', info.totalMedidasRds, c.warning, c),
                          const SizedBox(width: 6),
                          _kpiResumo('Placas', info.totalPlacas, c.success, c),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        'Total no aparelho: ${info.totalEventos} registro(s) · Espaço compactado (GZIP sem imagens pesadas): $kbInt KB',
                        style: TextStyle(fontSize: 11.5, color: c.textMuted, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.success,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _exportandoExcel ? null : _exportarExcel,
                          icon: _exportandoExcel
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.download_rounded),
                          label: Text(
                            _exportandoExcel
                                ? 'Gerando planilha .xlsx...'
                                : 'Exportar Tudo em Excel (.xlsx)',
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5),
                          ),
                        ),
                      ),
                      if (_ultimoExcelCaminho != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: c.success.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(11),
                            border: Border.all(color: c.success.withOpacity(0.5)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                'Planilha pronta ($_ultimoExcelLinhas registros nas abas Resumo, OS, RDS e Placas):',
                                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: c.textPrimary),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _ultimoExcelCaminho!,
                                style: TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: c.textSecondary),
                              ),
                              const SizedBox(height: 8),
                              OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: c.success,
                                  side: BorderSide(color: c.success),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () => _cofre.compartilharArquivo(_ultimoExcelCaminho!),
                                icon: const Icon(Icons.share_rounded, size: 17),
                                label: const Text('Compartilhar / Abrir no Excel', style: TextStyle(fontWeight: FontWeight.w800)),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4. COFRE PERMANENTE DO DISPOSITIVO
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.security_rounded, c.warning, 'COFRE PERMANENTE DO DISPOSITIVO', c),
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: (info.temPermissaoArmazenamento ? c.success : c.warning).withOpacity(0.12),
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(
                            color: (info.temPermissaoArmazenamento ? c.success : c.warning).withOpacity(0.6),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  info.temPermissaoArmazenamento ? Icons.verified_user_rounded : Icons.warning_amber_rounded,
                                  size: 18,
                                  color: info.temPermissaoArmazenamento ? c.success : c.warning,
                                ),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    info.temPermissaoArmazenamento
                                        ? 'Protegido contra atualização e desinstalação'
                                        : 'Proteção externa pendente (apenas memória interna)',
                                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 5),
                            Text(
                              'Aparelho: ${info.modelo}\nUsuário da sessão: ${_cofre.obterUsuarioSessaoAtual()}\nPasta: ${info.caminhoCofre.isNotEmpty ? info.caminhoCofre : 'Documents/MSGAS_Servico_Campo/cofre_dispositivo.json.gz'}',
                              style: TextStyle(fontSize: 11, color: c.textSecondary, height: 1.35),
                            ),
                          ],
                        ),
                      ),
                      if (!info.temPermissaoArmazenamento) ...[
                        const SizedBox(height: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: c.warning,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
                          ),
                          onPressed: () async {
                            final ok = await _cofre.solicitarPermissaoProtecao();
                            _msg(ok
                                ? '✅ Proteção pós-desinstalação ativada e histórico restaurado!'
                                : 'Permissão não concedida.');
                          },
                          icon: const Icon(Icons.folder_shared_rounded),
                          label: const Text(
                            'Ativar Proteção em Documents',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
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
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _processandoBackup
                                  ? null
                                  : () async {
                                      setState(() => _processandoBackup = true);
                                      final ok = await _cofre.exportarBackupManual();
                                      if (mounted) setState(() => _processandoBackup = false);
                                      _msg(ok ? '✅ Backup JSON exportado!' : 'Exportação cancelada.');
                                    },
                              icon: const Icon(Icons.upload_file_rounded, size: 17),
                              label: const Text('Salvar Backup', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: c.textPrimary,
                                side: BorderSide(color: c.border),
                                padding: const EdgeInsets.symmetric(vertical: 11),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              ),
                              onPressed: _processandoBackup
                                  ? null
                                  : () async {
                                      setState(() => _processandoBackup = true);
                                      final novos = await _cofre.importarBackupManual();
                                      if (mounted) setState(() => _processandoBackup = false);
                                      _msg(novos == null
                                          ? 'Importação cancelada ou arquivo inválido.'
                                          : '✅ Backup mesclado ao dispositivo ($novos novo(s) registro(s))!');
                                    },
                              icon: const Icon(Icons.file_download_rounded, size: 17),
                              label: const Text('Restaurar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 5. SESSÃO IFS & OPERAÇÃO
                _card(
                  c: c,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _tituloSecao(Icons.tune_rounded, c.accent, 'MODO DE OPERAÇÃO E SESSÃO IFS', c),
                      const SizedBox(height: 10),
                      Text(
                        'Status da conexão: ${widget.modoOffline ? 'Modo Offline ativo' : (widget.statusSessao == 'ok' ? 'Conectado (${widget.latenciaMs} ms)' : widget.statusSessao)} · Versão 3.2.0+23',
                        style: TextStyle(fontSize: 11.5, color: c.textMuted),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: c.accentSoft,
                          side: BorderSide(color: c.accent.withOpacity(0.55)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: () async {
                          final diag = AppLogger.i.exportarDiagnosticoTexto(cabecalho: {
                            'modoOffline': widget.modoOffline,
                            'statusSessao': widget.statusSessao,
                            'latenciaMs': widget.latenciaMs,
                            'totalEventosHistorico': info.totalEventos,
                            'totalOsMovel': info.totalOsMovel,
                            'totalMedidasRds': info.totalMedidasRds,
                          });
                          await Clipboard.setData(ClipboardData(text: diag));
                          _msg('📋 Diagnóstico técnico (${AppLogger.i.entradas.length} logs) copiado para a área de transferência!');
                        },
                        icon: const Icon(Icons.bug_report_outlined, size: 18),
                        label: const Text('Exportar Diagnóstico Técnico (Logs)', style: TextStyle(fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(height: 10),
                      if (widget.onAlternarOffline != null) ...[
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: widget.modoOffline ? c.success : c.warning,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: widget.onAlternarOffline,
                          icon: Icon(widget.modoOffline ? Icons.wifi_rounded : Icons.wifi_off_rounded),
                          label: Text(
                            widget.modoOffline ? 'Voltar para Modo Online (IFS)' : 'Trocar para Modo Sem Wi-Fi / Offline',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      if (widget.onAbrirPortaoOuTrocarConta != null)
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: c.textPrimary,
                            side: BorderSide(color: c.border),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: widget.onAbrirPortaoOuTrocarConta,
                          icon: Icon(Icons.switch_account_rounded, color: c.accent),
                          label: const Text('Tela Inicial de Verificação / Trocar Conta', style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                    ],
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildCardIcone(IconeAppOption opt, bool ativo, FieldOpsColors c) {
    final cor = Color(opt.corHex);
    return InkWell(
      onTap: _trocandoIcone ? null : () => _selecionarIcone(opt),
      borderRadius: BorderRadius.circular(14),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.all(7),
        decoration: BoxDecoration(
          color: ativo ? cor.withOpacity(c.isDark ? 0.28 : 0.12) : c.inputBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: ativo ? c.accent : c.borderSubtle,
            width: ativo ? 1.8 : 1,
          ),
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    opt.assetPath,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => Container(
                      width: 48,
                      height: 48,
                      color: cor,
                      child: const Icon(Icons.apps_rounded, color: Colors.white),
                    ),
                  ),
                ),
                if (ativo)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        color: c.success,
                        shape: BoxShape.circle,
                        border: Border.all(color: c.surface, width: 1.5),
                      ),
                      child: const Icon(Icons.check_rounded, size: 11, color: Colors.white),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              opt.titulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: c.textPrimary,
              ),
            ),
            Text(
              opt.subtitulo,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9.5, color: c.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinhaPermissaoSistema({
    required FieldOpsColors c,
    required IconData icone,
    required String titulo,
    required String badgeTexto,
    required bool badgeOk,
    required String botaoTexto,
    required Future<void> Function() aoClicar,
  }) {
    final corStatus = badgeOk ? c.success : c.warning;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: c.inputBg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icone, size: 18, color: corStatus),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  titulo,
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: corStatus.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: corStatus.withOpacity(0.5)),
                ),
                child: Text(
                  badgeTexto,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: corStatus),
                ),
              ),
            ],
          ),
          const SizedBox(height: 9),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: badgeOk ? c.accent : corStatus,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 12),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () {
              unawaited(aoClicar());
            },
            child: Text(botaoTexto, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5)),
          ),
        ],
      ),
    );
  }

  Widget _kpiResumo(String label, int val, Color cor, FieldOpsColors c) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
        decoration: BoxDecoration(
          color: c.inputBg,
          borderRadius: BorderRadius.circular(11),
          border: Border.all(color: cor.withOpacity(0.45)),
        ),
        child: Column(
          children: [
            Text('$val', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900, color: cor)),
            Text(label, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.textMuted)),
          ],
        ),
      ),
    );
  }

  Widget _card({required FieldOpsColors c, required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: c.border),
      ),
      child: child,
    );
  }

  Widget _tituloSecao(IconData icone, Color cor, String titulo, FieldOpsColors c) {
    return Row(
      children: [
        Icon(icone, size: 18, color: cor),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            titulo,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w900,
              letterSpacing: 0.45,
              color: c.isDark ? cor : c.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
