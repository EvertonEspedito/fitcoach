import '../../domain/measurement.dart';
import '../../domain/session.dart';
import '../../domain/workout.dart';

abstract final class Collections {
  static const plans = 'plans';
  static const workouts = 'workouts';
  static const sessions = 'sessions';
  static const measurements = 'measurements';

  /// Ordem de envio: sessões dependem de treinos já criados.
  static const pushOrder = [workouts, sessions, measurements];
}

String createPath(String collection) => switch (collection) {
      Collections.measurements => 'progress/',
      _ => '$collection/',
    };

String itemPath(String collection, String id) => switch (collection) {
      Collections.measurements => 'progress/measurements/$id/',
      _ => '$collection/$id/',
    };

/// Converte a resposta do servidor para o formato guardado no aparelho.
Map<String, dynamic> normalizeRecord(String collection, Map<String, dynamic> server) =>
    switch (collection) {
      Collections.workouts => Workout.fromJson(server).toJson(),
      Collections.sessions => WorkoutSession.fromJson(server).toJson(),
      Collections.measurements => Measurement.fromJson(server).toJson(),
      _ => {'id': server['id'], 'name': server['name'], 'is_active': server['is_active']},
    };

Map<String, dynamic> createBody(String collection, Map<String, dynamic> data) =>
    switch (collection) {
      Collections.workouts => Workout.fromJson(data).toRequest(),
      Collections.sessions => WorkoutSession.fromJson(data).toCreateRequest(),
      _ => Measurement.fromJson(data).toJson(),
    };

Map<String, dynamic> updateBody(String collection, Map<String, dynamic> data, int version) {
  if (collection == Collections.sessions) {
    return WorkoutSession.fromJson(data).toUpdateRequest(version);
  }
  return createBody(collection, data)
    ..remove('id')
    ..['version'] = version;
}
