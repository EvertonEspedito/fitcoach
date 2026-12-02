import 'dart:convert';

import 'package:drift/drift.dart';

import '../db/database.dart';

enum SyncStatus { synced, pendingCreate, pendingUpdate, pendingDelete, conflict, error }

/// Marca guardada em um conflito quando a intenção local era excluir.
const String deletedMarker = '_deleted';

class LocalRecord {
  const LocalRecord({
    required this.collection,
    required this.id,
    required this.data,
    required this.status,
    this.version,
    this.serverData,
    this.error,
    this.revision = 0,
  });

  final String collection;
  final String id;
  final Map<String, dynamic> data;
  final SyncStatus status;

  /// Versão conhecida no servidor; null se o registro nunca foi enviado.
  final int? version;
  final Map<String, dynamic>? serverData;
  final String? error;

  /// Aumenta a cada alteração local, para detectar edições durante o envio.
  final int revision;

  LocalRecord copyWith({
    Map<String, dynamic>? data,
    SyncStatus? status,
    int? Function()? version,
    Map<String, dynamic>? Function()? serverData,
    String? Function()? error,
    int? revision,
  }) {
    return LocalRecord(
      collection: collection,
      id: id,
      data: data ?? this.data,
      status: status ?? this.status,
      version: version != null ? version() : this.version,
      serverData: serverData != null ? serverData() : this.serverData,
      error: error != null ? error() : this.error,
      revision: revision ?? this.revision,
    );
  }
}

/// Registros locais de um usuário. Toda escrita da interface passa por aqui.
class RecordStore {
  RecordStore(this.db, this.userId);

  final AppDatabase db;
  final String userId;

  SimpleSelectStatement<$RecordsTable, RecordRow> _query(String? collection) {
    final query = db.select(db.records)..where((row) => row.userId.equals(userId));
    if (collection != null) {
      query.where((row) => row.collection.equals(collection));
    }
    return query;
  }

  LocalRecord _fromRow(RecordRow row) {
    final server = row.serverPayload;
    return LocalRecord(
      collection: row.collection,
      id: row.id,
      data: jsonDecode(row.payload) as Map<String, dynamic>,
      status: SyncStatus.values.byName(row.status),
      version: row.version,
      serverData: server == null ? null : jsonDecode(server) as Map<String, dynamic>,
      error: row.error,
      revision: row.revision,
    );
  }

  /// Registros visíveis: os marcados para exclusão ficam de fora.
  Stream<List<LocalRecord>> watch(String collection) => _query(collection).watch().map(
        (rows) => rows
            .map(_fromRow)
            .where((record) => record.status != SyncStatus.pendingDelete)
            .where((record) => record.data[deletedMarker] != true)
            .toList(),
      );

  /// Tudo que ainda não está igual ao servidor.
  Stream<List<LocalRecord>> watchUnsynced() => _query(null).watch().map(
        (rows) =>
            rows.map(_fromRow).where((record) => record.status != SyncStatus.synced).toList(),
      );

  Future<List<LocalRecord>> all([String? collection]) async =>
      (await _query(collection).get()).map(_fromRow).toList();

  Future<LocalRecord?> find(String collection, String id) async {
    final query = _query(collection)..where((row) => row.id.equals(id));
    final row = await query.getSingleOrNull();
    return row == null ? null : _fromRow(row);
  }

  /// Grava o registro exatamente como informado (usado pela sincronização).
  Future<void> put(LocalRecord record) {
    final server = record.serverData;
    return db.into(db.records).insertOnConflictUpdate(
          RecordsCompanion.insert(
            userId: userId,
            collection: record.collection,
            id: record.id,
            payload: jsonEncode(record.data),
            status: record.status.name,
            version: Value(record.version),
            serverPayload: Value(server == null ? null : jsonEncode(server)),
            error: Value(record.error),
            revision: Value(record.revision),
          ),
        );
  }

  Future<void> erase(String collection, String id) {
    final statement = db.delete(db.records)
      ..where((row) => row.userId.equals(userId))
      ..where((row) => row.collection.equals(collection))
      ..where((row) => row.id.equals(id));
    return statement.go();
  }

  /// Cria ou altera um registro a partir da interface.
  Future<void> save(String collection, Map<String, dynamic> data) {
    final id = data['id'] as String;
    return db.transaction(() async {
      final current = await find(collection, id);
      if (current == null) {
        await put(
          LocalRecord(
            collection: collection,
            id: id,
            data: data,
            status: SyncStatus.pendingCreate,
          ),
        );
        return;
      }
      final status = switch (current.status) {
        // O conflito só sai quando o usuário escolhe uma versão.
        SyncStatus.conflict => SyncStatus.conflict,
        _ => current.version == null ? SyncStatus.pendingCreate : SyncStatus.pendingUpdate,
      };
      await put(
        current.copyWith(
          data: data,
          status: status,
          error: () => null,
          revision: current.revision + 1,
        ),
      );
    });
  }

  /// Exclui pela interface. O que nunca foi enviado some na hora.
  Future<void> remove(String collection, String id) {
    return db.transaction(() async {
      final current = await find(collection, id);
      if (current == null) return;
      if (current.status == SyncStatus.conflict) {
        await put(
          current.copyWith(
            data: {...current.data, deletedMarker: true},
            revision: current.revision + 1,
          ),
        );
      } else if (current.version == null) {
        await erase(collection, id);
      } else {
        await put(
          current.copyWith(
            status: SyncStatus.pendingDelete,
            error: () => null,
            revision: current.revision + 1,
          ),
        );
      }
    });
  }

  /// Apaga os dados locais deste usuário (saída ou exclusão da conta).
  Future<void> wipe() => db.transaction(() async {
        await (db.delete(db.records)..where((row) => row.userId.equals(userId))).go();
        await db.deleteCache('profile:$userId');
      });
}
