import 'formatar_falha_campo.dart';
import 'os_offline_models.dart';

class ResultadoVinculoOffline {
  final int woNoDestino;
  final int taskSeqDestino;
  final int qtdPontosTransferidos;
  final int qtdFalhasTransferidas;
  final int qtdFotosPendentes;

  const ResultadoVinculoOffline({
    required this.woNoDestino,
    required this.taskSeqDestino,
    required this.qtdPontosTransferidos,
    required this.qtdFalhasTransferidas,
    required this.qtdFotosPendentes,
  });
}

/// Mescla todos os dados preenchidos em uma [OsOfflineRegistro] dentro do rascunho vivo
/// de uma OS real que chegou do programador (`RN10`).
///
/// Regra operacional crítica:
/// - Todos os pontos batidos offline (`saida`, `chegada`, `inicioBo`, `fim`) são marcados com
///   `pontosEditadosManual[campo] = true`, para irem **somente para a Descrição (`ErrDescrLo`)**
///   com o aviso padrão de desconsiderar o Lançamento retroativo.
ResultadoVinculoOffline mesclarOsOfflineNoRascunhoReal({
  required OsOfflineRegistro offline,
  required Map<String, dynamic> rascunhoDestino,
  required int woNoDestino,
  required int taskSeqDestino,
}) {
  final pts = (rascunhoDestino['pontos'] as Map<String, String>?) ?? <String, String>{};
  final ptsNt = (rascunhoDestino['pontosNaoTem'] as Map<String, bool>?) ?? <String, bool>{};
  final ptsEdit = (rascunhoDestino['pontosEditadosManual'] as Map<String, bool>?) ?? <String, bool>{};
  final d0800 = (rascunhoDestino['dados0800'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final dAcomp = (rascunhoDestino['dadosAcomp'] as Map<String, dynamic>?) ?? <String, dynamic>{};
  final falhasTar = (rascunhoDestino['falhasTarefas'] as Map<String, List<String>>?) ?? <String, List<String>>{};

  rascunhoDestino['pontos'] = pts;
  rascunhoDestino['pontosNaoTem'] = ptsNt;
  rascunhoDestino['pontosEditadosManual'] = ptsEdit;
  rascunhoDestino['dados0800'] = d0800;
  rascunhoDestino['dadosAcomp'] = dAcomp;
  rascunhoDestino['falhasTarefas'] = falhasTar;

  var qtdPontos = 0;
  for (final campo in const ['saida', 'chegada', 'inicioBo', 'fim']) {
    final val = (offline.pontos[campo] ?? '').trim();
    final nt = offline.pontosNaoTem[campo] == true;
    if (nt) {
      pts.remove(campo);
      ptsNt[campo] = true;
      ptsEdit[campo] = true; // Força ida exclusivamente para a Descrição (ErrDescrLo)
      qtdPontos++;
    } else if (val.isNotEmpty) {
      pts[campo] = val;
      ptsNt[campo] = false;
      ptsEdit[campo] = true; // Força ida exclusivamente para a Descrição (ErrDescrLo)
      qtdPontos++;
    }
  }

  if (offline.modoAbertura == ModoAberturaOs.chamado0800) {
    rascunhoDestino['is0800'] = true;
  } else if (offline.modoAbertura == ModoAberturaOs.acompEmergencial) {
    rascunhoDestino['isAcomp'] = true;
  }

  offline.dados0800.forEach((k, v) {
    if (v != null && '$v'.trim().isNotEmpty) {
      d0800[k] = v;
    }
  });
  offline.dadosAcomp.forEach((k, v) {
    if (v != null && '$v'.trim().isNotEmpty) {
      dAcomp[k] = v;
    }
  });

  if (offline.relatoCampo.trim().isNotEmpty) {
    final atual = (rascunhoDestino['relatoCampo'] ?? '').toString().trim();
    rascunhoDestino['relatoCampo'] = atual.isEmpty
        ? offline.relatoCampo.trim()
        : '$atual\n${offline.relatoCampo.trim()}';
    rascunhoDestino['semRelato'] = false;
  } else if (offline.semRelato) {
    rascunhoDestino['semRelato'] = true;
  }

  final falhasOffline = <String>[
    for (final t in offline.tarefas)
      ...t.falhasPainel.where((f) => f.trim().isNotEmpty),
  ];
  if (falhasOffline.isNotEmpty && taskSeqDestino > 0) {
    final chaveTar = '$taskSeqDestino';
    final existentes = List<String>.from(falhasTar[chaveTar] ?? const []);
    for (final f in falhasOffline) {
      if (!existentes.contains(f)) {
        existentes.add(f);
      }
    }
    falhasTar[chaveTar] = existentes;
  }

  return ResultadoVinculoOffline(
    woNoDestino: woNoDestino,
    taskSeqDestino: taskSeqDestino,
    qtdPontosTransferidos: qtdPontos,
    qtdFalhasTransferidas: falhasOffline.length,
    qtdFotosPendentes: offline.fotos.length,
  );
}
