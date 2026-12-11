import 'lacre_regras.dart';

/// Etapas da troca no IFS (as fotos vão pela fila `fotoTarefa` já existente).
enum EtapaLacre { nota, transferir, baixa, instalar, descartar }

enum StatusEtapaLacre { pendente, ok, aguardandoEscritorio, erro }

extension EtapaLacreX on EtapaLacre {
  String get rotulo {
    switch (this) {
      case EtapaLacre.nota:
        return 'Nota livre na OS';
      case EtapaLacre.transferir:
        return 'Posse transferida para você';
      case EtapaLacre.baixa:
        return 'Baixa do lacre na OS';
      case EtapaLacre.instalar:
        return 'Lacre novo instalado';
      case EtapaLacre.descartar:
        return 'Lacre antigo fora de operação';
    }
  }
}

class TrocaLacre {
  final String id;
  final int woNo;
  final int taskSeq;
  final String contract;
  final String equipamento; // MchCode que recebe o lacre
  final String equipamentoNome; // nome da válvula/equipamento (para a nota livre)
  final String posseAnterior; // local/técnico que tinha o lacre (vazio = já era do técnico) — CA-71
  final String antigoMchCode; // vazio = equipamento sem lacre
  final TipoLacre tipo;
  final String novoSerial;
  final String usuario;
  final String criadoEmIso;
  final Map<EtapaLacre, StatusEtapaLacre> etapas;
  final String? ultimoErro;

  const TrocaLacre({
    required this.id,
    required this.woNo,
    required this.taskSeq,
    required this.contract,
    required this.equipamento,
    this.equipamentoNome = '',
    this.posseAnterior = '',
    required this.antigoMchCode,
    required this.tipo,
    required this.novoSerial,
    required this.usuario,
    required this.criadoEmIso,
    this.etapas = const {},
    this.ultimoErro,
  });

  String get novoMchCode => mchCodeDoLacre(tipo, novoSerial);
  String get antigoSerial => antigoMchCode.trim().isEmpty ? '' : serialDoMchCodeLacre(antigoMchCode);
  String get linhaNota => linhaNotaTrocaLacre(
        equipamento: equipamento,
        antigoSerial: antigoSerial,
        novoSerial: novoSerial,
        tipo: tipo,
      ) +
      (precisaTransferir ? ' POSSE ${posseAnterior.trim().toUpperCase()}->$localDestino' : '');

  String get tituloNotaLivre => tituloNotaLivreLacre(novoSerial);
  String get textoNotaLivre => textoNotaLivreTroca(
        equipamento: equipamento,
        equipamentoNome: equipamentoNome,
        antigoMchCode: antigoMchCode,
        tipo: tipo,
        novoSerial: novoSerial,
        taskSeq: taskSeq,
        usuario: usuario,
        criadoEmIso: criadoEmIso,
        posseAnterior: precisaTransferir ? posseAnterior : '',
        posseNova: localDestino,
      );

  /// Local de estoque de onde sai a baixa (destino da transferência de posse).
  String get localDestino => localEstoqueLacre(tipo, usuario);
  bool get precisaTransferir => precisaTransferirPosse(posseAnterior, localDestino);

  StatusEtapaLacre status(EtapaLacre e) =>
      etapas[e] ?? (e == EtapaLacre.transferir && !precisaTransferir ? StatusEtapaLacre.ok : StatusEtapaLacre.pendente);
  bool get concluida => EtapaLacre.values.every((e) => status(e) == StatusEtapaLacre.ok);
  bool get aguardandoEscritorio => EtapaLacre.values.any((e) => status(e) == StatusEtapaLacre.aguardandoEscritorio);
  bool get comErro => EtapaLacre.values.any((e) => status(e) == StatusEtapaLacre.erro);

  TrocaLacre comEtapa(EtapaLacre e, StatusEtapaLacre s, {String? erro}) => TrocaLacre(
        id: id,
        woNo: woNo,
        taskSeq: taskSeq,
        contract: contract,
        equipamento: equipamento,
        equipamentoNome: equipamentoNome,
        posseAnterior: posseAnterior,
        antigoMchCode: antigoMchCode,
        tipo: tipo,
        novoSerial: novoSerial,
        usuario: usuario,
        criadoEmIso: criadoEmIso,
        etapas: {...etapas, e: s},
        ultimoErro: erro ?? (s == StatusEtapaLacre.ok ? null : ultimoErro),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'woNo': woNo,
        'taskSeq': taskSeq,
        'contract': contract,
        'equipamento': equipamento,
        if (equipamentoNome.isNotEmpty) 'equipamentoNome': equipamentoNome,
        if (posseAnterior.isNotEmpty) 'posseAnterior': posseAnterior,
        'antigoMchCode': antigoMchCode,
        'tipo': tipo.name,
        'novoSerial': novoSerial,
        'usuario': usuario,
        'criadoEmIso': criadoEmIso,
        'etapas': {for (final e in etapas.entries) e.key.name: e.value.name},
        if (ultimoErro != null) 'ultimoErro': ultimoErro,
      };

  factory TrocaLacre.fromJson(Map<String, dynamic> j) {
    final et = <EtapaLacre, StatusEtapaLacre>{};
    if (j['etapas'] is Map) {
      for (final e in (j['etapas'] as Map).entries) {
        final k = EtapaLacre.values.where((x) => x.name == '${e.key}');
        final v = StatusEtapaLacre.values.where((x) => x.name == '${e.value}');
        if (k.isNotEmpty && v.isNotEmpty) et[k.first] = v.first;
      }
    }
    return TrocaLacre(
      id: '${j['id'] ?? ''}',
      woNo: int.tryParse('${j['woNo'] ?? 0}') ?? 0,
      taskSeq: int.tryParse('${j['taskSeq'] ?? 0}') ?? 0,
      contract: '${j['contract'] ?? 'CGR'}',
      equipamento: '${j['equipamento'] ?? ''}',
      equipamentoNome: '${j['equipamentoNome'] ?? ''}',
      posseAnterior: '${j['posseAnterior'] ?? ''}',
      antigoMchCode: '${j['antigoMchCode'] ?? ''}',
      tipo: TipoLacre.values.firstWhere((t) => t.name == '${j['tipo']}', orElse: () => TipoLacre.meia),
      novoSerial: '${j['novoSerial'] ?? ''}',
      usuario: '${j['usuario'] ?? ''}',
      criadoEmIso: '${j['criadoEmIso'] ?? ''}',
      etapas: et,
      ultimoErro: j['ultimoErro']?.toString(),
    );
  }
}

/// Lacre ativo pendurado num equipamento.
class LacreAtivo {
  final String mchCode;
  final String partNo;
  final String serial;
  final TipoLacre? tipo;
  const LacreAtivo({required this.mchCode, required this.partNo, required this.serial, this.tipo});
}

/// Equipamento elegível para receber lacre (o objeto da tarefa ou um filho).
class EquipamentoLacre {
  final String mchCode;
  final String nome;
  final String mchType;
  final List<LacreAtivo> lacres;
  const EquipamentoLacre({required this.mchCode, required this.nome, this.mchType = '', this.lacres = const []});
}
