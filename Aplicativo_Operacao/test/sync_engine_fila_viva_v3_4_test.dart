import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:app_ifs_flutter/core/network/ifs_error.dart';
import 'package:app_ifs_flutter/core/sync/sync_engine.dart';
import 'package:app_ifs_flutter/core/sync/sync_job.dart';

/// CA-34 a CA-37 — Fila viva: recuperação no boot, sem bloqueio head-of-line
/// e dependentes em `erroRegra` recebendo o WoNo real.
class _Disco {
  String json = '[]';

  Future<List<SyncJob>> carregar() async {
    await Future<void>.delayed(Duration.zero);
    return (jsonDecode(json) as List)
        .map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
  }

  Future<void> salvar(List<SyncJob> jobs) async {
    await Future<void>.delayed(Duration.zero);
    json = jsonEncode(jobs.map((j) => j.toJson()).toList());
  }

  List<SyncJob> get jobs => (jsonDecode(json) as List)
      .map((e) => SyncJob.fromJson(Map<String, dynamic>.from(e as Map)))
      .toList();
}

SyncJob _job(String id, SyncJobTipo tipo, String alvo,
        {SyncJobStatus status = SyncJobStatus.pendente, Map<String, dynamic>? payload, String ts = '08:00:00'}) =>
    SyncJob(
      id: id,
      idempotencyKey: 'K_$id',
      tipo: tipo,
      chaveAlvo: alvo,
      descricaoHumana: id,
      payload: payload ?? const {},
      criadoEmIso: '2026-12-02T$ts',
      status: status,
    );

void main() {
  test('CA-34: sync no boot recupera job emExecucao sem ninguém chamar inicializar()', () async {
    final disco = _Disco();
    await disco.salvar([_job('A', SyncJobTipo.notaInspecaoTarefa, 'WO_1', status: SyncJobStatus.emExecucao)]);
    final executados = <String>[];
    final engine = SyncEngine(
      carregarJobs: disco.carregar,
      salvarJobs: disco.salvar,
      executarJob: (j) async => executados.add(j.id),
    );

    final res = await engine.sincronizarPendentes();

    expect(executados, ['A']);
    expect(res.okCount, 1);
    expect(disco.jobs, isEmpty);
  });

  test('CA-35: inicializar() durante sync ativo não marca job real como possivelmenteEnviado', () async {
    final disco = _Disco();
    await disco.salvar([_job('A', SyncJobTipo.criarOs, 'OFF_1')]);
    late SyncEngine engine;
    var vistoPossivelmente = false;
    engine = SyncEngine(
      carregarJobs: disco.carregar,
      salvarJobs: disco.salvar,
      executarJob: (j) async {
        await engine.inicializar(); // simula aba OS sendo montada no meio do envio
        vistoPossivelmente = disco.jobs.single.possivelmenteEnviado;
        expect(disco.jobs.single.status, SyncJobStatus.emExecucao);
      },
    );
    await engine.inicializar();

    await engine.sincronizarPendentes();

    expect(vistoPossivelmente, isFalse);
    expect(disco.jobs, isEmpty);
  });

  test('CA-36: criarOs em erroRegra não bloqueia conclusão de outra OS (sem head-of-line)', () async {
    final disco = _Disco();
    await disco.salvar([
      _job('CRIAR_X', SyncJobTipo.criarOs, 'OFF_X', ts: '08:00:00'),
      _job('FOTO_X', SyncJobTipo.fotoOs, 'OFF_X', payload: {'woNo': 0}, ts: '08:01:00'),
      _job('CONCLUIR_X', SyncJobTipo.osMovelConcluir, 'OFF_X', payload: {'woNo': 0}, ts: '08:02:00'),
      _job('CONCLUIR_Y', SyncJobTipo.osMovelConcluir, 'WO_200', payload: {'woNo': 200}, ts: '08:03:00'),
    ]);
    final executados = <String>[];
    final engine = SyncEngine(
      carregarJobs: disco.carregar,
      salvarJobs: disco.salvar,
      executarJob: (j) async {
        if (j.id == 'CRIAR_X') {
          throw const IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: 'Objeto inválido');
        }
        if ((j.payload['woNo'] ?? 0) == 0) {
          throw const IfsError(kind: IfsErrorKind.aguardandoDependencia, status: 0, message: 'Aguardando criação da OS no IFS.');
        }
        executados.add(j.id);
      },
    );

    final res = await engine.sincronizarPendentes();

    expect(executados, ['CONCLUIR_Y']);
    expect(res.interrompidoPorRede, isFalse);
    final porId = {for (final j in disco.jobs) j.id: j};
    expect(porId['CRIAR_X']!.status, SyncJobStatus.erroRegra);
    expect(porId['FOTO_X']!.status, SyncJobStatus.pendente);
    expect(porId['FOTO_X']!.tentativas, 0, reason: 'dependência não consome tentativa');
    expect(porId['CONCLUIR_X']!.status, SyncJobStatus.pendente);
    expect(porId.containsKey('CONCLUIR_Y'), isFalse);
  });

  test('CA-37: dependente em erroRegra recebe WoNo real e volta para pendente', () async {
    final disco = _Disco();
    await disco.salvar([
      _job('FOTO', SyncJobTipo.fotoOs, 'OFF_9', status: SyncJobStatus.erroRegra, payload: {'woNo': 0}),
    ]);
    final engine = SyncEngine(
      carregarJobs: disco.carregar,
      salvarJobs: disco.salvar,
      executarJob: (_) async {},
    );
    await engine.inicializar();

    await engine.atualizarJobsDependentes(
      chaveAlvoOrigem: 'OFF_9',
      novaChaveAlvo: 'WO_999',
      transformarPayload: (j) => {...j.payload, 'woNo': 999},
    );

    final foto = disco.jobs.single;
    expect(foto.status, SyncJobStatus.pendente);
    expect(foto.payload['woNo'], 999);
    expect(foto.chaveAlvo, 'WO_999');
    expect(foto.ultimoErro, isNull);
  });
}
