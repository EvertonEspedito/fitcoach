import 'package:fitcoach/core/format.dart';
import 'package:fitcoach/core/network/api_error.dart';
import 'package:fitcoach/core/sync/collections.dart';
import 'package:fitcoach/core/sync/sync_engine.dart';
import 'package:fitcoach/domain/measurement.dart';
import 'package:fitcoach/domain/session_logic.dart';
import 'package:fitcoach/domain/workout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final workout = Workout(
    name: 'A',
    weekdays: [4, 0],
    exercises: [
      WorkoutExercise(
        exerciseId: 'e',
        exerciseName: 'Supino',
        sets: [PlannedSet(repsMin: 8, repsMax: 10, loadKg: 22.556)],
      ),
    ],
  );

  test('o pedido de treino não envia o nome do exercício', () {
    final body = workout.toRequest();
    final exercise = (body['exercises'] as List).single as Map;

    expect(exercise.containsKey('exercise_name'), isFalse);
    expect(body['weekdays'], [0, 4]);
    expect(((exercise['sets'] as List).single as Map)['load_kg'], 22.56);
    expect(Workout.fromJson(workout.toJson()).toJson(), workout.toJson());
  });

  test('pedidos de sessão separam criação e alteração', () {
    final session = startSession(DateTime.utc(2026, 3, 11), workout);

    final create = session.toCreateRequest();
    final update = updateBody(Collections.sessions, session.toJson(), 3);

    expect(create.containsKey('running_since'), isFalse);
    expect(create['local_date'], isNotNull);
    expect(update['version'], 3);
    expect(update.containsKey('id'), isFalse);
    expect(update.containsKey('started_at'), isFalse);
  });

  test('alteração de peso leva a versão e não o id', () {
    final item = Measurement(measuredOn: DateTime.utc(2026, 3, 1), weightKg: 70);

    final body = updateBody(Collections.measurements, item.toJson(), 2);

    expect(body, {'measured_on': '2026-03-01', 'weight_kg': 70, 'version': 2});
  });

  test('cópia troca todos os identificadores', () {
    final data = workout.toJson();
    final copy = Workout.fromJson(withNewIds(data));

    expect(copy.id, isNot(workout.id));
    expect(copy.exercises.single.id, isNot(workout.exercises.single.id));
    expect(copy.exercises.single.exerciseId, 'e');
  });

  test('validação das séries planejadas', () {
    expect(PlannedSet(repsMin: 8).validate(), isNull);
    expect(PlannedSet(durationSeconds: 30).validate(), isNull);
    expect(PlannedSet().validate(), isNotNull);
    expect(PlannedSet(repsMin: 12, repsMax: 8).validate(), isNotNull);
    expect(PlannedSet(repsMin: 8, loadKg: -1).validate(), isNotNull);
  });

  test('formatação em português', () {
    expect(formatClock(75), '01:15');
    expect(formatClock(3723), '1:02:03');
    expect(formatNumber(72.5), '72,5');
    expect(formatNumber(70), '70');
    expect(parseDecimal(' 72,5 '), 72.5);
    expect(normalizeText('Glúteos '), 'gluteos');
  });

  test('erros de campo viram mensagem legível', () {
    const error = ApiException(
      status: 400,
      code: 'validation_error',
      message: 'Dados inválidos.',
      details: {
        'email': ['Este e-mail já está cadastrado.'],
      },
    );

    expect(error.userMessage, 'Este e-mail já está cadastrado.');
    expect(error.isTransient, isFalse);
  });
}
