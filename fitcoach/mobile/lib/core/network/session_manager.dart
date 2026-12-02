import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'api_error.dart';

/// Armazenamento de chave e valor, substituível nos testes.
abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Keychain no iOS e armazenamento cifrado no Android.
class SecureKeyValueStore implements KeyValueStore {
  const SecureKeyValueStore([this._storage = const FlutterSecureStorage()]);

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Guarda os tokens e renova o acesso, uma renovação por vez.
class SessionManager {
  SessionManager(this._store, this._dio);

  static const _key = 'fitcoach.session';

  final KeyValueStore _store;

  /// Cliente sem o interceptador de autenticação, usado só para renovar.
  final Dio _dio;

  String? _access;
  String? _refresh;
  Map<String, dynamic>? _user;
  Future<String?>? _renewing;

  /// Chamado quando o servidor recusa a renovação. Os dados locais ficam.
  void Function()? onExpired;

  String? get accessToken => _access;
  String? get refreshToken => _refresh;
  Map<String, dynamic>? get user => _user;

  Future<Map<String, dynamic>?> load() async {
    try {
      final raw = await _store.read(_key);
      if (raw == null) return null;
      final data = jsonDecode(raw) as Map<String, dynamic>;
      _access = data['access'] as String?;
      _refresh = data['refresh'] as String?;
      _user = data['user'] as Map<String, dynamic>?;
    } catch (_) {
      // Conteúdo ilegível (por exemplo, restaurado de backup): pede novo login.
      await clear();
    }
    return _refresh == null ? null : _user;
  }

  Future<void> start({
    required String access,
    required String refresh,
    required Map<String, dynamic> user,
  }) async {
    _access = access;
    _refresh = refresh;
    _user = user;
    await _persist();
  }

  Future<void> updateTokens(String access, String refresh) async {
    _access = access;
    _refresh = refresh;
    await _persist();
  }

  Future<void> updateUser(Map<String, dynamic> user) async {
    _user = user;
    await _persist();
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    _user = null;
    await _store.delete(_key);
  }

  Future<void> _persist() => _store.write(
        _key,
        jsonEncode({'access': _access, 'refresh': _refresh, 'user': _user}),
      );

  /// Devolve um token válido, ou null se a sessão terminou.
  /// Falhas de rede lançam [ApiException] e mantêm a sessão.
  Future<String?> refresh(String? failedToken) {
    // Outra requisição já renovou enquanto esta falhava.
    if (_access != null && _access != failedToken) return Future.value(_access);
    return _renewing ??= _renew().whenComplete(() => _renewing = null);
  }

  Future<String?> _renew() async {
    final current = _refresh;
    if (current == null) return null;
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        'auth/refresh/',
        data: {'refresh': current},
      );
      // Saiu da conta durante a renovação: não recria a sessão.
      if (_refresh != current) return null;
      final body = response.data!;
      await updateTokens(body['access'] as String, body['refresh'] as String);
      return _access;
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (status == 400 || status == 401) {
        // Os tokens foram trocados durante a espera (ex.: nova senha).
        if (_refresh != current) return _access;
        await clear();
        onExpired?.call();
        return null;
      }
      throw ApiException.fromDio(error);
    }
  }
}
