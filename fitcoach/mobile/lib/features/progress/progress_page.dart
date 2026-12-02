import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/metrics.dart';
import '../../providers.dart';
import 'charts.dart';
import 'exercise_section.dart';
import 'weight_section.dart';

class ProgressPage extends ConsumerStatefulWidget {
  const ProgressPage({super.key});

  @override
  ConsumerState<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends ConsumerState<ProgressPage> {
  int _weeks = 12;

  String? _change(num current, num previous) {
    final percent = percentChange(current, previous);
    if (percent == null) return 'sem base anterior';
    return '${percent > 0 ? '+' : ''}${formatNumber(percent)}%';
  }

  @override
  Widget build(BuildContext context) {
    final completed = ref.watch(completedSessionsProvider);
    final end = today();
    final start = addDays(weekStart(end), -7 * (_weeks - 1));
    final inside = between(completed, start, end);
    final (previousStart, previousEnd) = previousPeriod(start, end);
    final current = totals(inside);
    final before = totals(between(completed, previousStart, previousEnd));
    final weekly = weeklySeries(inside, start, end);

    return Scaffold(
      appBar: AppBar(title: const Text('Evolução')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 4, label: Text('4 sem')),
              ButtonSegment(value: 12, label: Text('12 sem')),
              ButtonSegment(value: 26, label: Text('26 sem')),
              ButtonSegment(value: 52, label: Text('52 sem')),
            ],
            selected: {_weeks},
            onSelectionChanged: (selected) => setState(() => _weeks = selected.first),
          ),
          const SizedBox(height: 8),
          Text(
            'Comparação com ${formatDate(previousStart)} a ${formatDate(previousEnd)}',
          ),
          Wrap(
            children: [
              StatCard(
                label: 'Treinos',
                value: '${current.sessions}',
                detail: _change(current.sessions, before.sessions),
              ),
              StatCard(
                label: 'Tempo',
                value: formatClock(current.activeSeconds),
                detail: _change(current.activeSeconds, before.activeSeconds),
              ),
              StatCard(
                label: 'Séries',
                value: '${current.sets}',
                detail: _change(current.sets, before.sets),
              ),
              StatCard(
                label: 'Volume',
                value: '${formatNumber(current.volumeKg)} kg',
                detail: _change(current.volumeKg, before.volumeKg),
              ),
            ],
          ),
          const SectionTitle('Volume por semana (kg)'),
          if (current.volumeKg == 0)
            const Text('Sem séries com carga neste período.')
          else
            BarSeriesChart(
              unit: 'kg',
              points: [
                for (final week in weekly) (date: week.start, value: week.totals.volumeKg),
              ],
            ),
          const WeightSection(),
          ExerciseSection(sessions: inside),
          const SectionTitle('Treinos do período'),
          if (inside.isEmpty) const Text('Nenhum treino neste período.'),
          for (final session in inside)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(session.workoutName),
              subtitle: Text(
                '${formatDate(session.localDate)} · ${formatClock(session.activeSeconds)}',
              ),
              onTap: () => context.push('/session/${session.id}/summary'),
            ),
        ],
      ),
    );
  }
}
