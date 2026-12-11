import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../core/theme/app_theme.dart';
import '../../domain/formatar_falha_campo.dart';

/// Modal exibido imediatamente após concluir a OS no IFS10, oferecendo
/// envio rápido da descrição idêntica + fotos locais ao Microsoft Teams.
Future<void> mostrarModalPosConclusaoTeams(
  BuildContext context, {
  required int woNo,
  required List<FotoMovelAnexada> fotos,
  required Future<void> Function() onEnviarTeams,
  String labelEnviar = 'Enviar para o Teams',
}) async {
  if (!context.mounted) return;
  final c = FieldOpsColors.of(context);
  final qtdFotos = fotos.where((f) => f.localPath != null && File(f.localPath!).existsSync()).length;
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: c.success, width: 1.4),
      ),
      title: Row(
        children: [
          CircleAvatar(
            radius: 17,
            backgroundColor: c.success.withOpacity(0.18),
            child: Icon(Icons.check_circle_rounded, color: c.success, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'OS #$woNo Concluída!',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: c.textPrimary),
            ),
          ),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Serviço Concluído gravado no IFS10 com a descrição padronizada.',
            style: TextStyle(fontSize: 13, color: c.textSecondary, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: const Color(0xFF5B5FC7).withOpacity(0.14),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFF5B5FC7).withOpacity(0.6)),
            ),
            child: Row(
              children: [
                const Icon(Icons.send_to_mobile_rounded, color: Color(0xFF8B8FF5), size: 20),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    qtdFotos > 0
                        ? 'Pronta para enviar ao Teams com a descrição idêntica da OS + $qtdFotos foto(s) anexada(s).'
                        : 'Deseja enviar agora a descrição idêntica da OS para o Microsoft Teams?',
                    style: TextStyle(fontSize: 12, color: c.textPrimary, fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Fechar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: const Color(0xFF5B5FC7),
            foregroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
          ),
          icon: const Icon(Icons.send_rounded, size: 17),
          label: Text(
            qtdFotos > 0 ? '$labelEnviar ($qtdFotos)' : labelEnviar,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          onPressed: () async {
            Navigator.pop(ctx);
            await onEnviarTeams();
          },
        ),
      ],
    ),
  );
}

/// Abre o diálogo de visualização da foto local já enviada/salva para a OS.
Future<void> abrirPreviewFotoOsMovel(BuildContext context, FotoMovelAnexada f) async {
  final p = f.localPath;
  if (p == null || !File(p).existsSync()) return;
  final c = FieldOpsColors.of(context);
  await showDialog<void>(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: c.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(File(p), fit: BoxFit.contain, height: 340),
            ),
            const SizedBox(height: 8),
            Text(
              'Foto #${f.itemId} · ${f.nome}',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: c.textPrimary),
            ),
            const SizedBox(height: 4),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fechar'),
            ),
          ],
        ),
      ),
    ),
  );
}
