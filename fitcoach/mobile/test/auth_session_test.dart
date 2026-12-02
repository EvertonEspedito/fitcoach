import 'package:dio/dio.dart';
import 'package:fitcoach/core/network/api_client.dart';
import 'package:fitcoach/core/network/api_error.dart';
import 'package:fitcoach/core/network/session_manager.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  late MemoryStore storage;
  late FakeAdapter refreshAdapter;
  late FakeAdapter apiAdapter;
  late SessionManager session;
  late ApiClient api;
  var expired = false;

  setUp(() async {
    expired = false;
    storage = MemoryStore();
    refreshAdapter =
        FakeAdapter((_) => (200, {'access': 'novo', 'refresh': 'r2'}));
    apiAdapter = FakeAdapter(
      (options) => options.headers['Authorization'] == 'Bearer novo'
          ? (200, {'ok': true})
          : (401, errorBody('token_not_valid')),
    );
    session = SessionManager(storage, fakeDio(refreshAdapter))
      ..onExpired = () => expired = true;
    await session.start(access: 'velho', refresh: 'r1', user: {'id': 'u'});
    final dio = fakeDio(apiAdapter);
    dio.interceptors.add(AuthInterceptor(session, dio));
    api = ApiClient(dio);
  });

  test('renova o acesso uma vez para pedidos simultâneos', () async {
    final results = await Future.wait([api.getMap('profile/'), api.getMap('account/')]);

    expect(results, everyElement({'ok': true}));
    expect(refreshAdapter.requests, hasLength(1));
    expect(session.refreshToken, 'r2');
  });

  test('renovação recusada encerra a sessão', () async {
    refreshAdapter.handler = (_) => (401, errorBody('token_not_valid'));

    await expectLater(api.getMap('profile/'), throwsA(isA<ApiException>()));

    expect(expired, isTrue);
    expect(storage.values, isEmpty);
  });

  test('falha de rede na renovação mantém a sessão', () async {
    refreshAdapter.handler = (options) =>
        throw DioException.connectionError(requestOptions: options, reason: 'offline');

    await expectLater(
      api.getMap('profile/'),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'offline')),
    );

    expect(expired, isFalse);
    expect(session.refreshToken, 'r1');
  });

  test('o login não leva o token anterior', () async {
    apiAdapter.handler = (_) => (200, {'ok': true});

    await api.post('auth/login/', {'email': 'a@b.com', 'password': 'x'});

    expect(apiAdapter.requests.single.headers['Authorization'], isNull);
  });

  test('a sessão guardada é recuperada', () async {
    final restored = SessionManager(storage, fakeDio(refreshAdapter));

    expect(await restored.load(), {'id': 'u'});
    expect(restored.accessToken, 'velho');
  });
}
