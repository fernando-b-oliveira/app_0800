import 'package:flutter/material.dart';
import '../network/ifs_gateway.dart';
import '../theme/app_theme.dart';

/// Resultado da tentativa de reautenticação inline:
/// `true` = sessão renovada; `false` = técnico optou por continuar offline; `null` = dispensado.
Future<bool?> exibirSheetReautenticacaoIfs(
  BuildContext context, {
  required IfsGateway gateway,
  String usuarioSugerido = '',
  VoidCallback? onAbrirTelaOficial,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _SessionReauthSheet(
      gateway: gateway,
      usuarioSugerido: usuarioSugerido,
      onAbrirTelaOficial: onAbrirTelaOficial,
    ),
  );
}

class _SessionReauthSheet extends StatefulWidget {
  final IfsGateway gateway;
  final String usuarioSugerido;
  final VoidCallback? onAbrirTelaOficial;

  const _SessionReauthSheet({
    required this.gateway,
    required this.usuarioSugerido,
    this.onAbrirTelaOficial,
  });

  @override
  State<_SessionReauthSheet> createState() => _SessionReauthSheetState();
}

class _SessionReauthSheetState extends State<_SessionReauthSheet> {
  late final TextEditingController _userCtrl;
  final TextEditingController _passCtrl = TextEditingController();
  bool _logando = false;
  bool _senhaVisivel = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _userCtrl = TextEditingController(
      text: widget.usuarioSugerido.isNotEmpty
          ? widget.usuarioSugerido
          : widget.gateway.usuarioSessao,
    );
  }

  @override
  void dispose() {
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _reconectar() async {
    if (_logando) return;
    setState(() {
      _logando = true;
      _erro = null;
    });
    final r = await widget.gateway.loginDireto(_userCtrl.text, _passCtrl.text);
    if (!mounted) return;
    if (r['ok'] == true) {
      Navigator.pop(context, true);
      return;
    }
    setState(() {
      _logando = false;
      _erro = (r['erro'] ?? 'Não foi possível renovar a sessão no IFS10.').toString();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        border: Border.all(color: c.border),
      ),
      padding: EdgeInsets.fromLTRB(18, 12, 18, 18 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: c.border,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: c.warning.withOpacity(0.18),
                  child: Icon(Icons.lock_reset_rounded, color: c.warning),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Sessão do IFS10 expirou',
                        style: TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary,
                        ),
                      ),
                      Text(
                        'Seus dados digitados continuam salvos aqui. Entre novamente ou continue offline.',
                        style: TextStyle(fontSize: 11.5, color: c.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _userCtrl,
              enabled: !_logando,
              style: TextStyle(color: c.textPrimary),
              decoration: InputDecoration(
                labelText: 'Usuário IFS',
                prefixIcon: const Icon(Icons.person_outline),
                filled: true,
                fillColor: c.inputBg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _passCtrl,
              enabled: !_logando,
              obscureText: !_senhaVisivel,
              style: TextStyle(color: c.textPrimary),
              onSubmitted: (_) => _reconectar(),
              decoration: InputDecoration(
                labelText: 'Senha',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  icon: Icon(_senhaVisivel ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setState(() => _senhaVisivel = !_senhaVisivel),
                ),
                filled: true,
                fillColor: c.inputBg,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
            if (_erro != null) ...[
              const SizedBox(height: 10),
              Text(
                _erro!,
                style: TextStyle(color: c.danger, fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              height: 48,
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: c.accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
                onPressed: _logando ? null : _reconectar,
                icon: _logando
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.login_rounded),
                label: Text(
                  _logando ? 'Reconectando...' : 'Reconectar e Continuar',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _logando ? null : () => Navigator.pop(context, false),
                    icon: const Icon(Icons.cloud_off_rounded, size: 17),
                    label: const Text('Continuar Offline', style: TextStyle(fontSize: 12)),
                  ),
                ),
                if (widget.onAbrirTelaOficial != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextButton(
                      onPressed: _logando
                          ? null
                          : () {
                              Navigator.pop(context, null);
                              widget.onAbrirTelaOficial!();
                            },
                      child: const Text('Tela Oficial IFS', style: TextStyle(fontSize: 12)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}
