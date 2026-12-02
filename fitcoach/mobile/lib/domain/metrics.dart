/// Cálculos de evolução, com as mesmas regras do backend.
/// Rodam no aparelho para o painel funcionar sem conexão.
library;

import 'session.dart';
import 'workout.dart';

const int maxRepsForEstimate = 12;

class Totals {
  const Totals({
    required this.sessions,
    required this.activeSeconds,
    required this.sets,
    required this.reps,
    required this.volumeKg,
  });

  final int sessions;
  final int activeSeconds;
  final int sets;
  final int reps;
  final double volumeKg;
}

Iterable<SetLog> _completed(SessionExercise exercise) =>
    exercise.sets.where((item) => item.isCompleted);

double _volume(Iterable<SetLog> sets) =>
    sets.fold<double>(0, (sum, item) => sum + (item.loadKg ?? 0) * (item.reps ?? 0));

Totals totals(List<WorkoutSession> sessions) {
  final done = [
    for (final session in sessions)
      for (final exercise in session.exercises) ..._completed(exercise),
  ];
  return Totals(
    sessions: sessions.length,
    activeSeconds: sessions.fold<int>(0, (sum, item) => sum + item.activeSeconds),
    sets: done.length,
    reps: done.fold<int>(0, (sum, item) => sum + (item.reps ?? 0)),
    volumeKg: _volume(done),
  );
}

/// Somente sessões concluídas, da mais recente para a mais antiga.
List<WorkoutSession> completedSessions(Iterable<WorkoutSession> sessions) =>
    sessions.where((item) => item.status == SessionStatus.completed).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

List<WorkoutSession> between(List<WorkoutSession> sessions, DateTime start, DateTime end) =>
    sessions
        .where((item) => !item.localDate.isBefore(start) && !item.localDate.isAfter(end))
        .toList();

DateTime addDays(DateTime date, int days) => DateTime.utc(date.year, date.month, date.day + days);

/// Segunda-feira da semana.
DateTime weekStart(DateTime date) => addDays(date, 1 - date.weekday);

class WeekTotals {
  const WeekTotals(this.start, this.totals);

  final DateTime start;
  final Totals totals;
}

/// Uma linha por semana do período, inclusive semanas sem treino.
List<WeekTotals> weeklySeries(List<WorkoutSession> sessions, DateTime start, DateTime end) {
  final inside = between(sessions, start, end);
  final series = <WeekTotals>[];
  for (var week = weekStart(start); !week.isAfter(end); week = addDays(week, 7)) {
    series.add(WeekTotals(week, totals(between(inside, week, addDays(week, 6)))));
  }
  return series;
}

/// Semanas seguidas com treino. A semana atual vazia não quebra a sequência.
int currentStreakWeeks(Iterable<DateTime> dates, DateTime today) {
  final weeks = {
    for (final date in dates)
      if (!date.isAfter(today)) weekStart(date),
  };
  var cursor = weekStart(today);
  if (!weeks.contains(cursor)) cursor = addDays(cursor, -7);
  var streak = 0;
  while (weeks.contains(cursor)) {
    streak++;
    cursor = addDays(cursor, -7);
  }
  return streak;
}

/// Estimativa de carga máxima (1RM) pela fórmula de Epley.
double? estimatedOneRepMax(double? loadKg, int? reps) {
  if (loadKg == null || reps == null || loadKg <= 0) return null;
  if (reps < 1 || reps > maxRepsForEstimate) return null;
  final value = reps == 1 ? loadKg : loadKg * (30 + reps) / 30;
  return (value * 10).round() / 10;
}

class ExercisePoint {
  const ExercisePoint({
    required this.sessionId,
    required this.date,
    required this.volumeKg,
    this.bestLoadKg,
    this.estimatedMaxKg,
  });

  final String sessionId;
  final DateTime date;
  final double volumeKg;
  final double? bestLoadKg;
  final double? estimatedMaxKg;
}

double? _maximum(Iterable<double?> values) {
  double? best;
  for (final value in values) {
    if (value != null && (best == null || value > best)) best = value;
  }
  return best;
}

List<ExercisePoint> exerciseHistory(List<WorkoutSession> sessions, String exerciseId) {
  final ordered = [...sessions]..sort((a, b) => a.startedAt.compareTo(b.startedAt));
  final points = <ExercisePoint>[];
  for (final session in ordered) {
    final done = [
      for (final exercise in session.exercises)
        if (exercise.exerciseId == exerciseId) ..._completed(exercise),
    ];
    if (done.isEmpty) continue;
    points.add(
      ExercisePoint(
        sessionId: session.id,
        date: session.localDate,
        volumeKg: _volume(done),
        bestLoadKg: _maximum(done.map((item) => item.loadKg)),
        estimatedMaxKg: _maximum(done.map((s) => estimatedOneRepMax(s.loadKg, s.reps))),
      ),
    );
  }
  return points;
}

/// Sem base anterior não há percentual.
double? percentChange(num current, num previous) {
  if (previous == 0) return null;
  return ((current - previous) / previous * 1000).round() / 10;
}

/// Período de mesma duração imediatamente anterior.
(DateTime, DateTime) previousPeriod(DateTime start, DateTime end) {
  final length = end.difference(start).inDays;
  final previousEnd = addDays(start, -1);
  return (addDays(previousEnd, -length), previousEnd);
}

class Schedule {
  const Schedule({required this.today, this.nextDate, this.next = const []});

  final List<Workout> today;
  final DateTime? nextDate;
  final List<Workout> next;
}

/// Treinos de hoje e o próximo dia com treino nos sete dias seguintes.
Schedule scheduleFor(List<Workout> workouts, DateTime today) {
  List<Workout> on(DateTime date) =>
      workouts.where((item) => item.weekdays.contains(date.weekday - 1)).toList();

  for (var offset = 1; offset <= 7; offset++) {
    final date = addDays(today, offset);
    final found = on(date);
    if (found.isNotEmpty) return Schedule(today: on(today), nextDate: date, next: found);
  }
  return Schedule(today: on(today));
}
