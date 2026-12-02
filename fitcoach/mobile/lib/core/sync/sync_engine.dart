import 'dart:convert';

import '../../domain/measurement.dart';
import '../../domain/metrics.dart' show addDays;
import '../../domain/session.dart';
import '../format.dart';
import '../ids.dart';
import '../network/api_client.dart';
import '../network/api_error.dart';
import 'collections.dart';
import 'record_store.dart';

/// Janela de medidas baixadas (o servidor aceita no máximo dois anos).
const int measurementWindowDays = 729;

/// Envia as alterações locais e depois atualiza o aparelho.
///
/// Nada é apagado por falha de rede: o registro continua pendente.
class SyncEngine {
  SyncEngine(this.api, this.store, {DateTime Function()? clock, bool Function()? isCurrent})
      : _today = clock ?? today,
        _isCurrent = isCurrent ?? (() => true);

  final ApiClient api;
  final RecordStore store;
  final DateTime Function() _today;

  /// Falso quando o usuário saiu ou trocou de conta durante a execução.
  final bool Function() _isCurrent;

  /// Impede enviar ou gravar dados de uma conta usando a sessão de outra.
  void _ensureCurrent() {
    if (!_isCurrent()) {
      throw const ApiException(code: 'session_changed', message: 'A conta mudou.');
    }
  }

  /// Lança [ApiException] quando a sincronização precisa ser tentada depois.
  Future<void> run() async {
    await push();
    await pull();
  }

  Future<void> push() async {
    for (final collection in Collections.pushOrder) {
      for (final record in await store.all(collection)) {
        if (!_shouldSend(record)) continue;
        _ensureCurrent();
        await _send(record);
      }
    }
  }

  bool _shouldSend(LocalRecord record) {
    if (record.status == SyncStatus.synced ||
        record.status == SyncStatus.conflict ||
        record.status == SyncStatus.error) {
      return false;
    }
    // Um treino em execução só é enviado quando pausado ou encerrado.
    return !(record.collection == Collections.sessions &&
        record.status != SyncStatus.pendingDelete &&
        record.data['status'] == SessionStatus.inProgress);
  }

  Future<void> _send(LocalRecord record) async {
    try {
      switch (record.status) {
        case SyncStatus.pendingCreate:
          await _create(record);
        case SyncStatus.pendingUpdate:
          final body = updateBody(record.collection, record.data, record.version!);
          final server = await api.patch(itemPath(record.collection, record.id), body);
          await _acknowledge(record, Map<String, dynamic>.from(server as Map));
        case SyncStatus.pendingDelete:
          await api.delete(
            itemPath(record.collection, record.id),
            query: {'version': record.version},
          );
          await store.erase(record.collection, record.id);
        case SyncStatus.synced || SyncStatus.conflict || SyncStatus.error:
          break;
      }
    } on ApiException catch (error) {
      if (error.isTransient) rethrow;
      await _handleRefusal(record, error);
    }
  }

  Future<void> _create(LocalRecord record) async {
    final path = createPath(record.collection);
    try {
      final server = await api.post(path, createBody(record.collection, record.data));
      await _acknowledge(record, Map<String, dynamic>.from(server as Map));
    } on ApiException catch (error) {
      if (error.code == 'id_conflict') {
        // A resposta de um envio anterior pode ter se perdido.
        final server = await _fetch(record.collection, record.id);
        if (server == null) {
          await _markConflict(record, null);
        } else {
          final known = record.copyWith(
            status: SyncStatus.pendingUpdate,
            version: () => (server['version'] as num).toInt(),
          );
          await store.put(known);
          await _send(known);
        }
        return;
      }
      final orphan = record.collection == Collections.sessions &&
          record.data['workout_id'] != null &&
          (error.details?.containsKey('workout_id') ?? false);
      if (!orphan) rethrow;
      // O treino foi excluído em outro lugar: a sessão é mantida sem o vínculo.
      final detached = record.copyWith(data: {...record.data, 'workout_id': null});
      await store.put(detached);
      await _create(detached);
    }
  }

  Future<void> _handleRefusal(LocalRecord record, ApiException error) async {
    if (error.code == 'version_conflict') {
      await _markConflict(record, await _fetch(record.collection, record.id));
    } else if (error.status == 404) {
      if (record.status == SyncStatus.pendingDelete) {
        await store.erase(record.collection, record.id);
      } else {
        await _markConflict(record, null);
      }
    } else {
      await store.db.transaction(() async {
        final current = await store.find(record.collection, record.id);
        // Se o usuário editou durante o envio, a nova versão será tentada.
        if (current == null || current.revision != record.revision) return;
        await store.put(
          current.copyWith(status: SyncStatus.error, error: () => error.userMessage),
        );
      });
    }
  }

  Future<void> _markConflict(LocalRecord sent, Map<String, dynamic>? server) {
    return store.db.transaction(() async {
      final current = await store.find(sent.collection, sent.id);
      if (current == null) return;
      final deleting = current.status == SyncStatus.pendingDelete;
      await store.put(
        current.copyWith(
          status: SyncStatus.conflict,
          data: deleting ? {...current.data, deletedMarker: true} : current.data,
          serverData: () => server,
          error: () => null,
        ),
      );
    });
  }

  /// Aplica a resposta sem descartar edições feitas durante o envio.
  Future<void> _acknowledge(LocalRecord sent, Map<String, dynamic> server) {
    final version = (server['version'] as num).toInt();
    final data = normalizeRecord(sent.collection, server);
    return store.db.transaction(() async {
      _ensureCurrent();
      final current = await store.find(sent.collection, sent.id);
      if (current == null) {
        // Excluído enquanto era criado: a exclusão ainda precisa ser enviada.
        await store.put(
          sent.copyWith(status: SyncStatus.pendingDelete, version: () => version),
        );
      } else if (current.revision != sent.revision) {
        await store.put(
          current.copyWith(
            status: current.status == SyncStatus.pendingDelete
                ? SyncStatus.pendingDelete
                : SyncStatus.pendingUpdate,
            version: () => version,
          ),
        );
      } else {
        await store.put(
          current.copyWith(
            data: data,
            status: SyncStatus.synced,
            version: () => version,
            serverData: () => null,
            error: () => null,
          ),
        );
      }
    });
  }

  /// Registro atual no servidor, ou null se não existe.
  Future<Map<String, dynamic>?> _fetch(String collection, String id) async {
    if (collection == Collections.measurements) {
      final items = await _download(collection);
      return items.where((item) => item['id'] == id).firstOrNull;
    }
    try {
      return await api.getMap(itemPath(collection, id));
    } on ApiException catch (error) {
      if (error.status == 404) return null;
      rethrow;
    }
  }

  DateTime get _windowStart => addDays(_today(), -measurementWindowDays);

  Future<List<Map<String, dynamic>>> _download(String collection) async {
    if (collection != Collections.measurements) return api.getAll('$collection/');
    final body = await api.getMap(
      'progress/history/',
      query: {'from': isoDate(_windowStart), 'to': isoDate(addDays(_today(), 1))},
    );
    return [for (final item in body['weight'] as List) Map<String, dynamic>.from(item as Map)];
  }

  Future<void> pull() async {
    for (final collection in [Collections.plans, ...Collections.pushOrder]) {
      _ensureCurrent();
      final remote = await _download(collection);
      await _merge(collection, remote);
    }
  }

  Future<void> _merge(String collection, List<Map<String, dynamic>> remote) {
    return store.db.transaction(() async {
      _ensureCurrent();
      final local = {for (final item in await store.all(collection)) item.id: item};
      final seen = <String>{};
      for (final server in remote) {
        final id = server['id'] as String;
        seen.add(id);
        final current = local[id];
        // Alterações pendentes nunca são sobrescritas.
        if (current != null && current.status != SyncStatus.synced) continue;
        final version = (server['version'] as num).toInt();
        final data = normalizeRecord(collection, server);
        if (current != null &&
            current.version == version &&
            jsonEncode(current.data) == jsonEncode(data)) {
          continue;
        }
        await store.put(
          LocalRecord(
            collection: collection,
            id: id,
            data: data,
            version: version,
            status: SyncStatus.synced,
          ),
        );
      }
      for (final item in local.values) {
        if (item.status != SyncStatus.synced || seen.contains(item.id)) continue;
        // Medidas antigas ficam fora da janela baixada e são mantidas.
        if (collection == Collections.measurements &&
            Measurement.fromJson(item.data).measuredOn.isBefore(_windowStart)) {
          continue;
        }
        await store.erase(collection, item.id);
      }
    });
  }

  // --- Escolhas do usuário ---------------------------------------------------

  /// Resolve um conflito mantendo a versão local ou a do servidor.
  Future<void> resolve(LocalRecord record, {required bool keepLocal}) {
    return store.db.transaction(() async {
      final server = record.serverData;
      final deleting = record.data[deletedMarker] == true;
      final data = {...record.data}..remove(deletedMarker);
      if (!keepLocal) {
        if (server == null) {
          await store.erase(record.collection, record.id);
        } else {
          await _putServer(record, server);
        }
      } else if (server != null) {
        await store.put(
          record.copyWith(
            data: data,
            status: deleting ? SyncStatus.pendingDelete : SyncStatus.pendingUpdate,
            version: () => (server['version'] as num).toInt(),
            serverData: () => null,
            revision: record.revision + 1,
          ),
        );
      } else {
        // Excluído no servidor: recriar exige identificadores novos.
        await store.erase(record.collection, record.id);
        if (!deleting) {
          final copy = withNewIds(data);
          await store.save(record.collection, copy);
        }
      }
    });
  }

  /// Desfaz uma alteração recusada pelo servidor.
  Future<void> discard(LocalRecord record) async {
    if (record.version == null) {
      await store.erase(record.collection, record.id);
      return;
    }
    final server = await _fetch(record.collection, record.id);
    if (server == null) {
      await store.erase(record.collection, record.id);
    } else {
      await _putServer(record, server);
    }
  }

  Future<void> _putServer(LocalRecord record, Map<String, dynamic> server) => store.put(
        LocalRecord(
          collection: record.collection,
          id: record.id,
          data: normalizeRecord(record.collection, server),
          version: (server['version'] as num).toInt(),
          status: SyncStatus.synced,
        ),
      );
}

/// Copia o registro trocando todos os campos "id", inclusive os internos.
Map<String, dynamic> withNewIds(Map<String, dynamic> data) {
  dynamic copy(dynamic value) {
    if (value is List) return value.map(copy).toList();
    if (value is Map) {
      return <String, dynamic>{
        for (final entry in value.entries)
          entry.key as String: entry.key == 'id' ? newId() : copy(entry.value),
      };
    }
    return value;
  }

  return copy(data) as Map<String, dynamic>;
}
