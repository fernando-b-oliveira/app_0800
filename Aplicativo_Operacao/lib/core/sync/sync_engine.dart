import 'package:flutter/foundation.dart';
import '../logging/app_logger.dart';
import '../network/ifs_error.dart';
import 'serial_async_lock.dart';
import 'sync_job.dart';

class SyncEngineState {
  final List<SyncJob> jobs;
  final bool sincronizando;
  final bool bloqueadoSessao;
  final bool semRede;
  final String? ultimoAviso;

  const SyncEngineState({
    this.jobs = const [],
    this.sincronizando = false,
    this.bloqueadoSessao = false,
    this.semRede = false,
    this.ultimoAviso,
  });

  int get pendentesCount => jobs
      .where((j) => j.status == SyncJobStatus.pendente || j.status == SyncJobStatus.emExecucao)
      .length;
  int get errosRegraCount => jobs.where((j) => j.status == SyncJobStatus.erroRegra).length;
}

class SyncBatchResult {
  final int okCount;
  final int erroCount;
  final bool interrompidoPorRede;
  final bool interrompidoPorSessao;
  final List<String> erros;

  const SyncBatchResult({
    required this.okCount,
    required this.erroCount,
    required this.interrompidoPorRede,
    required this.interrompidoPorSessao,
    required this.erros,
  });
}

/// Calcula backoff exponencial determinístico (`5s -> 15s -> 45s -> 120s -> 300s`)
/// com jitter por hash de `jobId#tentativa` (sem `Random()` não determinístico).
Duration calcularBackoffExponencialSync(int tentativa, String jobId) {
  const baseSegs = [5, 15, 45, 120, 300];
  final idx = tentativa <= 1
      ? 0
      : (tentativa - 1 >= baseSegs.length ? baseSegs.length - 1 : tentativa - 1);
  final base = baseSegs[idx];
  final entrada = '$jobId#$tentativa';
  var hash = 0x811c9dc5;
  for (final code in entrada.codeUnits) {
    hash ^= code;
    hash = (hash * 0x01000193) & 0x7fffffff;
  }
  final maxJitter = base ~/ 5;
  final jitter = maxJitter > 0 ? (hash % (maxJitter * 2 + 1)) - maxJitter : 0;
  final totalSegs = (base + jitter).clamp(2, 360);
  return Duration(seconds: totalSegs);
}

/// Motor Outbox persistido, serializado por mutex, com execução pull-next,
/// fila de sucessor e recuperação/reconciliação pós-crash.
class SyncEngine {
  final Future<List<SyncJob>> Function() carregarJobs;
  final Future<void> Function(List<SyncJob> jobs) salvarJobs;
  final Future<void> Function(SyncJob job) executarJob;
  final void Function(int pendentesCount)? onPendenciasChanged;
  final void Function(SyncJob job, IfsError erro)? onJobErro;
  final bool usarBackoffExponencial;
  final int maxTentativasTransitorias;
  final DateTime Function() _agoraFn;

  final SerialAsyncLock _lock = SerialAsyncLock();
  final ValueNotifier<SyncEngineState> state = ValueNotifier(const SyncEngineState());
  bool _rodando = false;
  bool _recuperacaoPosCrashFeita = false;
  Set<String>? _alvosAtivosNoSync;

  SyncEngine({
    required this.carregarJobs,
    required this.salvarJobs,
    required this.executarJob,
    this.onPendenciasChanged,
    this.onJobErro,
    this.usarBackoffExponencial = false,
    this.maxTentativasTransitorias = 8,
    DateTime Function()? agoraFn,
  }) : _agoraFn = agoraFn ?? DateTime.now;

  void _emitirState(SyncEngineState novo) {
    state.value = novo;
    onPendenciasChanged?.call(novo.pendentesCount);
  }

  /// Carrega a outbox sob lock e restaura jobs interrompidos em `emExecucao` (`F27`).
  ///
  /// A recuperação pós-crash roda **uma única vez por processo** (instância): chamadas
  /// seguintes apenas recarregam o estado, sem tocar no job que está de fato em execução.
  /// `sincronizarPendentes` garante a recuperação mesmo que nenhuma tela chame `inicializar`.
  Future<void> inicializar() => _lock.run(_inicializarSemLock);

  Future<void> _inicializarSemLock() async {
        final atual = List<SyncJob>.from(await carregarJobs());
        if (_recuperacaoPosCrashFeita) {
          _emitirState(SyncEngineState(
            jobs: atual,
            sincronizando: _rodando,
            bloqueadoSessao: state.value.bloqueadoSessao,
            semRede: state.value.semRede,
            ultimoAviso: state.value.ultimoAviso,
          ));
          return;
        }
        _recuperacaoPosCrashFeita = true;
        var recuperados = 0;
        for (var i = 0; i < atual.length; i++) {
          if (atual[i].status == SyncJobStatus.emExecucao) {
            atual[i] = atual[i].copyWith(
              status: SyncJobStatus.pendente,
              limparIniciadoEm: true,
              possivelmenteEnviado: true,
            );
            recuperados++;
          }
        }
        if (recuperados > 0) {
          await salvarJobs(atual);
          AppLogger.i.warn(
            'SyncEngine',
            '$recuperados job(s) interrompido(s) em execução restaurado(s) com sinalizador pós-crash.',
          );
        }
        _emitirState(SyncEngineState(jobs: atual));
  }

  /// Atualiza payloads/chaveAlvo de jobs pendentes ou sucessores (ex.: após `criarOs` obter `WoNo` e `TaskSeq`).
  Future<void> atualizarJobsDependentes({
    required String chaveAlvoOrigem,
    String? novaChaveAlvo,
    required Map<String, dynamic> Function(SyncJob job) transformarPayload,
  }) =>
      _lock.run(() async {
        if (novaChaveAlvo != null && novaChaveAlvo.isNotEmpty) {
          _alvosAtivosNoSync?.add(novaChaveAlvo);
        }
        final atual = List<SyncJob>.from(await carregarJobs());
        var alterou = false;
        for (var i = 0; i < atual.length; i++) {
          var j = atual[i];
          var alterouItem = false;
          if (j.chaveAlvo == chaveAlvoOrigem && j.status == SyncJobStatus.pendente) {
            final novoPayload = transformarPayload(j);
            j = j.copyWith(
              chaveAlvo: novaChaveAlvo ?? j.chaveAlvo,
              payload: novoPayload,
            );
            alterouItem = true;
          } else if (j.chaveAlvo == chaveAlvoOrigem && j.status == SyncJobStatus.erroRegra) {
            // Dependente que falhou antes de existir o WoNo real: recebe o vínculo e volta à fila.
            j = j.copyWith(
              chaveAlvo: novaChaveAlvo ?? j.chaveAlvo,
              payload: transformarPayload(j),
              status: SyncJobStatus.pendente,
              tentativas: 0,
              limparErro: true,
              limparProximoIntento: true,
            );
            alterouItem = true;
          }
          if (j.sucessor != null && j.sucessor!.chaveAlvo == chaveAlvoOrigem) {
            final suc = j.sucessor!;
            final sucPayload = transformarPayload(suc);
            j = j.copyWith(
              sucessor: suc.copyWith(
                chaveAlvo: novaChaveAlvo ?? suc.chaveAlvo,
                payload: sucPayload,
              ),
            );
            alterouItem = true;
          }
          if (alterouItem) {
            atual[i] = j;
            alterou = true;
          }
        }
        if (alterou) {
          await salvarJobs(atual);
          _emitirState(SyncEngineState(
            jobs: atual,
            sincronizando: _rodando,
            bloqueadoSessao: state.value.bloqueadoSessao,
            semRede: state.value.semRede,
            ultimoAviso: state.value.ultimoAviso,
          ));
        }
      });

  /// Enfileira novo comando sob mutex; preserva job `emExecucao` usando `sucessor` (`F07`).
  Future<void> enfileirar(SyncJob novo) => _lock.run(() async {
        final atual = List<SyncJob>.from(await carregarJobs());
        final idx = atual.indexWhere((j) => j.idempotencyKey == novo.idempotencyKey);
        if (idx >= 0) {
          final existente = atual[idx];
          if (existente.status == SyncJobStatus.concluido) {
            return;
          }
          if (existente.status == SyncJobStatus.emExecucao) {
            atual[idx] = existente.copyWith(
              sucessor: novo.copyWith(
                status: SyncJobStatus.pendente,
                limparIniciadoEm: true,
                limparSucessor: true,
              ),
            );
          } else {
            atual[idx] = novo;
          }
        } else {
          atual.add(novo);
        }
        await salvarJobs(atual);
        _emitirState(SyncEngineState(
          jobs: atual,
          sincronizando: _rodando,
          bloqueadoSessao: state.value.bloqueadoSessao,
          semRede: state.value.semRede,
          ultimoAviso: state.value.ultimoAviso,
        ));
      });

  Future<void> reabilitarErrosRegra() => _lock.run(() async {
        final atual = await carregarJobs();
        final atualizados = atual
            .map((j) => j.status == SyncJobStatus.erroRegra
                ? j.copyWith(
                    status: SyncJobStatus.pendente,
                    tentativas: 0,
                    limparErro: true,
                    limparProximoIntento: true,
                  )
                : j)
            .toList();
        await salvarJobs(atualizados);
        _emitirState(SyncEngineState(
          jobs: atualizados,
          sincronizando: _rodando,
          bloqueadoSessao: state.value.bloqueadoSessao,
          semRede: state.value.semRede,
        ));
      });

  Future<void> removerPorAlvo(String chaveAlvo) => _lock.run(() async {
        final atual = await carregarJobs();
        final filtrados = atual.where((j) => j.chaveAlvo != chaveAlvo).toList();
        await salvarJobs(filtrados);
        _emitirState(SyncEngineState(
          jobs: filtrados,
          sincronizando: _rodando,
          bloqueadoSessao: state.value.bloqueadoSessao,
          semRede: state.value.semRede,
        ));
      });

  /// Sincroniza jobs em modo pull-next sob mutex sem manter snapshot obsoleto (`F04`).
  Future<SyncBatchResult> sincronizarPendentes({
    String? filtrarChaveAlvo,
    bool ignorarBackoff = false,
  }) async {
    if (_rodando) {
      return const SyncBatchResult(
        okCount: 0,
        erroCount: 0,
        interrompidoPorRede: false,
        interrompidoPorSessao: false,
        erros: ['Sincronização já em andamento.'],
      );
    }
    _rodando = true;
    _alvosAtivosNoSync = filtrarChaveAlvo == null ? null : <String>{filtrarChaveAlvo};
    var okCount = 0;
    var erroCount = 0;
    var porRede = false;
    var porSessao = false;
    final erros = <String>[];
    final idsFalhosNoLote = <String>{};

    try {
      if (!_recuperacaoPosCrashFeita) {
        await _lock.run(_inicializarSemLock);
      }
      while (true) {
        final job = await _lock.run<SyncJob?>(() async {
          final atual = List<SyncJob>.from(await carregarJobs());
          final agora = _agoraFn();
          final elegiveis = atual
              .where((j) {
                if (j.status != SyncJobStatus.pendente) return false;
                if (idsFalhosNoLote.contains(j.id)) return false;
                if (_alvosAtivosNoSync != null && !_alvosAtivosNoSync!.contains(j.chaveAlvo)) return false;
                if (usarBackoffExponencial && !ignorarBackoff && j.proximoIntentoIso != null) {
                  final proxDt = DateTime.tryParse(j.proximoIntentoIso!);
                  if (proxDt != null && proxDt.isAfter(agora)) {
                    return false;
                  }
                }
                return true;
              })
              .toList()
            ..sort((a, b) {
              final cp = a.tipo.prioridadeDependencia.compareTo(b.tipo.prioridadeDependencia);
              return cp != 0 ? cp : a.criadoEmIso.compareTo(b.criadoEmIso);
            });
          if (elegiveis.isEmpty) {
            return null;
          }
          final prox = elegiveis.first;
          final emExec = prox.copyWith(
            status: SyncJobStatus.emExecucao,
            iniciadoEmIso: agora.toIso8601String(),
            limparProximoIntento: true,
          );
          final idx = atual.indexWhere((x) => x.id == prox.id);
          if (idx >= 0) {
            atual[idx] = emExec;
          }
          await salvarJobs(atual);
          _emitirState(SyncEngineState(
            jobs: atual,
            sincronizando: true,
            bloqueadoSessao: porSessao,
            semRede: porRede,
            ultimoAviso: erros.isNotEmpty ? erros.first : null,
          ));
          return emExec;
        });

        if (job == null) break;

        try {
          await executarJob(job);
          okCount++;
          await _lock.run(() async {
            final atual = List<SyncJob>.from(await carregarJobs());
            final idx = atual.indexWhere((x) => x.id == job.id);
            if (idx >= 0) {
              final suc = atual[idx].sucessor;
              if (suc != null) {
                atual[idx] = suc.copyWith(
                  tentativas: 0,
                  status: SyncJobStatus.pendente,
                  limparErro: true,
                  limparIniciadoEm: true,
                  possivelmenteEnviado: false,
                  limparSucessor: true,
                );
              } else {
                atual.removeAt(idx);
              }
              await salvarJobs(atual);
            }
          });
        } catch (e) {
          final classificado = e is IfsError
              ? e
              : classificarErroIfs(status: 0, erro: e.toString(), endpoint: job.tipo.name);

          AppLogger.i.warn(
            'SyncEngine',
            'Falha ao sincronizar job ${job.tipo.name} (${job.chaveAlvo})',
            erro: classificado.message,
          );

          if (classificado.kind == IfsErrorKind.aguardandoDependencia) {
            // Não bloqueia a fila (head-of-line): pula só este job neste lote.
            idsFalhosNoLote.add(job.id);
            await _lock.run(() async {
              final atual = List<SyncJob>.from(await carregarJobs());
              final idx = atual.indexWhere((x) => x.id == job.id);
              if (idx >= 0) {
                atual[idx] = atual[idx].copyWith(
                  status: SyncJobStatus.pendente,
                  limparIniciadoEm: true,
                  ultimoErro: classificado.mensagemAmigavel,
                );
                await salvarJobs(atual);
              }
            });
            continue;
          }

          final ehSessao = classificado.kind == IfsErrorKind.sessionExpired;
          final ehRedeOuServidor = classificado.kind == IfsErrorKind.offline ||
              classificado.kind == IfsErrorKind.server5xx;
          final ehTls = classificado.kind == IfsErrorKind.tls;

          if (ehSessao || ehRedeOuServidor || ehTls) {
            var moveuDlq = false;
            await _lock.run(() async {
              final atual = List<SyncJob>.from(await carregarJobs());
              final idx = atual.indexWhere((x) => x.id == job.id);
              if (idx >= 0) {
                final cur = atual[idx];
                final marcarPossivelmente =
                    cur.possivelmenteEnviado || (cur.tipo.ehJobCriacao && ehRedeOuServidor);
                if (!ehSessao && usarBackoffExponencial) {
                  final proxTent = cur.tentativas + 1;
                  if (proxTent >= maxTentativasTransitorias) {
                    moveuDlq = true;
                    atual[idx] = cur.copyWith(
                      tentativas: proxTent,
                      status: SyncJobStatus.erroRegra,
                      limparIniciadoEm: true,
                      limparProximoIntento: true,
                      possivelmenteEnviado: marcarPossivelmente,
                      ultimoErro: 'DLQ ($proxTent tentativas): ${classificado.mensagemAmigavel}',
                    );
                  } else {
                    final proxDt = _agoraFn().add(calcularBackoffExponencialSync(proxTent, cur.id));
                    atual[idx] = cur.copyWith(
                      tentativas: proxTent,
                      status: SyncJobStatus.pendente,
                      limparIniciadoEm: true,
                      proximoIntentoIso: proxDt.toIso8601String(),
                      possivelmenteEnviado: marcarPossivelmente,
                      ultimoErro: classificado.mensagemAmigavel,
                    );
                  }
                } else {
                  atual[idx] = cur.copyWith(
                    status: SyncJobStatus.pendente,
                    limparIniciadoEm: true,
                    possivelmenteEnviado: marcarPossivelmente,
                    ultimoErro: classificado.mensagemAmigavel,
                  );
                }
                await salvarJobs(atual);
              }
            });

            if (ehSessao) {
              porSessao = true;
              erros.add(classificado.mensagemAmigavel);
              onJobErro?.call(job, classificado);
              break;
            }
            if (moveuDlq) {
              erroCount++;
              idsFalhosNoLote.add(job.id);
              erros.add('${job.descricaoHumana}: ${classificado.mensagemAmigavel}');
              onJobErro?.call(job, classificado);
              continue;
            }
            porRede = ehRedeOuServidor;
            erros.add(classificado.mensagemAmigavel);
            if (ehTls) {
              onJobErro?.call(job, classificado);
            }
            break;
          }

          erroCount++;
          idsFalhosNoLote.add(job.id);
          erros.add('${job.descricaoHumana}: ${classificado.mensagemAmigavel}');
          var notificarErro = classificado.kind == IfsErrorKind.businessRule400;
          await _lock.run(() async {
            final atual = List<SyncJob>.from(await carregarJobs());
            final idx = atual.indexWhere((x) => x.id == job.id);
            if (idx >= 0) {
              final cur = atual[idx];
              if (classificado.kind == IfsErrorKind.businessRule400 && cur.sucessor != null) {
                atual[idx] = cur.sucessor!.copyWith(
                  tentativas: 0,
                  status: SyncJobStatus.pendente,
                  limparErro: true,
                  limparIniciadoEm: true,
                  limparProximoIntento: true,
                  possivelmenteEnviado: false,
                  limparSucessor: true,
                );
              } else {
                final proxTent = cur.tentativas + 1;
                final dlqPorTentativas = usarBackoffExponencial && proxTent >= maxTentativasTransitorias;
                final virouErroRegra = classificado.kind == IfsErrorKind.businessRule400 || dlqPorTentativas;
                if (dlqPorTentativas) notificarErro = true;
                final proxDtIso = (!virouErroRegra && usarBackoffExponencial)
                    ? _agoraFn().add(calcularBackoffExponencialSync(proxTent, cur.id)).toIso8601String()
                    : null;
                atual[idx] = cur.copyWith(
                  tentativas: proxTent,
                  status: virouErroRegra ? SyncJobStatus.erroRegra : SyncJobStatus.pendente,
                  limparIniciadoEm: true,
                  proximoIntentoIso: proxDtIso,
                  limparProximoIntento: proxDtIso == null,
                  ultimoErro: dlqPorTentativas
                      ? 'DLQ ($proxTent tentativas): ${classificado.mensagemAmigavel}'
                      : classificado.mensagemAmigavel,
                );
              }
              await salvarJobs(atual);
            }
          });
          if (notificarErro) {
            onJobErro?.call(job, classificado);
          }
        }
      }

      await _lock.run(() async {
        final fim = List<SyncJob>.from(await carregarJobs());
        _rodando = false;
        _alvosAtivosNoSync = null;
        _emitirState(SyncEngineState(
          jobs: fim,
          sincronizando: false,
          bloqueadoSessao: porSessao,
          semRede: porRede,
          ultimoAviso: erros.isNotEmpty ? erros.first : null,
        ));
      });

      return SyncBatchResult(
        okCount: okCount,
        erroCount: erroCount,
        interrompidoPorRede: porRede,
        interrompidoPorSessao: porSessao,
        erros: erros,
      );
    } finally {
      _alvosAtivosNoSync = null;
      _rodando = false;
    }
  }
}
