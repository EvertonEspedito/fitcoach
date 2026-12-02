/// Dados baixados para uso sem conexão: catálogo de exercícios e perfil.
library;

import 'dart:convert';

import '../core/db/database.dart';
import '../core/network/api_client.dart';

const String catalogCacheName = 'catalog';

String profileCacheName(String userId) => 'profile:$userId';

Future<void> refreshCatalog(ApiClient api, AppDatabase db) async {
  final exercises = await api.getAll('exercises/');
  final categories = await api.getList('exercises/categories/');
  final equipment = await api.getList('exercises/equipment/');
  await db.writeCache(
    catalogCacheName,
    jsonEncode({'exercises': exercises, 'categories': categories, 'equipment': equipment}),
  );
}

Future<Map<String, dynamic>> refreshProfile(ApiClient api, AppDatabase db, String userId) async {
  final profile = await api.getMap('profile/');
  await db.writeCache(profileCacheName(userId), jsonEncode(profile));
  return profile;
}

Future<Map<String, dynamic>?> cachedProfile(AppDatabase db, String userId) async {
  final raw = await db.readCache(profileCacheName(userId));
  return raw == null ? null : jsonDecode(raw) as Map<String, dynamic>;
}

/// Grava o perfil usando a versão mais recente do servidor.
Future<void> saveProfile(
  ApiClient api,
  AppDatabase db,
  String userId,
  Map<String, dynamic> changes,
) async {
  final current = await api.getMap('profile/');
  final saved = await api.patch('profile/', {...changes, 'version': current['version']});
  await db.writeCache(profileCacheName(userId), jsonEncode(saved));
}
