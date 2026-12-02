import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../domain/workout.dart';

/// Séries, repetições, cargas e descanso de um exercício do treino.
class ExerciseEditor extends StatelessWidget {
  const ExerciseEditor({
    super.key,
    required this.index,
    required this.exercise,
    required this.timed,
    required this.onChanged,
    required this.onRemove,
  });

  final int index;
  final WorkoutExercise exercise;
  final bool timed;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  Widget _field(String key, String label, String value, ValueChanged<String> apply) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: TextFormField(
          key: ValueKey(key),
          initialValue: value,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, isDense: true),
          onChanged: (text) {
            apply(text);
            onChanged();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ReorderableDragStartListener(
                  index: index,
                  child: const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: Icon(Icons.drag_handle, semanticLabel: 'Arrastar para reordenar'),
                  ),
                ),
                Expanded(
                  child: Text(
                    exercise.exerciseName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  tooltip: 'Remover exercício',
                  icon: const Icon(Icons.close),
                  onPressed: onRemove,
                ),
              ],
            ),
            for (final (position, item) in exercise.sets.indexed)
              Padding(
                key: ValueKey(item.id),
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    SizedBox(width: 28, child: Text('${position + 1}')),
                    if (timed)
                      _field(
                        '${item.id}-time',
                        'Segundos',
                        '${item.durationSeconds ?? ''}',
                        (text) => item.durationSeconds = int.tryParse(text.trim()),
                      )
                    else ...[
                      _field(
                        '${item.id}-min',
                        'Reps mín.',
                        '${item.repsMin ?? ''}',
                        (text) => item.repsMin = int.tryParse(text.trim()),
                      ),
                      _field(
                        '${item.id}-max',
                        'Reps máx.',
                        '${item.repsMax ?? ''}',
                        (text) => item.repsMax = int.tryParse(text.trim()),
                      ),
                    ],
                    _field(
                      '${item.id}-load',
                      'Carga (kg)',
                      item.loadKg == null ? '' : formatNumber(item.loadKg),
                      (text) => item.loadKg = parseDecimal(text),
                    ),
                    IconButton(
                      tooltip: 'Remover série',
                      icon: const Icon(Icons.remove_circle_outline),
                      onPressed: () {
                        exercise.sets.remove(item);
                        onChanged();
                      },
                    ),
                  ],
                ),
              ),
            Row(
              children: [
                TextButton.icon(
                  onPressed: exercise.sets.length >= 20
                      ? null
                      : () {
                          final last = exercise.sets.isEmpty ? null : exercise.sets.last;
                          exercise.sets.add(
                            PlannedSet(
                              repsMin: timed ? null : last?.repsMin ?? 10,
                              repsMax: timed ? null : last?.repsMax ?? 10,
                              loadKg: last?.loadKg,
                              durationSeconds: timed ? last?.durationSeconds ?? 30 : null,
                            ),
                          );
                          onChanged();
                        },
                  icon: const Icon(Icons.add),
                  label: const Text('Série'),
                ),
                const Spacer(),
                const Text('Descanso (s) '),
                SizedBox(
                  width: 80,
                  child: TextFormField(
                    initialValue: '${exercise.restSeconds}',
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(isDense: true),
                    onChanged: (text) {
                      exercise.restSeconds = (int.tryParse(text.trim()) ?? 0).clamp(0, 3600);
                      onChanged();
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
