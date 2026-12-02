import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/config.dart';
import 'core/db/database.dart';
import 'core/network/api_client.dart';
import 'core/network/api_error.dart';
import 'core/network/session_manager.dart';
import 'core/sync/collections.dart';
import 'core/sync/record_store.dart';
import 'core/sync/sync_engine.dart';
import 'data/remote.dart';
import 'domain/exercise.dart';
import 'domain/measurement.dart';
import 'domain/metrics.dart';
import 'domain/session.dart';
import 'domain/workout.dart';
import 'features/auth/auth_controller.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final database = AppDatabase.defaults();
  ref.onDispose(database.close);
  return database;
});

final keyValueStoreProvider = Provider<KeyValueStore>((ref) => const SecureKeyValueStore());

final sessionManagerProvider = Provider<SessionManager>(
  (ref) => SessionManager(ref.watch(keyValueStoreProvider), Dio(apiOptions(apiBaseUrl))),
);

final apiProvider = Provider<ApiClient>((ref) {
  final dio = Dio(apiOptions(apiBaseUrl));
  dio.interceptors.add(AuthInterceptor(ref.watch(sessionManagerProvider), dio));
  ref.onDispose(dio.close);
  return ApiClient(dio);
});

final authProvider = NotifierProvider<AuthController, AuthState>(AuthController.new);

final userIdProvider = Provider<String>(
  (ref) => ref.watch(authProvider.select((state) => state.userId)) ?? '',
);

final recordStoreProvider = Provider<RecordStore>(
  (ref) => RecordStore(ref.watch(databaseProvider), ref.watch(userIdProvider)),
);

final catalogProvider = StreamProvider<Catalog>(
  (ref) => ref.watch(databaseProvider).watchCache(catalogCacheName).map(
        (raw) => raw == null
            ? Catalog.empty()
            : Catalog.fromJson(jsonDecode(raw) as Map<String, dynamic>),
      ),
);

final profileProvider = StreamProvider<Map<String, dynamic>?>(
  (ref) => ref
      .watch(databaseProvider)
      .watchCache(profileCacheName(ref.watch(userIdProvider)))
      .map((raw) => raw == null ? null : jsonDecode(raw) as Map<String, dynamic>),
);

final workoutsProvider = StreamProvider<List<Workout>>(
  (ref) => ref.watch(recordStoreProvider).watch(Collections.workouts).map(
        (records) => records.map((record) => Workout.fromJson(record.data)).toList()
          ..sort((a, b) => a.order != b.order
              ? a.order.compareTo(b.order)
              : a.name.toLowerCase().compareTo(b.name.toLowerCase())),
      ),
);

final sessionsProvider = StreamProvider<List<WorkoutSession>>(
  (ref) => ref.watch(recordStoreProvider).watch(Collections.sessions).map(
        (records) => records.map((record) => WorkoutSession.fromJson(record.data)).toList()
          ..sort((a, b) => b.startedAt.compareTo(a.startedAt)),
      ),
);

final completedSessionsProvider = Provider<List<WorkoutSession>>(
  (ref) => completedSessions(ref.watch(sessionsProvider).value ?? const []),
);

final measurementsProvider = StreamProvider<List<Measurement>>(
  (ref) => ref.watch(recordStoreProvider).watch(Collections.measurements).map(
        (records) => records.map((record) => Measurement.fromJson(record.data)).toList()
          ..sort((a, b) => a.measuredOn.compareTo(b.measuredOn)),
      ),
);

/// IDs de planos inativos: seus treinos não entram na agenda do dia.
final inactivePlansProvider = StreamProvider<Set<String>>(
  (ref) => ref.watch(recordStoreProvider).watch(Collections.plans).map(
        (records) => {
          for (final record in records)
            if (record.data['is_active'] != true) record.id,
        },
      ),
);

final unsyncedProvider = StreamProvider<List<LocalRecord>>(
  (ref) => ref.watch(recordStoreProvider).watchUnsynced(),
);

class SyncState {
  const SyncState({this.running = false, this.message, this.lastSuccess});

  final bool running;

  /// Motivo da última falha, se houve.
  final String? message;
  final DateTime? lastSuccess;
}

/// Sincroniza ao entrar, após gravações, ao voltar ao app e a cada minuto.
/// Não há sincronização com o aplicativo fechado.
class SyncController extends Notifier<SyncState> {
  Future<void>? _running;
  bool _again = false;

  @override
  SyncState build() {
    final userId = ref.watch(userIdProvider);
    _running = null;
    _again = false;
    if (userId.isNotEmpty) {
      final timer = Timer.periodic(const Duration(minutes: 1), (_) => syncNow());
      ref.onDispose(timer.cancel);
      Future.microtask(syncNow);
    }
    return const SyncState();
  }

  Future<void> syncNow() {
    if (!ref.mounted || ref.read(userIdProvider).isEmpty) return Future.value();
    final current = _running;
    if (current != null) {
      // Uma gravação chegou durante a execução: roda mais uma vez ao terminar.
      _again = true;
      return current;
    }
    return _running = _run().whenComplete(() => _running = null);
  }

  Future<void> _run() async {
    // Cede a vez para que _running seja atribuído antes de qualquer trabalho.
    await Future<void>.value();
    if (!ref.mounted) return;
    state = SyncState(running: true, lastSuccess: state.lastSuccess);
    final api = ref.read(apiProvider);
    final database = ref.read(databaseProvider);
    final store = ref.read(recordStoreProvider);
    final session = ref.read(sessionManagerProvider);
    bool isCurrent() => session.user?['id'] == store.userId;
    try {
      do {
        _again = false;
        await SyncEngine(api, store, isCurrent: isCurrent).run();
      } while (_again && ref.mounted && isCurrent());
      if (await database.readCache(catalogCacheName) == null || state.lastSuccess == null) {
        await refreshCatalog(api, database);
      }
      if (!isCurrent()) return;
      await refreshProfile(api, database, store.userId);
      if (ref.mounted) state = SyncState(lastSuccess: DateTime.now());
    } on ApiException catch (error) {
      if (ref.mounted) {
        state = SyncState(message: error.userMessage, lastSuccess: state.lastSuccess);
      }
    } catch (_) {
      if (ref.mounted) {
        state = SyncState(
          message: 'Falha ao sincronizar. Os dados continuam no aparelho.',
          lastSuccess: state.lastSuccess,
        );
      }
    }
  }
}

final syncProvider = NotifierProvider<SyncController, SyncState>(SyncController.new);
