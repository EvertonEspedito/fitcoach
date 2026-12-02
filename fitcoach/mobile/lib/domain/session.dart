import '../core/format.dart';
import '../core/ids.dart';
import 'json.dart';

abstract final class SessionStatus {
  static const inProgress = 'in_progress';
  static const paused = 'paused';
  static const completed = 'completed';
  static const discarded = 'discarded';
}

class SetLog {
  SetLog({
    String? id,
    this.reps,
    this.loadKg,
    this.durationSeconds,
    this.isCompleted = false,
    this.completedAt,
  }) : id = id ?? newId();

  factory SetLog.fromJson(Map<String, dynamic> json) => SetLog(
        id: json['id'] as String?,
        reps: readInt(json['reps']),
        loadKg: readDouble(json['load_kg']),
        durationSeconds: readInt(json['duration_seconds']),
        isCompleted: json['is_completed'] as bool? ?? false,
        completedAt: readDateTime(json['completed_at']),
      );

  final String id;
  int? reps;
  double? loadKg;
  int? durationSeconds;
  bool isCompleted;
  DateTime? completedAt;

  Map<String, dynamic> toJson() => {
        'id': id,
        'reps': reps,
        'load_kg': writeDecimal(loadKg),
        'duration_seconds': durationSeconds,
        'is_completed': isCompleted,
        'completed_at': writeDateTime(completedAt),
      };
}

class SessionExercise {
  SessionExercise({
    String? id,
    required this.exerciseId,
    required this.exerciseName,
    this.restSeconds = 60,
    List<SetLog>? sets,
  })  : id = id ?? newId(),
        sets = sets ?? [];

  factory SessionExercise.fromJson(Map<String, dynamic> json) => SessionExercise(
        id: json['id'] as String?,
        exerciseId: json['exercise_id'] as String,
        exerciseName: json['exercise_name'] as String? ?? '',
        restSeconds: readInt(json['rest_seconds']) ?? 60,
        sets: readMaps(json['sets']).map(SetLog.fromJson).toList(),
      );

  final String id;
  final String exerciseId;
  final String exerciseName;
  int restSeconds;
  final List<SetLog> sets;

  Map<String, dynamic> toJson() => {
        'id': id,
        'exercise_id': exerciseId,
        'exercise_name': exerciseName,
        'rest_seconds': restSeconds,
        'sets': [for (final item in sets) item.toJson()],
      };
}

class WorkoutSession {
  WorkoutSession({
    String? id,
    this.workoutId,
    required this.workoutName,
    this.status = SessionStatus.inProgress,
    required this.startedAt,
    this.endedAt,
    this.activeSeconds = 0,
    required this.localDate,
    this.notes = '',
    this.runningSince,
    List<SessionExercise>? exercises,
  })  : id = id ?? newId(),
        exercises = exercises ?? [];

  factory WorkoutSession.fromJson(Map<String, dynamic> json) => WorkoutSession(
        id: json['id'] as String?,
        workoutId: json['workout_id'] as String?,
        workoutName: json['workout_name'] as String? ?? 'Treino livre',
        status: json['status'] as String? ?? SessionStatus.inProgress,
        startedAt: readDateTime(json['started_at'])!,
        endedAt: readDateTime(json['ended_at']),
        activeSeconds: readInt(json['active_seconds']) ?? 0,
        localDate: parseDate(json['local_date'] as String),
        notes: json['notes'] as String? ?? '',
        runningSince: readDateTime(json['running_since']),
        exercises: readMaps(json['exercises']).map(SessionExercise.fromJson).toList(),
      );

  final String id;
  String? workoutId;
  final String workoutName;
  String status;
  final DateTime startedAt;
  DateTime? endedAt;
  int activeSeconds;
  final DateTime localDate;
  String notes;

  /// Só existe no aparelho: início do trecho que está sendo cronometrado.
  DateTime? runningSince;
  final List<SessionExercise> exercises;

  bool get isOpen => status == SessionStatus.inProgress || status == SessionStatus.paused;

  Map<String, dynamic> toJson() => {
        'id': id,
        'workout_id': workoutId,
        'workout_name': workoutName,
        'status': status,
        'started_at': writeDateTime(startedAt),
        'ended_at': writeDateTime(endedAt),
        'active_seconds': activeSeconds,
        'local_date': isoDate(localDate),
        'notes': notes,
        'running_since': writeDateTime(runningSince),
        'exercises': [for (final item in exercises) item.toJson()],
      };

  List<Map<String, dynamic>> _exerciseRequests() =>
      [for (final item in exercises) item.toJson()..remove('exercise_name')];

  Map<String, dynamic> toCreateRequest() => toJson()
    ..remove('running_since')
    ..['exercises'] = _exerciseRequests();

  Map<String, dynamic> toUpdateRequest(int version) => {
        'version': version,
        'status': status,
        'ended_at': writeDateTime(endedAt),
        'active_seconds': activeSeconds,
        'notes': notes,
        'exercises': _exerciseRequests(),
      };
}
