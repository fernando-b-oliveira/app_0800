import 'dart:async';

import 'package:flutter/material.dart';

import '../../../core/sync/sync_job.dart';
import '../data/lacres_ifs_service.dart';
import '../data/trocas_lacre_store.dart';
import '../domain/lacre_regras.dart';
import 'troca_lacre_sheet.dart';

/// Gate de conclusão (CA-69): caixa de válvula só conclui respondendo "Trocou lacre?".
/// Sim = troca registrada; Não = foto do lacre atual. Demais objetos passam direto.
class LacreGate {
  final LacresIfsService service;
  final TrocasLacreStore store;
  LacreGate({LacresIfsService? service, TrocasLacreStore? store})
      : service = service ?? LacresIfsService(),
        store = store ?? TrocasLacreStore();

  /// Decide se a tarefa exige o lacre (consulta `MchType` + filhos `*LCG`; sem sinal usa a descrição).
  Future<bool> tarefaExigeLacre({required String objeto, required String descricao}) async {
    var tipo = '';
    var nome = '';
    bool? possuiLacreAtivo;
    try {
      final info = await service.infoLacreDoObjeto(objeto).timeout(const Duration(seconds: 8));
      tipo = info.mchType;
      nome = info.mchName;
      possuiLacreAtivo = info.possuiLacreAtivo;
    } on Object {
      tipo = '';
    }
    return caixaValvulaExigeLacre(
      mchType: tipo,
      descricao: '$descricao $nome $objeto',
      possuiLacreAtivo: possuiLacreAtivo,
    );
  }

  /// `true` = pode concluir. Mostra a pergunta só quando é caixa de válvula e ainda não respondido.
  Future<bool> liberarConclusao(BuildContext context, ContextoLacre ctx, {required String descricao}) async {
    final ok = await _liberar(context, ctx, descricao: descricao);
    if (ok) await enfileirarFotosLacre(ctx); // fotos do lacre por último, depois das de falha
    return ok;
  }

  Future<bool> _liberar(BuildContext context, ContextoLacre ctx, {required String descricao}) async {
    final jaRespondido = (await store.linhasNotaDaTarefa(ctx.woNo, ctx.taskSeq)).isNotEmpty;
    if (jaRespondido) return true;
    if (!await tarefaExigeLacre(objeto: ctx.objetoTarefa, descricao: descricao)) return true;
    if (!context.mounted) return false;
    final resp = await showDialog<String>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: const Text('🔒 Trocou lacre?'),
        content: const Text('Caixa pequena: informe se houve troca, conferência, não conformidade ou se não possui lacre.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dctx), child: const Text('Voltar')),
          TextButton(onPressed: () => Navigator.pop(dctx, 'sem_lacre'), child: const Text('Não possui lacre')),
          TextButton(onPressed: () => Navigator.pop(dctx, 'nao_conf'), child: const Text('⚠️ Não conformidade')),
          OutlinedButton(onPressed: () => Navigator.pop(dctx, 'nao'), child: const Text('Não (foto do atual)')),
          FilledButton(onPressed: () => Navigator.pop(dctx, 'sim'), child: const Text('Sim, troquei')),
        ],
      ),
    );
    if (!context.mounted || resp == null) return false;
    if (resp == 'sim') {
      return await abrirTrocaLacreSheet(context, ctx, service: service) != null;
    }
    if (resp == 'nao_conf') {
      return await _registrarNaoConformidade(context, ctx);
    }
    if (resp == 'sem_lacre') {
      await store.registrarConferencia(ctx.woNo, ctx.taskSeq, linhaNotaSemLacre(ctx.objetoTarefa));
      final agora = DateTime.now();
      await ctx.syncEngine?.enfileirar(SyncJob(
        id: 'LACRESEM_${ctx.woNo}_${ctx.taskSeq}_${agora.millisecondsSinceEpoch}',
        idempotencyKey: 'LACRECONF_${ctx.woNo}_${ctx.taskSeq}',
        tipo: SyncJobTipo.trocaLacre,
        chaveAlvo: 'WO_${ctx.woNo}',
        descricaoHumana: 'Caixa ${ctx.objetoTarefa} sem lacre físico (OS #${ctx.woNo})',
        payload: {
          'conferencia': {
            'woNo': ctx.woNo,
            'texto': textoNotaLivreSemLacre(
              objeto: ctx.objetoTarefa,
              taskSeq: ctx.taskSeq,
              usuario: ctx.usuario,
              criadoEmIso: agora.toIso8601String(),
            ),
          },
        },
        criadoEmIso: agora.toIso8601String(),
      ));
      return true;
    }
    final foto = await tirarFotoLacre(ctx, 'Foto lacre atual (sem troca)');
    if (foto == null) return false;
    await store.registrarConferencia(ctx.woNo, ctx.taskSeq, linhaNotaLacreConferido(ctx.objetoTarefa));
    final agora = DateTime.now();
    await ctx.syncEngine?.enfileirar(SyncJob(
      id: 'LACRECONF_${ctx.woNo}_${ctx.taskSeq}_${agora.millisecondsSinceEpoch}',
      idempotencyKey: 'LACRECONF_${ctx.woNo}_${ctx.taskSeq}',
      tipo: SyncJobTipo.trocaLacre,
      chaveAlvo: 'WO_${ctx.woNo}',
      descricaoHumana: 'Lacre conferido sem troca em ${ctx.objetoTarefa} (OS #${ctx.woNo})',
      payload: {
        'conferencia': {
          'woNo': ctx.woNo,
          'texto': textoNotaLivreConferido(
            objeto: ctx.objetoTarefa,
            taskSeq: ctx.taskSeq,
            usuario: ctx.usuario,
            criadoEmIso: agora.toIso8601String(),
          ),
        },
      },
      criadoEmIso: agora.toIso8601String(),
    ));
    return true;
  }

  Future<bool> _registrarNaoConformidade(BuildContext context, ContextoLacre ctx) async {
    final ctrl = TextEditingController();
    const atalhos = ['Caixa inundada', 'Cap/duto não perfurado', 'Sem acesso / obstruída'];
    final motivo = await showDialog<String>(
      context: context,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setSt) => AlertDialog(
          title: const Text('⚠️ Não conformidade no lacre'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text('Descreva o motivo (vai para as Notas Livres da OS) e tire 1 foto:'),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: atalhos
                      .map((a) => ActionChip(
                            label: Text(a, style: const TextStyle(fontSize: 12)),
                            onPressed: () => setSt(() => ctrl.text = a),
                          ))
                      .toList(),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: ctrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Motivo da não conformidade *',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(dctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () {
                final m = ctrl.text.trim();
                if (m.isEmpty) return;
                Navigator.pop(dctx, m);
              },
              child: const Text('Tirar foto e salvar'),
            ),
          ],
        ),
      ),
    );
    if (motivo == null || motivo.trim().isEmpty) return false;
    final foto = await tirarFotoLacre(ctx, 'Não conformidade: $motivo');
    if (foto == null) return false;
    await store.registrarConferencia(ctx.woNo, ctx.taskSeq, linhaNotaNaoConformidadeLacre(ctx.objetoTarefa, motivo));
    final agora = DateTime.now();
    await ctx.syncEngine?.enfileirar(SyncJob(
      id: 'LACRENC_${ctx.woNo}_${ctx.taskSeq}_${agora.millisecondsSinceEpoch}',
      idempotencyKey: 'LACRECONF_${ctx.woNo}_${ctx.taskSeq}',
      tipo: SyncJobTipo.trocaLacre,
      chaveAlvo: 'WO_${ctx.woNo}',
      descricaoHumana: 'Não conformidade no lacre em ${ctx.objetoTarefa} (OS #${ctx.woNo})',
      payload: {
        'conferencia': {
          'woNo': ctx.woNo,
          'texto': textoNotaLivreNaoConformidadeLacre(
            objeto: ctx.objetoTarefa,
            taskSeq: ctx.taskSeq,
            motivo: motivo,
            usuario: ctx.usuario,
            criadoEmIso: agora.toIso8601String(),
          ),
        },
      },
      criadoEmIso: agora.toIso8601String(),
    ));
    return true;
  }
}
