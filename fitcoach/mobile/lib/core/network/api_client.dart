import 'package:dio/dio.dart';

import 'api_error.dart';
import 'session_manager.dart';

BaseOptions apiOptions(String baseUrl) => BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 20),
      receiveTimeout: const Duration(seconds: 20),
      contentType: Headers.jsonContentType,
    );

const List<String> _publicPaths = [
  'auth/login/',
  'auth/register/',
  'auth/refresh/',
  'auth/password-reset/',
  'auth/password-reset/confirm/',
];

/// Envia o token e repete uma única vez a requisição recusada com 401.
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._session, this._dio);

  final SessionManager _session;
  final Dio _dio;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    final token = _session.accessToken;
    if (token != null && !_publicPaths.contains(options.path)) {
      options.headers['Authorization'] = 'Bearer $token';
    }
    handler.next(options);
  }

  @override
  Future<void> onError(DioException err, ErrorInterceptorHandler handler) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 ||
        _publicPaths.contains(options.path) ||
        options.extra['retried'] == true) {
      return handler.next(err);
    }
    try {
      final sent = (options.headers['Authorization'] as String?)?.replaceFirst('Bearer ', '');
      final token = await _session.refresh(sent);
      if (token == null) return handler.next(err);
      options.extra['retried'] = true;
      options.headers['Authorization'] = 'Bearer $token';
      handler.resolve(await _dio.fetch<dynamic>(options));
    } on DioException catch (error) {
      handler.next(error);
    } on ApiException {
      // A renovação falhou por rede: trata como falta de conexão.
      handler.next(
        DioException(requestOptions: options, type: DioExceptionType.connectionError),
      );
    }
  }
}

/// Acesso à API. Todos os erros saem como [ApiException].
class ApiClient {
  ApiClient(this._dio);

  final Dio _dio;

  Future<dynamic> _send(
    String method,
    String path, {
    Object? data,
    Map<String, dynamic>? query,
  }) async {
    try {
      final response = await _dio.request<dynamic>(
        path,
        data: data,
        queryParameters: query,
        options: Options(method: method),
      );
      return response.data;
    } on DioException catch (error) {
      throw ApiException.fromDio(error);
    }
  }

  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _send('GET', path, query: query);

  Future<dynamic> post(String path, [Object? data]) => _send('POST', path, data: data);

  Future<dynamic> patch(String path, Object data) => _send('PATCH', path, data: data);

  Future<dynamic> delete(String path, {Object? data, Map<String, dynamic>? query}) =>
      _send('DELETE', path, data: data, query: query);

  Future<Map<String, dynamic>> getMap(String path, {Map<String, dynamic>? query}) async =>
      Map<String, dynamic>.from(await get(path, query: query) as Map);

  Future<List<Map<String, dynamic>>> getList(String path) async => _maps(await get(path));

  /// Percorre todas as páginas de uma lista paginada.
  Future<List<Map<String, dynamic>>> getAll(String path) async {
    final items = <Map<String, dynamic>>[];
    var page = 1;
    while (true) {
      final body = await getMap(path, query: {'page': page, 'page_size': 100});
      items.addAll(_maps(body['results']));
      if (body['next'] == null) return items;
      page++;
    }
  }

  List<Map<String, dynamic>> _maps(dynamic value) =>
      [for (final item in value as List) Map<String, dynamic>.from(item as Map)];
}
