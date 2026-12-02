import '../core/ids.dart';
import 'json.dart';

class PlannedSet {
  PlannedSet({String? id, this.repsMin, this.repsMax, this.loadKg, this.durationSeconds})
      : id = id ?? newId();

  factory PlannedSet.fromJson(Map<String, dynamic> json) => PlannedSet(
        id: json['id'] as String?,
        repsMin: readInt(json['reps_min']),
        repsMax: readInt(json['reps_max']),
        loadKg: readDouble(json['load_kg']),
        durationSeconds: readInt(json['duration_seconds']),
      );

  final String id;
  int? repsMin;
  int? repsMax;
  double? loadKg;
  int? durationSeconds;

  Map<String, dynamic> toJson() => {
        'id': id,
        'reps_min': repsMin,
        'reps_max': repsMax,
        'load_kg': writeDecimal(loadKg),
        'duration_seconds': durationSeconds,
      };

  /// Mensagem de erro, ou null se a série pode ser salva.
  String? validate() {
    final duration = durationSeconds;
    if (duration != null) {
      if (duration < 1 || duration > 86400) return 'Duração inválida.';
    } else {
      final minimum = repsMin ?? repsMax;
      final maximum = repsMax ?? repsMin;
      if (minimum == null || maximum == null) return 'Informe as repetições.';
      if (minimum < 1 || maximum > 1000 || minimum > maximum) {
        return 'Faixa de repetições inválida.';
      }
    }
    final load = loadKg;
    if (load != null && (load < 0 || load > 1000)) return 'Carga entre 0 e 1000 kg.';
    return null;
  }
}

class WorkoutExercise {
  WorkoutExercise({
    String? id,
    required this.exerciseId,
    required this.exerciseName,
    this.restSeconds = 60,
    this.notes = '',
    List<PlannedSet>? sets,
  })  : id = id ?? newId(),
        sets = sets ?? [];

  factory WorkoutExercise.fromJson(Map<String, dynamic> json) => WorkoutExercise(
        id: json['id'] as String?,
        exerciseId: json['exercise_id'] as String,
        exerciseName: json['exercise_name'] as String? ?? '',
        restSeconds: readInt(json['rest_seconds']) ?? 60,
        notes: json['notes'] as String? ?? '',
        sets: readMaps(json['sets']).map(PlannedSet.fromJson).toList(),
      );

  final String id;
  final String exerciseId;
  final String exerciseName;
  int restSeconds;
  String notes;
  final List<PlannedSet> sets;

  Map<String, dynamic> toJson() => {
        'id': id,
        'exercise_id': exerciseId,
        'exercise_name': exerciseName,
        'rest_seconds': restSeconds,
        'notes': notes,
        'sets': [for (final item in sets) item.toJson()],
      };
}

class Workout {
  Workout({
    String? id,
    this.name = '',
    this.notes = '',
    this.planId,
    List<int>? weekdays,
    this.order = 0,
    List<WorkoutExercise>? exercises,
  })  : id = id ?? newId(),
        weekdays = weekdays ?? [],
        exercises = exercises ?? [];

  factory Workout.fromJson(Map<String, dynamic> json) => Workout(
        id: json['id'] as String?,
        name: json['name'] as String? ?? '',
        notes: json['notes'] as String? ?? '',
        planId: json['plan_id'] as String?,
        weekdays: [for (final day in json['weekdays'] as List? ?? const []) (day as num).toInt()],
        order: readInt(json['order']) ?? 0,
        exercises: readMaps(json['exercises']).map(WorkoutExercise.fromJson).toList(),
      );

  final String id;
  String name;
  String notes;
  String? planId;

  /// 0 = segunda-feira ... 6 = domingo.
  final List<int> weekdays;
  int order;
  final List<WorkoutExercise> exercises;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'notes': notes,
        'plan_id': planId,
        'weekdays': [...weekdays]..sort(),
        'order': order,
        'exercises': [for (final item in exercises) item.toJson()],
      };

  Map<String, dynamic> toRequest() {
    final body = toJson();
    body['exercises'] = [
      for (final item in exercises) item.toJson()..remove('exercise_name'),
    ];
    return body;
  }
}
