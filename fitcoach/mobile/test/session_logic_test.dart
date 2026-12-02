import 'package:fitcoach/domain/session.dart';
import 'package:fitcoach/domain/session_logic.dart';
import 'package:fitcoach/domain/workout.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final start = DateTime.utc(2026, 3, 11, 12);
  DateTime after(int seconds) => start.add(Duration(seconds: seconds));

  Workout workout() => Workout(
        id: 'w',
        name: 'Treino A',
        exercises: [
          WorkoutExercise(
            exerciseId: 'e',
            exerciseName: 'Supino',
            restSeconds: 90,
            sets: [PlannedSet(repsMin: 8, repsMax: 12, loadKg: 40)],
          ),
        ],
      );

  test('a sessão copia o treino planejado com novos identificadores', () {
    final plan = workout();
    final session = startSession(start, plan);

    expect(session.workoutId, 'w');
    expect(session.workoutName, 'Treino A');
    final log = session.exercises.single.sets.single;
    expect((log.reps, log.loadKg, log.isCompleted), (8, 40, false));
    expect(log.id, isNot(plan.exercises.single.sets.single.id));
  });

  test('o tempo pausado não é contado', () {
    final session = startSession(start);
    pauseSession(session, after(60));
    expect(elapsedSeconds(session, after(600)), 60);

    resumeSession(session, after(600));
    finishSession(session, after(630));

    expect(session.activeSeconds, 90);
    expect(session.status, SessionStatus.completed);
    expect(session.endedAt, after(630));
    expect(session.runningSince, isNull);
  });

  test('limita um trecho esquecido aberto', () {
    final session = startSession(start);

    expect(elapsedSeconds(session, after(3 * 86400)), maxRunningSeconds);
  });

  test('relógio atrasado não gera tempo nem término inválidos', () {
    final session = startSession(start);
    finishSession(session, after(-100));

    expect(session.activeSeconds, 0);
    expect(session.endedAt, session.startedAt);
  });

  test('só conclui série com valores válidos', () {
    expect(setCompleted(SetLog(), true, start), isNotNull);
    expect(setCompleted(SetLog(reps: 10, loadKg: 5000), true, start), isNotNull);

    final log = SetLog(reps: 10);
    expect(setCompleted(log, true, start), isNull);
    expect((log.isCompleted, log.completedAt), (true, start));
    setCompleted(log, false, start);
    expect((log.isCompleted, log.completedAt), (false, null));
  });

  test('remove valores que o servidor recusaria', () {
    final session = startSession(start, workout());
    final log = session.exercises.single.sets.single
      ..reps = 5000
      ..isCompleted = true;

    sanitizeSets(session);

    expect(log.reps, isNull);
    expect(log.isCompleted, isFalse);
  });
}
