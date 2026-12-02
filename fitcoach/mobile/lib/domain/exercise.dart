class Exercise {
  Exercise.fromJson(Map<String, dynamic> json)
      : id = json['id'] as String,
        name = json['name'] as String,
        description = json['description'] as String? ?? '',
        primaryGroup = json['primary_group'] as String,
        secondaryGroups = _strings(json['secondary_groups']),
        equipment = _strings(json['equipment']),
        difficulty = json['difficulty'] as String,
        measureType = json['measure_type'] as String,
        instructions = _strings(json['instructions']),
        defaultSets = (json['default_sets'] as num?)?.toInt() ?? 3,
        repsMin = (json['reps_min'] as num?)?.toInt(),
        repsMax = (json['reps_max'] as num?)?.toInt(),
        durationSeconds = (json['duration_seconds'] as num?)?.toInt(),
        restSeconds = (json['rest_seconds'] as num?)?.toInt() ?? 60,
        imageUrl = json['image_url'] as String? ?? '',
        mediaLicense = json['media_license'] as String? ?? '',
        mediaAttribution = json['media_attribution'] as String? ?? '',
        isActive = json['is_active'] as bool? ?? true;

  final String id;
  final String name;
  final String description;
  final String primaryGroup;
  final List<String> secondaryGroups;
  final List<String> equipment;
  final String difficulty;
  final String measureType;
  final List<String> instructions;
  final int defaultSets;
  final int? repsMin;
  final int? repsMax;
  final int? durationSeconds;
  final int restSeconds;
  final String imageUrl;
  final String mediaLicense;
  final String mediaAttribution;
  final bool isActive;

  bool get isTimed => measureType == 'time';

  static List<String> _strings(dynamic value) =>
      [for (final item in value as List? ?? const []) item as String];
}

const Map<String, String> difficultyNames = {
  'beginner': 'Iniciante',
  'intermediate': 'Intermediário',
  'advanced': 'Avançado',
};

/// Catálogo baixado do servidor: exercícios, grupos musculares e equipamentos.
class Catalog {
  Catalog({required this.exercises, required this.groups, required this.equipment})
      : _byId = {for (final item in exercises) item.id: item};

  factory Catalog.empty() => Catalog(exercises: [], groups: {}, equipment: {});

  factory Catalog.fromJson(Map<String, dynamic> json) {
    Map<String, String> names(String key) => {
          for (final item in json[key] as List)
            (item as Map)['slug'] as String: item['name'] as String,
        };
    return Catalog(
      exercises: [
        for (final item in json['exercises'] as List)
          Exercise.fromJson(Map<String, dynamic>.from(item as Map)),
      ],
      groups: names('categories'),
      equipment: names('equipment'),
    );
  }

  final List<Exercise> exercises;
  final Map<String, String> groups;
  final Map<String, String> equipment;
  final Map<String, Exercise> _byId;

  Exercise? byId(String id) => _byId[id];

  bool get isEmpty => exercises.isEmpty;
}
