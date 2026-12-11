import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/classificar_servico_os.dart';

/// Pílula discreta no topo do card/tela focada que mostra o tipo de serviço ativo
/// e permite ao técnico alternar manualmente caso uma OS atípica seja classificada errado.
class SeletorTipoServicoDiscreto extends StatelessWidget {
  final TipoServicoOs tipoEfetivo;
  final TipoServicoOs tipoAutomatico;
  final bool alteradoManual;
  final ValueChanged<String> onSelecionarOverride; // '' = automático, ou tipo.id

  const SeletorTipoServicoDiscreto({
    super.key,
    required this.tipoEfetivo,
    required this.tipoAutomatico,
    required this.alteradoManual,
    required this.onSelecionarOverride,
  });

  static String _resumoTipo(TipoServicoOs t) {
    switch (t) {
      case TipoServicoOs.valvula:
        return 'Checklist de válvula (%LEL, ST, Cadeado, Limpeza, Manobra, TAG)';
      case TipoServicoOs.rds:
        return 'Medidas RDS / EMRP (Pressões, Temperaturas, CV e Telemetria)';
      case TipoServicoOs.odo:
        return 'Leituras de Concentração de Odorante (TBM/THT/COG/UO)';
      case TipoServicoOs.cato:
        return 'Leituras SPC / Pontos de Teste (PTMAX, PTMIN, Retificador)';
      case TipoServicoOs.leitura:
        return 'Rota de leitura de medidores comerciais e observações';
      case TipoServicoOs.patrulha:
        return 'Patrulhamento de faixa, apontamento de falhas e fotos';
      case TipoServicoOs.inspecaoGeral:
        return 'Formulário enxuto sem parâmetros RDS forçados';
    }
  }

  Future<void> _abrirSeletor(BuildContext context) async {
    await HapticFeedback.selectionClick();
    if (!context.mounted) return;
    final c = FieldOpsColors.of(context);
    final perfAuto = perfilServicoOs(tipoAutomatico);

    final escolha = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 18),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Tipo de serviço desta OS',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
                ),
                const SizedBox(height: 4),
                Text(
                  'Identificado automaticamente pelos padrões do IFS10. Troque manualmente só se esta OS exigir outro formulário.',
                  style: TextStyle(fontSize: 11.5, color: c.textMuted, height: 1.3),
                ),
                const SizedBox(height: 10),
                _opcaoTile(
                  c: c,
                  titulo: 'Automático (${perfAuto.rotulo})',
                  subtitulo: 'Usa a detecção inteligente do histórico IFS10',
                  cor: Color(perfAuto.corHex),
                  selecionado: !alteradoManual,
                  onTap: () => Navigator.pop(ctx, ''),
                ),
                const Divider(height: 14),
                for (final tipo in kOpcoesManualServicoOs)
                  _opcaoTile(
                    c: c,
                    titulo: perfilServicoOs(tipo).rotulo,
                    subtitulo: _resumoTipo(tipo),
                    cor: Color(perfilServicoOs(tipo).corHex),
                    selecionado: alteradoManual && tipo == tipoEfetivo,
                    onTap: () => Navigator.pop(ctx, perfilServicoOs(tipo).id),
                  ),
              ],
            ),
          ),
        ),
      ),
    );

    if (escolha != null) {
      onSelecionarOverride(escolha);
    }
  }

  Widget _opcaoTile({
    required FieldOpsColors c,
    required String titulo,
    required String subtitulo,
    required Color cor,
    required bool selecionado,
    required VoidCallback onTap,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      decoration: BoxDecoration(
        color: selecionado ? cor.withOpacity(0.14) : c.inputBg,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: selecionado ? cor : c.borderSubtle, width: selecionado ? 1.3 : 1),
      ),
      child: ListTile(
        dense: true,
        visualDensity: VisualDensity.compact,
        onTap: onTap,
        leading: Icon(
          selecionado ? Icons.check_circle_rounded : Icons.tune_rounded,
          color: selecionado ? cor : c.textMuted,
          size: 19,
        ),
        title: Text(
          titulo,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selecionado ? FontWeight.w800 : FontWeight.w700,
            color: c.textPrimary,
          ),
        ),
        subtitle: Text(
          subtitulo,
          style: TextStyle(fontSize: 11, color: c.textMuted),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final perfil = perfilServicoOs(tipoEfetivo);
    final cor = Color(perfil.corHex);

    return Tooltip(
      message: 'Trocar tipo de serviço exibido neste atendimento',
      child: InkWell(
        onTap: () => _abrirSeletor(context),
        borderRadius: BorderRadius.circular(99),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
          decoration: BoxDecoration(
            color: alteradoManual ? cor.withOpacity(0.16) : c.inputBg,
            borderRadius: BorderRadius.circular(99),
            border: Border.all(
              color: alteradoManual ? cor.withOpacity(0.75) : c.borderSubtle,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.tune_rounded, size: 13, color: alteradoManual ? cor : c.textMuted),
              const SizedBox(width: 4),
              Text(
                '${perfil.rotuloCurto}${alteradoManual ? ' *' : ''}',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                  color: alteradoManual ? (c.isDark ? Colors.white : cor) : c.textSecondary,
                ),
              ),
              const SizedBox(width: 2),
              Icon(Icons.keyboard_arrow_down_rounded, size: 14, color: c.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra opcional de ponto para quando o técnico sai do ponto/caixa de válvula
/// e volta para a base MSGÁS (`StartReturnTravel` / `StopReturnTravel`).
class BarraRetornoBaseOpcional extends StatelessWidget {
  final Map<String, dynamic> retornoBase;
  final bool ocupado;
  final VoidCallback onIniciarRetorno;
  final VoidCallback onPararRetorno;

  const BarraRetornoBaseOpcional({
    super.key,
    required this.retornoBase,
    this.ocupado = false,
    required this.onIniciarRetorno,
    required this.onPararRetorno,
  });

  @override
  Widget build(BuildContext context) {
    final c = FieldOpsColors.of(context);
    final ativo = retornoBase['ativo'] == true;
    final inicioHora = (retornoBase['inicioHora'] ?? '').toString().trim();
    final fimHora = (retornoBase['fimHora'] ?? '').toString().trim();
    final obj = (retornoBase['objectId'] ?? '').toString().trim();
    final refObj = obj.isNotEmpty ? ' ($obj)' : '';

    if (ativo) {
      return Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: const Color(0xFF0284C7).withOpacity(c.isDark ? 0.22 : 0.12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFF0EA5E9), width: 1.3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.commute_rounded, size: 18, color: Color(0xFF38BDF8)),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    'Em retorno para a base MSGÁS desde ${inicioHora.isNotEmpty ? inicioHora : '--:--'}$refObj',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Ponto de retorno ativo no IFS10. Ao chegar na base MSGÁS, toque abaixo para encerrar.',
              style: TextStyle(fontSize: 10.5, color: c.textSecondary, height: 1.25),
            ),
            const SizedBox(height: 8),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: c.success,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: ocupado ? null : onPararRetorno,
              icon: const Icon(Icons.flag_circle_rounded, size: 17),
              label: const Text(
                'Cheguei na MSGÁS · Parar Retorno',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.home_work_outlined, size: 16, color: c.textSecondary),
              const SizedBox(width: 7),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Retorno à base MSGÁS (opcional)',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                    ),
                    Text(
                      'Use só se for voltar à base agora. Para seguir ao próximo ponto, não precisa bater.',
                      style: TextStyle(fontSize: 10, color: c.textMuted, height: 1.25),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFF0EA5E9),
                  side: BorderSide(color: const Color(0xFF0EA5E9).withOpacity(0.7)),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  minimumSize: const Size(0, 36),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                ),
                onPressed: ocupado ? null : onIniciarRetorno,
                icon: const Icon(Icons.directions_car_filled_rounded, size: 15),
                label: const Text(
                  'Voltar p/ MSGÁS',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          if (fimHora.isNotEmpty) ...[
            const SizedBox(height: 5),
            Text(
              '✓ Último retorno registrado: ${inicioHora.isNotEmpty ? inicioHora : '--:--'} → $fimHora$refObj',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: c.success),
            ),
          ],
        ],
      ),
    );
  }
}
