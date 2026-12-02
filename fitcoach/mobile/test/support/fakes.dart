import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:fitcoach/core/network/session_manager.dart';

typedef FakeReply = (int status, Object? body);
typedef FakeHandler = FutureOr<FakeReply> Function(RequestOptions options);

/// Substitui a rede: responde o que o teste mandar e guarda as requisições.
class FakeAdapter implements HttpClientAdapter {
  FakeAdapter(this.handler);

  FakeHandler handler;
  final List<RequestOptions> requests = [];

  List<String> get calls => [for (final item in requests) '${item.method} ${item.path}'];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final (status, body) = await handler(options);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: body == null
          ? const {}
          : {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
    );
  }

  @override
  void close({bool force = false}) {}
}

Dio fakeDio(FakeAdapter adapter) =>
    Dio(BaseOptions(baseUrl: 'http://api.test/api/v1/', contentType: Headers.jsonContentType))
      ..httpClientAdapter = adapter;

/// Corpo de erro no formato do backend.
Map<String, dynamic> errorBody(String code, [Map<String, dynamic>? details]) => {
      'error': {'code': code, 'message': code, 'details': details},
    };

class MemoryStore implements KeyValueStore {
  final Map<String, String> values = {};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    values.remove(key);
  }
}
