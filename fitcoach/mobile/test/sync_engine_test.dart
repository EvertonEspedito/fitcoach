import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:fitcoach/core/db/database.dart';
import 'package:fitcoach/core/network/api_client.dart';
import 'package:fitcoach/core/network/api_error.dart';
import 'package:fitcoach/core/sync/collections.dart';
import 'package:fitcoach/core/sync/record_store.dart';
import 'package:fitcoach/core/sync/sync_engine.dart';
import 'package:fitcoach/domain/session_logic.dart';
import 'package:fitcoach/domain/workout.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fakes.dart';

void main() {
  late AppDatabase database;
  late RecordStore store;
  late FakeAdapter adapter;
  late SyncEngine engine;

  setUp(() {
    database = AppDatabase(NativeDatabase.memory());
    store = RecordStore(database, 'user-1');
    adapter = FakeAdapter((options) => (500, errorBody('unexpected')));
    engine = SyncEngine(ApiClient(fakeDio(adapter)), store);
  });

  tearDown(() => database.close());

  Map<String, dynamic> workout([String name = 'A']) => Workout(id: 'w1', name: name).toJson();

  Map<String, dynamic> server(String name, int version) =>
      {...workout(name), 'version': version};

  Future<LocalRecord?> stored() => store.find(Collections.workouts, 'w1');

  /// Registro já conhecido pelo servidor, com alteração local pendente.
  Future<void> seedEdited() async {
    await store.put(
      LocalRecord(
        collection: Collections.workouts,
        id: 'w1',
        data: workout(),
        version: 1,
        status: SyncStatus.synced,
      ),
    );
    await store.save(Collections.workouts, workout('Minha'));
  }

  test('sem conexão o registro continua pendente', () async {
    await store.save(Collections.workouts, workout());
    adapter.handler = (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'offline',
        );

    await expectLater(engine.push(), throwsA(isA<ApiException>()));

    expect((await stored())!.status, SyncStatus.pendingCreate);
  });

  test('criação confirmada fica sincronizada e não é reenviada', () async {
    await store.save(Collections.workouts, workout());
    adapter.handler = (options) => (201, server('A', 1));

    await engine.push();
    await engine.push();

    expect(adapter.calls, ['POST workouts/']);
    final record = (await stored())!;
    expect((record.status, record.version), (SyncStatus.synced, 1));
  });

  test('resposta perdida não duplica: o id repetido vira atualização', () async {
    await store.save(Collections.workouts, workout());
    adapter.handler = (options) => switch (options.method) {
          'POST' => (409, errorBody('id_conflict')),
          'GET' => (200, server('A', 1)),
          _ => (200, server('A', 2)),
        };

    await engine.push();

    expect(
      adapter.calls,
      ['POST workouts/', 'GET workouts/w1/', 'PATCH workouts/w1/'],
    );
    expect((await stored())!.status, SyncStatus.synced);
  });

  test('conflito preserva as duas versões até a escolha', () async {
    await seedEdited();
    adapter.handler = (options) => options.method == 'PATCH'
        ? (409, errorBody('version_conflict'))
        : (200, server('Do servidor', 5));

    await engine.push();

    var record = (await stored())!;
    expect(record.status, SyncStatus.conflict);
    expect(record.data['name'], 'Minha');
    expect(record.serverData!['name'], 'Do servidor');

    await engine.resolve(record, keepLocal: true);
    record = (await stored())!;
    expect((record.status, record.version), (SyncStatus.pendingUpdate, 5));
  });

  test('usar a versão do servidor substitui a local', () async {
    await seedEdited();
    adapter.handler = (options) => options.method == 'PATCH'
        ? (409, errorBody('version_conflict'))
        : (200, server('Do servidor', 5));
    await engine.push();

    await engine.resolve((await stored())!, keepLocal: false);

    final record = (await stored())!;
    expect(record.data['name'], 'Do servidor');
    expect(record.status, SyncStatus.synced);
  });

  test('edição feita durante o envio não se perde', () async {
    await store.save(Collections.workouts, workout());
    adapter.handler = (options) async {
      await store.save(Collections.workouts, workout('Nova'));
      return (201, server('A', 1));
    };

    await engine.push();

    final record = (await stored())!;
    expect((record.status, record.version), (SyncStatus.pendingUpdate, 1));
    expect(record.data['name'], 'Nova');
  });

  test('treino em andamento não é enviado', () async {
    final session = startSession(DateTime.utc(2026, 3, 11));
    await store.save(Collections.sessions, session.toJson());

    await engine.push();

    expect(adapter.requests, isEmpty);
  });

  test('recusa do servidor marca erro e mantém os dados', () async {
    await store.save(Collections.workouts, workout());
    adapter.handler = (options) => (400, errorBody('validation_error'));

    await engine.push();

    final record = (await stored())!;
    expect(record.status, SyncStatus.error);
    expect(record.data['name'], 'A');
  });

  test('baixar não sobrescreve pendências e remove o que sumiu', () async {
    await seedEdited();
    await store.put(
      LocalRecord(
        collection: Collections.workouts,
        id: 'antigo',
        data: {...workout(), 'id': 'antigo'},
        version: 1,
        status: SyncStatus.synced,
      ),
    );
    adapter.handler = (options) => options.path == 'progress/history/'
        ? (200, {'weight': <Object>[]})
        : (
            200,
            {
              'results': options.path == 'workouts/' ? [server('Remota', 9)] : <Object>[],
              'next': null,
            },
          );

    await engine.pull();

    expect((await stored())!.data['name'], 'Minha');
    expect(await store.find(Collections.workouts, 'antigo'), isNull);
  });

  test('troca de conta interrompe antes de enviar', () async {
    await store.save(Collections.workouts, workout());
    final stale = SyncEngine(engine.api, store, isCurrent: () => false);

    await expectLater(stale.push(), throwsA(isA<ApiException>()));

    expect(adapter.requests, isEmpty);
  });

  test('cada usuário vê apenas os próprios registros', () async {
    await store.save(Collections.workouts, workout());

    expect(await RecordStore(database, 'user-2').all(), isEmpty);
  });
}
