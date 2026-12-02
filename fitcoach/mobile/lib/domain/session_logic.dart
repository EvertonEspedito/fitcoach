/// Regras da execução de um treino. Funções sem interface, fáceis de testar.
library;

import 'dart:math';

import '../core/format.dart';
import 'session.dart';
import 'workout.dart';

/// Limite de um trecho contínuo: evita horas contadas com o app esquecido aberto.
const int maxRunningSeconds = 4 * 3600;
const int maxActiveSeconds = 86400;

WorkoutSession startSession(DateTime now, [Workout? workout]) {
  return WorkoutSession(
    workoutId: workout?.id,
    workoutName: workout?.name ?? 'Treino livre',
    startedAt: now.toUtc(),
    localDate: dateOnly(now.toLocal()),
    runningSince: now.toUtc(),
    exercises: [
      for (final item in workout?.exercises ?? const <WorkoutExercise>[])
        SessionExercise(
          exerciseId: item.exerciseId,
          exerciseName: item.exerciseName,
          restSeconds: item.restSeconds,
          sets: [
            for (final planned in item.sets)
              SetLog(
                reps: planned.repsMin,
                loadKg: planned.loadKg,
                durationSeconds: planned.durationSeconds,
              ),
          ],
        ),
    ],
  );
}

int elapsedSeconds(WorkoutSession session, DateTime now) {
  final since = session.runningSince;
  var running = 0;
  if (since != null) {
    running = min(max(now.toUtc().difference(since).inSeconds, 0), maxRunningSeconds);
  }
  return min(session.activeSeconds + running, maxActiveSeconds);
}

void pauseSession(WorkoutSession session, DateTime now) {
  session
    ..activeSeconds = elapsedSeconds(session, now)
    ..runningSince = null
    ..status = SessionStatus.paused;
}

void resumeSession(WorkoutSession session, DateTime now) {
  session
    ..runningSince = now.toUtc()
    ..status = SessionStatus.inProgress;
}

void finishSession(WorkoutSession session, DateTime now) {
  final end = now.toUtc();
  session
    ..activeSeconds = elapsedSeconds(session, now)
    ..runningSince = null
    ..status = SessionStatus.completed
    // Protege contra o relógio do aparelho ter voltado.
    ..endedAt = end.isBefore(session.startedAt) ? session.startedAt : end;
}

/// Marca ou desmarca uma série. Devolve a mensagem de erro, se houver.
String? setCompleted(SetLog log, bool completed, DateTime now) {
  if (completed) {
    final reps = log.reps;
    final duration = log.durationSeconds;
    if (reps == null && duration == null) return 'Informe repetições ou tempo.';
    if (reps != null && (reps < 0 || reps > 1000)) return 'Repetições entre 0 e 1000.';
    if (duration != null && (duration < 0 || duration > 86400)) return 'Tempo inválido.';
    final load = log.loadKg;
    if (load != null && (load < 0 || load > 1000)) return 'Carga entre 0 e 1000 kg.';
  }
  log
    ..isCompleted = completed
    ..completedAt = completed ? now.toUtc() : null;
  return null;
}

/// Remove valores fora dos limites, que o servidor recusaria.
void sanitizeSets(WorkoutSession session) {
  bool outside(num? value, num maximum) => value != null && (value < 0 || value > maximum);
  for (final exercise in session.exercises) {
    for (final log in exercise.sets) {
      if (outside(log.reps, 1000)) log.reps = null;
      if (outside(log.loadKg, 1000)) log.loadKg = null;
      if (outside(log.durationSeconds, 86400)) log.durationSeconds = null;
      if (log.reps == null && log.durationSeconds == null) {
        log
          ..isCompleted = false
          ..completedAt = null;
      }
    }
  }
}

/// Nova série repetindo os valores da anterior.
SetLog nextSet(SessionExercise exercise, {required bool timed}) {
  final last = exercise.sets.isEmpty ? null : exercise.sets.last;
  return SetLog(
    reps: timed ? null : last?.reps,
    loadKg: last?.loadKg,
    durationSeconds: timed ? last?.durationSeconds : null,
  );
}
