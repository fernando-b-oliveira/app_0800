import 'package:flutter/material.dart';
import '../security/app_lock_service.dart';
import '../theme/app_theme.dart';
import 'field_components.dart';

/// Tela de desbloqueio rápido offline/online por Digital/Senha do Celular ou PIN livre (`AUTH-01`..`AUTH-03`).
class AppLockScreen extends StatefulWidget {
  final AppLockConfig config;
  final AppLockService lockService;
  final bool biometriaDisponivel;
  final VoidCallback onDesbloqueado;
  final VoidCallback onTrocarContaIfs;

  const AppLockScreen({
    super.key,
    required this.config,
    required this.lockService,
    required this.biometriaDisponivel,
    required this.onDesbloqueado,
    required this.onTrocarContaIfs,
  });

  @override
  State<AppLockScreen> createState() => _AppLockScreenState();
}

class _AppLockScreenState extends State<AppLockScreen> {
  final TextEditingController _pinCtrl = TextEditingController();
  bool _ocultar = true;
  bool _validando = false;
  String? _erro;
  late bool _bloqueado = widget.config.bloqueado;
  late int _tentativas = widget.config.tentativasFalhas;

  @override
  void initState() {
    super.initState();
    if (widget.config.biometriaAtiva && widget.biometriaDisponivel) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _desbloquearBiometria();
        }
      });
    }
  }

  @override
  void dispose() {
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _desbloquearBiometria() async {
    if (_validando) return;
    setState(() {
      _validando = true;
      _erro = null;
    });
    final ok = await widget.lockService.autenticarBiometria();
    if (!mounted) return;
    setState(() => _validando = false);
    if (ok) {
      widget.onDesbloqueado();
    }
  }

  Future<void> _desbloquearPin() async {
    if (_validando) return;
    final digitado = _pinCtrl.text.trim();
    if (digitado.isEmpty) {
      setState(() => _erro = 'Digite seu PIN/senha rápida para entrar.');
      return;
    }
    setState(() {
      _validando = true;
      _erro = null;
    });
    final res = await widget.lockService.verificarPin(digitado);
    if (!mounted) return;
    final atual = widget.lockService.atualEmMemoria;
    setState(() {
      _validando = false;
      _tentativas = atual?.tentativasFalhas ?? _tentativas;
      _bloqueado = atual?.bloqueado ?? _bloqueado;
    });
    switch (res) {
      case ResultadoVerificacaoPin.ok:
        widget.onDesbloqueado();
        break;
      case ResultadoVerificacaoPin.invalido:
        final rest = (AppLockService.maxTentativasFalhas - _tentativas).clamp(0, AppLockService.maxTentativasFalhas);
        setState(() => _erro = 'PIN incorreto. Restam $rest tentativa(s).');
        break;
      case ResultadoVerificacaoPin.bloqueado:
        final seg = widget.lockService.segundosRestantesCooldown;
        setState(() => _erro = seg > 0
            ? 'Muitas tentativas. Aguarde ${seg}s ou use a digital.'
            : 'PIN bloqueado. Use a digital ou aguarde 30s.');
        if (seg > 0) {
          Future.delayed(Duration(seconds: seg + 1), () {
            if (mounted) {
              setState(() {
                _bloqueado = false;
                _erro = null;
              });
            }
          });
        }
        break;
      case ResultadoVerificacaoPin.naoConfigurado:
        setState(() => _erro = 'Nenhum PIN cadastrado. Use a digital ou faça login no IFS10.');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final podeBio = widget.config.biometriaAtiva && widget.biometriaDisponivel;
    return Scaffold(
      backgroundColor: c.bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: FieldSectionCard(
                title: 'MSGÁS SERVIÇO DE CAMPO',
                subtitle: 'Acesso rápido · Usuário ${widget.config.usuario}',
                icon: Icons.lock_open_rounded,
                accentColor: c.accent,
                trailing: FieldStatusPill(
                  text: 'OFFLINE OK',
                  color: c.success,
                  dense: true,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Desbloqueie para acessar suas OS, medidas e OS Offline — funciona mesmo sem internet.',
                      style: TextStyle(fontSize: 12.5, color: c.textSecondary, height: 1.35),
                    ),
                    const SizedBox(height: 14),
                    if (podeBio) ...[
                      FieldPrimaryButton(
                        label: 'Entrar com Digital / Senha do Celular',
                        icon: Icons.fingerprint_rounded,
                        loading: _validando,
                        onPressed: _desbloquearBiometria,
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (widget.config.temPin) ...[
                      TextField(
                        controller: _pinCtrl,
                        obscureText: _ocultar,
                        enabled: !_bloqueado && !_validando,
                        textInputAction: TextInputAction.done,
                        onSubmitted: (_) => _desbloquearPin(),
                        style: TextStyle(color: c.textPrimary, fontWeight: FontWeight.w700),
                        decoration: InputDecoration(
                          labelText: 'PIN ou senha rápida do aplicativo',
                          hintText: 'Digite seu código de acesso',
                          filled: true,
                          fillColor: c.inputBg,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          suffixIcon: IconButton(
                            onPressed: () => setState(() => _ocultar = !_ocultar),
                            icon: Icon(_ocultar ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      FieldPrimaryButton(
                        label: 'Entrar com PIN',
                        icon: Icons.key_rounded,
                        backgroundColor: c.success,
                        loading: _validando,
                        onPressed: _bloqueado ? null : _desbloquearPin,
                      ),
                    ],
                    if (_erro != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: c.danger.withOpacity(0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: c.danger.withOpacity(0.65)),
                        ),
                        child: Text(
                          _erro!,
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.danger),
                        ),
                      ),
                    ],
                    const SizedBox(height: 14),
                    FieldSecondaryButton(
                      label: 'Entrar com outra conta IFS10',
                      icon: Icons.swap_horiz_rounded,
                      accentColor: c.textSecondary,
                      compact: true,
                      onPressed: widget.onTrocarContaIfs,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
