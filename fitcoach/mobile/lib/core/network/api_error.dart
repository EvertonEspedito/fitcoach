import 'package:dio/dio.dart';

/// Erro no formato {"error": {"code", "message", "details"}} do backend.
class ApiException implements Exception {
  const ApiException({this.status, required this.code, required this.message, this.details});

  factory ApiException.fromDio(DioException error) {
    final response = error.response;
    if (response == null) {
      return const ApiException(
        code: 'offline',
        message: 'Sem conexão com o servidor.',
      );
    }
    final body = response.data;
    final info = body is Map ? body['error'] : null;
    if (info is Map) {
      final details = info['details'];
      return ApiException(
        status: response.statusCode,
        code: '${info['code']}',
        message: '${info['message']}',
        details: details is Map ? Map<String, dynamic>.from(details) : null,
      );
    }
    return ApiException(
      status: response.statusCode,
      code: 'server_error',
      message: 'O servidor respondeu com erro (${response.statusCode}).',
    );
  }

  final int? status;
  final String code;
  final String message;
  final Map<String, dynamic>? details;

  /// Falhas que podem passar sozinhas: o registro continua pendente.
  bool get isTransient {
    final value = status;
    return value == null || value >= 500 || value == 401 || value == 408 || value == 429;
  }

  /// Mensagem com os erros de cada campo, quando houver.
  String get userMessage {
    if (code != 'validation_error' || details == null) return message;
    final lines = details!.values.map(_flatten).where((text) => text.isNotEmpty);
    return lines.isEmpty ? message : lines.join('\n');
  }

  static String _flatten(dynamic value) {
    if (value is List) return value.map(_flatten).where((t) => t.isNotEmpty).join(' ');
    if (value is Map) return value.values.map(_flatten).where((t) => t.isNotEmpty).join(' ');
    return '$value';
  }

  @override
  String toString() => 'ApiException($status, $code)';
}
