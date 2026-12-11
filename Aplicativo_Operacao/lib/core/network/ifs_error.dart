enum IfsErrorKind {
  offline,
  tls,
  sessionExpired,
  forbidden403,
  businessRule400,
  etagConflict412,
  notFound404,
  server5xx,

  /// Job depende de outro ainda não concluído (ex.: foto/ponto aguardando `WoNo` de `criarOs`).
  /// A `SyncEngine` pula o job no lote atual sem interromper a fila nem somar tentativa.
  aguardandoDependencia,
  unknown,
}

extension IfsErrorKindX on IfsErrorKind {
  /// Erros em que tentar outros endpoints OData alternativos não ajuda (deve parar ou enfileirar).
  bool get abortaCascata =>
      this == IfsErrorKind.offline ||
      this == IfsErrorKind.tls ||
      this == IfsErrorKind.sessionExpired ||
      this == IfsErrorKind.businessRule400;

  /// Erros estruturais onde faz sentido tentar uma projeção alternativa compatível.
  bool get permiteFallbackProjeccao =>
      this == IfsErrorKind.forbidden403 ||
      this == IfsErrorKind.notFound404 ||
      this == IfsErrorKind.server5xx;
}

class IfsError implements Exception {
  final IfsErrorKind kind;
  final int status;
  final String endpoint;
  final String message;

  const IfsError({
    required this.kind,
    required this.status,
    required this.message,
    this.endpoint = '',
  });

  bool get abortaCascata => kind.abortaCascata;

  String get mensagemAmigavel {
    switch (kind) {
      case IfsErrorKind.offline:
        return 'Sem comunicação com o servidor IFS10 ($message). Dados salvos localmente.';
      case IfsErrorKind.tls:
        return 'Rede bloqueando conexão segura TLS — troque para 4G ou verifique o Wi-Fi.';
      case IfsErrorKind.sessionExpired:
        return 'Sessão IFS10 expirada. Faça login novamente para continuar enviando.';
      case IfsErrorKind.forbidden403:
        return 'Sem permissão no endpoint ($status): $message';
      case IfsErrorKind.businessRule400:
        return 'Regra do IFS10 recusou os dados: $message';
      case IfsErrorKind.etagConflict412:
        return 'Registro atualizado por outro processo no IFS10 (ETag 412).';
      case IfsErrorKind.notFound404:
        return 'Registro ou endpoint não encontrado (404): $message';
      case IfsErrorKind.server5xx:
        return 'Instabilidade no servidor IFS10 (HTTP $status): $message';
      case IfsErrorKind.aguardandoDependencia:
        return 'Aguardando etapa anterior ser confirmada no IFS10 ($message).';
      case IfsErrorKind.unknown:
        return message;
    }
  }

  @override
  String toString() => mensagemAmigavel;
}

IfsError classificarErroIfs({
  required int status,
  String erro = '',
  String contentType = '',
  String endpoint = '',
}) {
  final msg = erro.trim().isNotEmpty ? erro.trim() : (status > 0 ? 'HTTP $status' : 'Falha de rede');
  final lowerMsg = msg.toLowerCase();
  final lowerType = contentType.toLowerCase();

  if (status == 401 ||
      (status == 200 && lowerType.contains('text/html')) ||
      lowerMsg.contains('sessão expirada') ||
      lowerMsg.contains('sessão ifs10 expirada') ||
      lowerMsg.contains('redirecionado para login') ||
      lowerMsg.contains('cookie inválido') ||
      lowerMsg.contains('http 401')) {
    return IfsError(kind: IfsErrorKind.sessionExpired, status: status == 0 ? 401 : status, message: msg, endpoint: endpoint);
  }
  if (status == 403 || lowerMsg.contains('http 403') || lowerMsg.contains('se_unauthorized')) {
    return IfsError(kind: IfsErrorKind.forbidden403, status: 403, message: msg, endpoint: endpoint);
  }
  if (status == 412 || lowerMsg.contains('http 412') || lowerMsg.contains('etag')) {
    return IfsError(kind: IfsErrorKind.etagConflict412, status: 412, message: msg, endpoint: endpoint);
  }
  if (status == 404 || lowerMsg.contains('http 404')) {
    return IfsError(kind: IfsErrorKind.notFound404, status: 404, message: msg, endpoint: endpoint);
  }
  if (status == 400 || status == 422 || lowerMsg.contains('http 400')) {
    return IfsError(kind: IfsErrorKind.businessRule400, status: status == 0 ? 400 : status, message: msg, endpoint: endpoint);
  }
  if ((status >= 500 && status < 600) || lowerMsg.contains('http 50')) {
    return IfsError(kind: IfsErrorKind.server5xx, status: status == 0 ? 500 : status, message: msg, endpoint: endpoint);
  }
  // Erros puramente locais (arquivo removido/vazio ou desserialização) não bloqueiam a fila como offline.
  if (status == 0 &&
      (lowerMsg.contains('filesystemexception') ||
          lowerMsg.contains('pathnotfoundexception') ||
          lowerMsg.contains('arquivo de imagem vazio') ||
          lowerMsg.contains('arquivo local') ||
          lowerMsg.contains('formatexception') ||
          lowerMsg.contains('jsonunsupportedobjecterror') ||
          lowerMsg.contains('typeerror'))) {
    return IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: msg, endpoint: endpoint);
  }
  // Exceções encapsuladas após cascata (status == 0) com erro de permissão/regra/recurso do IFS10
  // não devem ser mascaradas como falha de rede offline.
  if (status == 0) {
    if (lowerMsg.contains('insufficient privileges') ||
        lowerMsg.contains('privilégios insuficientes') ||
        lowerMsg.contains('privilegios insuficientes') ||
        lowerMsg.contains('not authorized')) {
      return IfsError(kind: IfsErrorKind.forbidden403, status: 403, message: msg, endpoint: endpoint);
    }
    if (lowerMsg.contains('ora-20') ||
        lowerMsg.contains('nostatuschgallow') ||
        lowerMsg.contains('not allowed to change') ||
        lowerMsg.contains('can not be mapped as a property') ||
        lowerMsg.contains('property_not_in_type') ||
        lowerMsg.contains('has the not-allowed value')) {
      return IfsError(kind: IfsErrorKind.businessRule400, status: 400, message: msg, endpoint: endpoint);
    }
    if ((lowerMsg.contains('odp_resource_notfound') ||
            lowerMsg.contains('resource not found') ||
            lowerMsg.contains('cannot find entityset')) &&
        !lowerMsg.contains('socketexception') &&
        !lowerMsg.contains('failed host lookup') &&
        !lowerMsg.contains('timed out')) {
      return IfsError(kind: IfsErrorKind.notFound404, status: 404, message: msg, endpoint: endpoint);
    }
    if (lowerMsg.contains('database error occurred')) {
      return IfsError(kind: IfsErrorKind.server5xx, status: 500, message: msg, endpoint: endpoint);
    }
  }
  // Classificação TLS deve preceder `offline` (mensagens como HandshakeException podem conter "connection").
  if (lowerMsg.contains('handshakeexception') ||
      lowerMsg.contains('tlsexception') ||
      lowerMsg.contains('certificateexception') ||
      lowerMsg.contains('certificate_verify_failed') ||
      lowerMsg.contains('badcertificate') ||
      lowerMsg.contains('bad certificate') ||
      lowerMsg.contains('conexão segura tls')) {
    return IfsError(kind: IfsErrorKind.tls, status: 0, message: msg, endpoint: endpoint);
  }
  if (status == 0 ||
      lowerMsg.contains('socketexception') ||
      lowerMsg.contains('timed out') ||
      lowerMsg.contains('connection') ||
      lowerMsg.contains('failed host lookup') ||
      lowerMsg.contains('sem conexão') ||
      lowerMsg.contains('sem comunicação')) {
    return IfsError(kind: IfsErrorKind.offline, status: 0, message: msg, endpoint: endpoint);
  }
  return IfsError(kind: IfsErrorKind.unknown, status: status, message: msg, endpoint: endpoint);
}

/// Retorna true quando o erro indica ausência de rede, sessão expirada ou HTTP 5xx,
/// permitindo enfileirar a operação no `SyncEngine` sem perder dados de campo.
bool erroRecuperavelOffline(Object e) {
  final cls = e is IfsError ? e : classificarErroIfs(status: 0, erro: e.toString());
  return cls.kind == IfsErrorKind.offline ||
      cls.kind == IfsErrorKind.sessionExpired ||
      cls.kind == IfsErrorKind.server5xx;
}
