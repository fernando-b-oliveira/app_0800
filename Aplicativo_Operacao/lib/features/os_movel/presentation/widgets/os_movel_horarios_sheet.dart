import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../../core/storage/cofre_dispositivo_service.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/formatar_falha_campo.dart';

Widget miniBotaoAjusteHora(
  FieldOpsColors c,
  String txt,
  VoidCallback onTap, {
  bool destaque = false,
}) {
  return InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(8),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
      decoration: BoxDecoration(
        color: destaque ? c.accent.withOpacity(0.22) : c.surfaceAlt,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: destaque ? c.accent : c.border),
      ),
      child: Text(
        txt,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.w800,
          color: destaque ? c.accentSoft : c.textSecondary,
        ),
      ),
    ),
  );
}

/// Painel rápido completo para preencher, revisar ou ajustar todos os horários de uma vez.
Future<void> abrirPainelTodosHorariosSheet(
  BuildContext context, {
  required OrdemMovelItem item,
  required TecnicoMovel tecnico,
  required Map<String, dynamic> rascunho,
  required Map<String, String> pontos,
  required Map<String, bool> pontosNaoTem,
  required Map<String, dynamic> d0800,
  required Map<String, dynamic> dAcomp,
  required List<(String, String, IconData, Color)> metaPontos,
  required String Function(String campo) nomeAmigavelPonto,
  required String Function(String? ymd) fmtDataBr,
  required String Function() horaAgora,
  required String Function(String hm, int deltaMin) somarMinutos,
  required Future<void> Function(
    BuildContext ctx, {
    required String? valorAtual,
    required ValueChanged<String> aoEscolher,
  }) selecionarHoraPicker,
  required Future<void> Function(
    BuildContext ctx,
    Map<String, dynamic> map,
    String keyVal,
    String chaveErro,
  ) selecionarDataPicker,
  required void Function(String campo) marcarEdicaoManualHorario,
  required void Function(String chave) limparErro,
  required Map<String, dynamic> Function() detalhesHistoricoOs,
  required VoidCallback onChanged,
}) async {
  final c = FieldOpsColors.of(context);
  final pontosAntes = Map<String, String>.from(pontos);
  final naoTemAntes = Map<String, bool>.from(pontosNaoTem);
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setSheet) {
        final is0800 = rascunho['is0800'] == true;
        final dataBase =
            (d0800['data'] ?? dAcomp['data'] ?? DateTime.now().toIso8601String().substring(0, 10)).toString();
        final seq = resolverSequenciaCronologicaIso(
          dataYmd: dataBase,
          horaChamada: is0800 ? d0800['horaChamada']?.toString() : null,
          semHoraChamada: !is0800 || d0800['semHoraChamada'] == true,
          pontos: pontos,
          pontosNaoTem: pontosNaoTem,
        );

        Widget linhaHorario({
          required String titulo,
          required IconData icone,
          required Color cor,
          required String? valor,
          required bool naoTem,
          required ValueChanged<String> onSetHora,
          required ValueChanged<bool> onSetNaoTem,
          required VoidCallback onLimpar,
        }) {
          final temHora = valor != null && valor.trim().isNotEmpty && !naoTem;
          return Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
            decoration: BoxDecoration(
              color: c.inputBg,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: naoTem
                    ? c.warning.withOpacity(0.55)
                    : (temHora ? cor.withOpacity(0.65) : c.borderSubtle),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icone, size: 16, color: cor),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        titulo,
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                      ),
                    ),
                    if (temHora || naoTem)
                      InkWell(
                        onTap: () {
                          HapticFeedback.lightImpact();
                          onLimpar();
                          setSheet(() {});
                          onChanged();
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          child: Text(
                            'Limpar',
                            style: TextStyle(fontSize: 11, color: c.danger, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SizedBox(
                          width: 20,
                          height: 20,
                          child: Checkbox(
                            value: naoTem,
                            onChanged: (v) {
                              onSetNaoTem(v == true);
                              setSheet(() {});
                              onChanged();
                            },
                          ),
                        ),
                        const SizedBox(width: 3),
                        Text('Não tem', style: TextStyle(fontSize: 11, color: c.textSecondary)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 7),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: naoTem
                            ? null
                            : () async {
                                await selecionarHoraPicker(
                                  ctx,
                                  valorAtual: valor,
                                  aoEscolher: (hm) {
                                    onSetHora(hm);
                                    setSheet(() {});
                                    onChanged();
                                  },
                                );
                              },
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
                          decoration: BoxDecoration(
                            color: naoTem ? c.surfaceAlt : c.surface,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: c.borderSubtle),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.schedule_rounded, size: 16, color: naoTem ? c.textMuted : cor),
                              const SizedBox(width: 7),
                              Text(
                                naoTem ? 'Marcado como Não tem' : (temHora ? valor : 'Toque p/ escolher hora'),
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w800,
                                  color: naoTem ? c.warning : (temHora ? c.textPrimary : c.textMuted),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    if (!naoTem) ...[
                      const SizedBox(width: 5),
                      miniBotaoAjusteHora(c, '-5m', () {
                        HapticFeedback.selectionClick();
                        onSetHora(somarMinutos(valor ?? horaAgora(), -5));
                        setSheet(() {});
                        onChanged();
                      }),
                      const SizedBox(width: 4),
                      miniBotaoAjusteHora(c, '+5m', () {
                        HapticFeedback.selectionClick();
                        onSetHora(somarMinutos(valor ?? horaAgora(), 5));
                        setSheet(() {});
                        onChanged();
                      }),
                      const SizedBox(width: 4),
                      miniBotaoAjusteHora(c, 'Agora', () {
                        HapticFeedback.lightImpact();
                        onSetHora(horaAgora());
                        setSheet(() {});
                        onChanged();
                      }, destaque: true),
                    ],
                  ],
                ),
              ],
            ),
          );
        }

        return SafeArea(
          child: Padding(
            padding: EdgeInsets.only(
              left: 14,
              right: 14,
              top: 10,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 14,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 10),
                      decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(99)),
                    ),
                  ),
                  Row(
                    children: [
                      Icon(Icons.shield_outlined, color: c.success, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Horários da OS ${item.woNo} (Rascunho Editável)',
                          style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
                        ),
                      ),
                      IconButton(
                        onPressed: () => Navigator.pop(ctx),
                        icon: Icon(Icons.close_rounded, size: 20, color: c.textMuted),
                      ),
                    ],
                  ),
                  Text(
                    'Se você alterar qualquer horário manualmente, todos os horários serão mantidos na Descrição com aviso automático para considerar os da descrição e não os do Lançamento.',
                    style: TextStyle(fontSize: 11.5, color: c.textMuted),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: () async {
                      await selecionarDataPicker(ctx, d0800, 'data', '0800_data');
                      setSheet(() {});
                    },
                    borderRadius: BorderRadius.circular(11),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: c.inputBg,
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: c.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.calendar_month_rounded, size: 18, color: c.accent),
                          const SizedBox(width: 8),
                          Text(
                            'Data base do atendimento: ${fmtDataBr(dataBase)}',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: c.textPrimary),
                          ),
                          const Spacer(),
                          Text('Alterar', style: TextStyle(fontSize: 11.5, color: c.accentSoft, fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 9),
                  if (is0800)
                    linhaHorario(
                      titulo: '0. Hora da Chamada (0800)',
                      icone: Icons.phone_in_talk_rounded,
                      cor: const Color(0xFF0891B2),
                      valor: d0800['horaChamada']?.toString(),
                      naoTem: d0800['semHoraChamada'] == true,
                      onSetHora: (hm) {
                        d0800['horaChamada'] = hm;
                        d0800['semHoraChamada'] = false;
                        limparErro('0800_horaChamada');
                      },
                      onSetNaoTem: (nt) {
                        d0800['semHoraChamada'] = nt;
                        if (nt) d0800['horaChamada'] = '';
                        limparErro('0800_horaChamada');
                      },
                      onLimpar: () {
                        d0800.remove('horaChamada');
                        d0800['semHoraChamada'] = false;
                      },
                    ),
                  for (final (campo, _, icone, cor) in metaPontos)
                    linhaHorario(
                      titulo: nomeAmigavelPonto(campo),
                      icone: icone,
                      cor: cor,
                      valor: pontos[campo],
                      naoTem: pontosNaoTem[campo] == true,
                      onSetHora: (hm) {
                        pontos[campo] = hm;
                        pontosNaoTem[campo] = false;
                        marcarEdicaoManualHorario(campo);
                        limparErro('ponto_$campo');
                      },
                      onSetNaoTem: (nt) {
                        pontosNaoTem[campo] = nt;
                        if (nt) pontos.remove(campo);
                        marcarEdicaoManualHorario(campo);
                        limparErro('ponto_$campo');
                      },
                      onLimpar: () {
                        pontos.remove(campo);
                        pontosNaoTem.remove(campo);
                        marcarEdicaoManualHorario(campo);
                      },
                    ),
                  if (seq.virouMeiaNoite)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(9),
                      decoration: BoxDecoration(
                        color: c.purple.withOpacity(0.16),
                        borderRadius: BorderRadius.circular(11),
                        border: Border.all(color: c.purple.withOpacity(0.6)),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.nights_stay_rounded, size: 16, color: c.purple),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Virada de meia-noite detectada: o app somará +1 dia nos horários após 00:00 automaticamente.',
                              style: TextStyle(fontSize: 11.5, color: c.textPrimary, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 4),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.success,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
                    ),
                    onPressed: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('Pronto · Salvar no Rascunho', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
  final mudou = pontosAntes.toString() != pontos.toString() ||
      naoTemAntes.toString() != pontosNaoTem.toString();
  if (mudou) {
    await CofreDispositivoService().registrarEvento(
      modulo: 'os_movel',
      tipo: 'OS_HORARIO_EDITADO',
      titulo: 'Horários ajustados · OS #${item.woNo}',
      subtitulo: item.titulo,
      status: 'pendente',
      referencia: 'OS #${item.woNo}',
      usuarioOverride: tecnico.resourceId,
      detalhes: detalhesHistoricoOs(),
    );
  }
}

/// Diálogo de edição rápida de um ponto individual no rascunho local da OS.
Future<void> editarPontoDialogOsMovel(
  BuildContext context, {
  required OrdemMovelItem item,
  required TecnicoMovel tecnico,
  required String titulo,
  required String campo,
  required Map<String, String> pontos,
  required Map<String, bool> pontosNaoTem,
  required String Function() horaAgora,
  required String Function(String campo) nomeAmigavelPonto,
  required Future<void> Function(
    BuildContext ctx, {
    required String? valorAtual,
    required ValueChanged<String> aoEscolher,
  }) selecionarHoraPicker,
  required void Function(String campo) marcarEdicaoManualHorario,
  required void Function(String chave) limparErro,
  required Map<String, dynamic> Function() detalhesHistoricoOs,
  required VoidCallback onChanged,
}) async {
  final c = FieldOpsColors.of(context);
  final mapNaoTem = pontosNaoTem;
  var valAtual = pontos[campo] ?? '';
  var naoTemAtual = mapNaoTem[campo] == true;

  await showDialog<void>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDlg) => AlertDialog(
        backgroundColor: c.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: c.border),
        ),
        title: Text('Horário · $titulo', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Salvo no rascunho do aparelho até você concluir a OS.',
              style: TextStyle(fontSize: 11.5, color: c.textMuted),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: Icon(Icons.access_time_rounded, color: c.accent),
                    label: Text(
                      valAtual.isNotEmpty ? valAtual : 'Escolher hora',
                      style: TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary),
                    ),
                    onPressed: naoTemAtual
                        ? null
                        : () async {
                            await selecionarHoraPicker(
                              ctx,
                              valorAtual: valAtual,
                              aoEscolher: (hm) => setDlg(() {
                                valAtual = hm;
                                naoTemAtual = false;
                              }),
                            );
                          },
                  ),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.accent,
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => setDlg(() {
                    valAtual = horaAgora();
                    naoTemAtual = false;
                  }),
                  child: const Text('Agora'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: naoTemAtual,
              title: Text('Não tem este horário', style: TextStyle(fontSize: 13.5, color: c.textPrimary)),
              onChanged: (v) => setDlg(() {
                naoTemAtual = v == true;
                if (naoTemAtual) valAtual = '';
              }),
            ),
          ],
        ),
        actions: [
          if (pontos.containsKey(campo) || mapNaoTem[campo] == true)
            TextButton(
              onPressed: () async {
                pontos.remove(campo);
                mapNaoTem.remove(campo);
                marcarEdicaoManualHorario(campo);
                limparErro('ponto_$campo');
                onChanged();
                Navigator.pop(ctx);
                await CofreDispositivoService().registrarEvento(
                  modulo: 'os_movel',
                  tipo: 'OS_HORARIO_EDITADO',
                  titulo: 'Horário limpo (${nomeAmigavelPonto(campo)}) · OS #${item.woNo}',
                  subtitulo: item.titulo,
                  status: 'pendente',
                  referencia: 'OS #${item.woNo}',
                  usuarioOverride: tecnico.resourceId,
                  detalhes: detalhesHistoricoOs(),
                );
              },
              child: Text('Limpar', style: TextStyle(color: c.danger, fontWeight: FontWeight.w700)),
            ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: c.success,
              foregroundColor: Colors.white,
            ),
            onPressed: () async {
              if (naoTemAtual) {
                pontos.remove(campo);
                mapNaoTem[campo] = true;
              } else if (ehHoraValida(valAtual)) {
                pontos[campo] = valAtual;
                mapNaoTem[campo] = false;
              }
              marcarEdicaoManualHorario(campo);
              limparErro('ponto_$campo');
              onChanged();
              Navigator.pop(ctx);
              await CofreDispositivoService().registrarEvento(
                modulo: 'os_movel',
                tipo: 'OS_HORARIO_EDITADO',
                titulo: 'Horário editado (${nomeAmigavelPonto(campo)}: ${naoTemAtual ? 'Não tem' : valAtual}) · OS #${item.woNo}',
                subtitulo: item.titulo,
                status: 'pendente',
                referencia: 'OS #${item.woNo}',
                usuarioOverride: tecnico.resourceId,
                detalhes: detalhesHistoricoOs(),
              );
            },
            child: const Text('Salvar'),
          ),
        ],
      ),
    ),
  );
}

/// Sheet de seleção das ocorrências oficiais do protocolo 0800.
Future<void> selecionarOcorrencia0800Sheet(
  BuildContext context, {
  required Map<String, dynamic> rascunho,
  required Map<String, dynamic> d0800,
  required IconData Function(String oc) iconeOcorrencia,
  required void Function(String chave) limparErro,
  required VoidCallback onChanged,
}) async {
  final c = FieldOpsColors.of(context);
  final atual = (d0800['ocorrencia'] ?? '').toString();
  final escolhida = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    backgroundColor: c.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(color: c.border, borderRadius: BorderRadius.circular(99)),
              ),
            ),
            Text(
              'Ocorrência Oficial do 0800 (Painel IFS)',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
            const SizedBox(height: 4),
            Text(
              'Selecione a ocorrência exata. Se escolher "Outros", descreva o problema no relato abaixo.',
              style: TextStyle(fontSize: 11.5, color: c.textMuted),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: kOcorrencias0800.map((oc) {
                    final sel = oc == atual && d0800['semOcorrencia'] != true;
                    final ehOutros = oc.toLowerCase() == 'outros';
                    return Container(
                      margin: const EdgeInsets.only(bottom: 6),
                      decoration: BoxDecoration(
                        color: sel ? c.accent.withOpacity(c.isDark ? 0.28 : 0.14) : c.inputBg,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: sel
                              ? c.accent
                              : (ehOutros ? c.warning.withOpacity(0.55) : c.borderSubtle),
                        ),
                      ),
                      child: ListTile(
                        dense: true,
                        leading: Icon(
                          iconeOcorrencia(oc),
                          color: ehOutros ? c.warning : c.accent,
                          size: 20,
                        ),
                        title: Text(
                          oc,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                            color: c.textPrimary,
                          ),
                        ),
                        subtitle: ehOutros
                            ? Text('Exige detalhar o problema na descrição', style: TextStyle(fontSize: 10.5, color: c.warning))
                            : null,
                        trailing: sel ? Icon(Icons.check_circle_rounded, color: c.accent, size: 19) : null,
                        onTap: () => Navigator.pop(ctx, oc),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
  if (escolhida == null) return;
  await HapticFeedback.selectionClick();
  d0800['ocorrencia'] = escolhida;
  d0800['semOcorrencia'] = false;
  if (escolhida.toLowerCase() == 'outros') {
    rascunho['semRelato'] = false;
  }
  limparErro('0800_ocorrencia');
  onChanged();
}
