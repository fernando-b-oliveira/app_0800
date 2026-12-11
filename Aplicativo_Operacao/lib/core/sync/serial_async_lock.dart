import 'dart:async';

/// Lock assíncrono FIFO não-reentrante que serializa operações de leitura, mutação e gravação.
///
/// Falhas ocorridas dentro de [action] são propagadas ao respectivo chamador sem
/// envenenar nem travar a fila de execução dos próximos aguardando.
class SerialAsyncLock {
  Future<void>? _ultimo;

  Future<T> run<T>(Future<T> Function() action) {
    final anterior = _ultimo;
    final liberacao = Completer<void>();
    final meuFuture = liberacao.future;
    _ultimo = meuFuture;

    return () async {
      if (anterior != null) {
        await anterior;
      }
      try {
        return await action();
      } finally {
        if (identical(_ultimo, meuFuture)) {
          _ultimo = null;
        }
        if (!liberacao.isCompleted) {
          liberacao.complete();
        }
      }
    }();
  }
}
