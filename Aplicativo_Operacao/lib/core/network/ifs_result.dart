import 'ifs_error.dart';

/// Resposta HTTP/OData tipada retornada pelas requisições ao servidor IFS10.
class IfsResponse<T> {
  final int statusCode;
  final T data;
  final Map<String, dynamic>? json;
  final String rawText;
  final int elapsedMs;
  final String endpoint;

  const IfsResponse({
    required this.statusCode,
    required this.data,
    this.json,
    this.rawText = '',
    this.elapsedMs = 0,
    this.endpoint = '',
  });
}

/// Contrato tipado de resultado remoto (`Ok` ou `Err` com [IfsError]).
sealed class Result<T> {
  const Result();

  bool get isOk => this is Ok<T>;
  bool get isErr => this is Err<T>;

  T? get valueOrNull => switch (this) {
        Ok<T>(value: final v) => v,
        Err<T>() => null,
      };

  IfsError? get errorOrNull => switch (this) {
        Ok<T>() => null,
        Err<T>(error: final e) => e,
      };

  R fold<R>({
    required R Function(T value) ok,
    required R Function(IfsError error) err,
  }) =>
      switch (this) {
        Ok<T>(value: final v) => ok(v),
        Err<T>(error: final e) => err(e),
      };
}

final class Ok<T> extends Result<T> {
  final T value;
  const Ok(this.value);
}

final class Err<T> extends Result<T> {
  final IfsError error;
  const Err(this.error);
}
