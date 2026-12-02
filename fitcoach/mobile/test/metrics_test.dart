// Mesmos casos de backend/apps/progress/tests/test_metrics.py.
import 'package:fitcoach/domain/metrics.dart';
import 'package:fitcoach/domain/session.dart';
import 'package:fitcoach/domain/workout.dart';
import 'package:flutter_test/flutter_test.dart';

DateTime march(int day) => DateTime.utc(2026, 3, day);

SetLog lift(int reps, double load, {bool completed = true}) =>
    SetLog(reps: reps, loadKg: load, isCompleted: completed);

WorkoutSession session(DateTime day, List<SetLog> sets, [String id = 's']) => WorkoutSession(
      id: id,
      workoutName: 'A',
      status: SessionStatus.completed,
      startedAt: day,
      localDate: day,
      activeSeconds: 600,
      exercises: [SessionExercise(exerciseId: 'supino', exerciseName: 'Supino', sets: sets)],
    );

void main() {
  test('totais contam apenas séries concluídas', () {
    final result = totals([
      session(march(9), [lift(10, 50), lift(8, 55), lift(8, 99, completed: false)]),
    ]);

    expect(result.sessions, 1);
    expect(result.activeSeconds, 600);
    expect(result.sets, 2);
    expect(result.reps, 18);
    expect(result.volumeKg, 940);
  });

  test('a semana começa na segunda-feira', () {
    expect(weekStart(march(15)), march(9));
    expect(weekStart(march(9)), march(9));
  });

  test('a série semanal inclui semanas sem treino', () {
    final series = weeklySeries(
      [
        session(march(17), [lift(5, 10)]),
      ],
      march(4),
      march(22),
    );

    expect([for (final week in series) week.start], [march(2), march(9), march(16)]);
    expect([for (final week in series) week.totals.sessions], [0, 0, 1]);
  });

  test('sequência de semanas', () {
    final cases = <(List<DateTime>, int)>[
      ([], 0),
      ([march(18)], 1),
      ([march(11), march(4)], 2),
      ([march(18), march(4)], 1),
      ([march(4)], 0),
      ([march(30)], 0),
    ];
    for (final (dates, expected) in cases) {
      expect(currentStreakWeeks(dates, march(18)), expected, reason: '$dates');
    }
  });

  test('estimativa de 1RM', () {
    expect(estimatedOneRepMax(100, 1), 100);
    expect(estimatedOneRepMax(100, 10), 133.3);
    expect(estimatedOneRepMax(60, 6), 72);
    expect(estimatedOneRepMax(100, 13), isNull);
    expect(estimatedOneRepMax(100, 0), isNull);
    expect(estimatedOneRepMax(0, 5), isNull);
    expect(estimatedOneRepMax(null, 5), isNull);
  });

  test('histórico do exercício em ordem de data', () {
    final later = session(march(10), [lift(5, 70)], 'b');
    final earlier = session(march(3), [lift(5, 60), lift(8, 50)], 'a');
    final skipped = session(march(5), [lift(5, 90, completed: false)], 'c');

    final history = exerciseHistory([later, earlier, skipped], 'supino');

    expect([for (final point in history) point.sessionId], ['a', 'b']);
    expect(history.first.bestLoadKg, 60);
    expect(history.first.volumeKg, 700);
    expect(history.last.estimatedMaxKg, 81.7);
    expect(exerciseHistory([later], 'outro'), isEmpty);
  });

  test('variação percentual e período anterior', () {
    expect(percentChange(150, 100), 50);
    expect(percentChange(50, 100), -50);
    expect(percentChange(10, 0), isNull);
    expect(previousPeriod(march(8), march(14)), (march(1), march(7)));
  });

  test('agenda encontra hoje e o próximo treino', () {
    final a = Workout(id: 'a', weekdays: [2, 4]);
    final b = Workout(id: 'b', weekdays: [4]);

    final schedule = scheduleFor([a, b], march(11));

    expect(schedule.today, [a]);
    expect(schedule.nextDate, march(13));
    expect(schedule.next, [a, b]);
  });

  test('agenda passa para a semana seguinte', () {
    final only = Workout(id: 'a', weekdays: [2]);

    expect(scheduleFor([only], march(11)).nextDate, march(18));
    expect(scheduleFor([Workout(id: 'b')], march(11)).nextDate, isNull);
  });
}
