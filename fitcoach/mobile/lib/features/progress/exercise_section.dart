import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/metrics.dart';
import '../../domain/session.dart';
import 'charts.dart';

/// Evolução de carga de um exercício no período escolhido.
class ExerciseSection extends StatefulWidget {
  const ExerciseSection({super.key, required this.sessions});

  final List<WorkoutSession> sessions;

  @override
  State<ExerciseSection> createState() => _ExerciseSectionState();
}

class _ExerciseSectionState extends State<ExerciseSection> {
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final names = <String, String>{
      for (final session in widget.sessions)
        for (final exercise in session.exercises)
          if (exercise.sets.any((item) => item.isCompleted))
            exercise.exerciseId: exercise.exerciseName,
    };
    if (names.isEmpty) return const SizedBox.shrink();
    final selected = names.containsKey(_selected) ? _selected! : names.keys.first;
    final history = exerciseHistory(widget.sessions, selected);
    final loads = <DatedValue>[
      for (final point in history)
        if (point.bestLoadKg != null) (date: point.date, value: point.bestLoadKg!),
    ];
    final maximums = <DatedValue>[
      for (final point in history)
        if (point.estimatedMaxKg != null) (date: point.date, value: point.estimatedMaxKg!),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Por exercício'),
        DropdownButtonFormField<String>(
          // A chave recria o campo quando a opção escolhida sai do período.
          key: ValueKey(selected),
          initialValue: selected,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Exercício'),
          items: [
            for (final entry in names.entries)
              DropdownMenuItem(value: entry.key, child: Text(entry.value)),
          ],
          onChanged: (value) => setState(() => _selected = value),
        ),
        if (loads.isEmpty) const Text('Sem cargas registradas para este exercício.'),
        if (loads.isNotEmpty) ...[
          Text('Maior carga: ${formatNumber(loads.last.value)} kg no último treino'),
          LineSeriesChart(points: loads, unit: 'kg'),
        ],
        if (maximums.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('1RM estimada (Epley): ${formatNumber(maximums.last.value)} kg'),
          const Text('É uma estimativa; não é uma carga recomendada para testar.'),
          LineSeriesChart(points: maximums, unit: 'kg'),
        ],
      ],
    );
  }
}
