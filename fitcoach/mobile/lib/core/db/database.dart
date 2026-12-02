import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Registros do usuário, com o estado de sincronização de cada um.
@DataClassName('RecordRow')
class Records extends Table {
  TextColumn get userId => text()();
  TextColumn get collection => text()();
  TextColumn get id => text()();
  TextColumn get payload => text()();
  IntColumn get version => integer().nullable()();
  TextColumn get status => text()();
  TextColumn get serverPayload => text().nullable()();
  TextColumn get error => text().nullable()();
  IntColumn get revision => integer().withDefault(const Constant(0))();

  @override
  Set<Column<Object>> get primaryKey => {userId, collection, id};
}

/// Dados baixados do servidor para uso sem conexão (catálogo e perfil).
@DataClassName('CacheRow')
class CacheEntries extends Table {
  TextColumn get name => text()();
  TextColumn get payload => text()();

  @override
  Set<Column<Object>> get primaryKey => {name};
}

@DriftDatabase(tables: [Records, CacheEntries])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  AppDatabase.defaults() : super(driftDatabase(name: 'fitcoach'));

  @override
  int get schemaVersion => 1;

  Future<String?> readCache(String name) async {
    final query = select(cacheEntries)..where((row) => row.name.equals(name));
    return (await query.getSingleOrNull())?.payload;
  }

  Stream<String?> watchCache(String name) {
    final query = select(cacheEntries)..where((row) => row.name.equals(name));
    return query.watchSingleOrNull().map((row) => row?.payload);
  }

  Future<void> writeCache(String name, String payload) => into(cacheEntries)
      .insertOnConflictUpdate(CacheEntriesCompanion.insert(name: name, payload: payload));

  Future<void> deleteCache(String name) =>
      (delete(cacheEntries)..where((row) => row.name.equals(name))).go();
}
