import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/measurement.dart';
import '../../domain/metrics.dart';
import '../../domain/session.dart';
import '../../domain/workout.dart';
import '../../providers.dart';
import '../session/start_workout.dart';

/// Painel inicial, calculado com os dados do aparelho.
class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final sessions = ref.watch(sessionsProvider).value ?? const <WorkoutSession>[];
    final completed = ref.watch(completedSessionsProvider);
    final workouts = ref.watch(workoutsProvider).value ?? const <Workout>[];
    final inactive = ref.watch(inactivePlansProvider).value ?? const <String>{};
    final measurements = ref.watch(measurementsProvider).value ?? const <Measurement>[];
    final unsynced = ref.watch(unsyncedProvider).value?.length ?? 0;
    final sync = ref.watch(syncProvider);

    final now = today();
    // Treinos avulsos e os do plano ativo.
    final scheduled = workouts
        .where((item) => item.planId == null || !inactive.contains(item.planId))
        .toList();
    final schedule = scheduleFor(scheduled, now);
    final start = weekStart(now);
    final week = totals(between(completed, start, addDays(start, 6)));
    final trainedDays =
        between(completed, start, addDays(start, 6)).map((item) => item.localDate).toSet();
    final plannedDays = {for (final item in scheduled) ...item.weekdays}.length;
    final streak = currentStreakWeeks(completed.map((item) => item.localDate), now);
    final month = measurements
        .where((item) => !item.measuredOn.isBefore(addDays(now, -30)))
        .toList();
    final change =
        month.length < 2 ? null : month.last.weightKg - month.first.weightKg;
    final open = sessions.where((item) => item.isOpen).firstOrNull;
    final doneToday = {
      for (final item in completed)
        if (item.localDate == now) item.workoutId,
    };
    final firstName = ((user?['name'] as String?) ?? '').split(' ').first;

    return Scaffold(
      appBar: AppBar(
        title: Text(firstName.isEmpty ? 'FitCoach' : 'Olá, $firstName'),
        actions: [
          IconButton(
            tooltip: 'Sincronização',
            icon: Badge(
              isLabelVisible: unsynced > 0,
              label: Text('$unsynced'),
              child: Icon(
                sync.running
                    ? Icons.sync
                    : sync.message != null
                        ? Icons.cloud_off
                        : Icons.cloud_done,
              ),
            ),
            onPressed: () => context.push('/sync'),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (open != null)
              Card(
                color: Theme.of(context).colorScheme.secondaryContainer,
                child: ListTile(
                  leading: const Icon(Icons.timer),
                  title: Text('Treino aberto: ${open.workoutName}'),
                  subtitle: const Text('Toque para continuar'),
                  onTap: () => context.push('/session/${open.id}'),
                ),
              ),
            const SectionTitle('Hoje'),
            if (schedule.today.isEmpty) const Text('Nenhum treino marcado para hoje.'),
            for (final workout in schedule.today)
              Card(
                child: ListTile(
                  title: Text(workout.name),
                  subtitle: Text(
                    doneToday.contains(workout.id)
                        ? 'Concluído hoje'
                        : '${workout.exercises.length} exercício(s)',
                  ),
                  trailing: Icon(
                    doneToday.contains(workout.id) ? Icons.check_circle : Icons.play_circle_fill,
                  ),
                  onTap: () => startWorkout(context, ref, workout),
                ),
              ),
            if (schedule.nextDate != null)
              Text(
                'Próximo: ${weekdayNames[schedule.nextDate!.weekday - 1]} '
                '${formatShortDate(schedule.nextDate!)} · '
                '${schedule.next.map((item) => item.name).join(', ')}',
              ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => startWorkout(context, ref),
              icon: const Icon(Icons.play_arrow),
              label: const Text('Treino livre'),
            ),
            const SectionTitle('Esta semana'),
            Wrap(
              children: [
                StatCard(
                  label: 'Dias treinados',
                  value: '${trainedDays.length}',
                  detail: plannedDays == 0 ? null : 'de $plannedDays planejados',
                ),
                StatCard(label: 'Tempo', value: formatClock(week.activeSeconds)),
                StatCard(label: 'Volume', value: '${formatNumber(week.volumeKg)} kg'),
                StatCard(label: 'Semanas seguidas', value: '$streak'),
                StatCard(label: 'Treinos no total', value: '${completed.length}'),
                if (measurements.isNotEmpty)
                  StatCard(
                    label: 'Peso',
                    value: '${formatNumber(measurements.last.weightKg)} kg',
                    detail: change == null
                        ? null
                        : '${change > 0 ? '+' : ''}${formatNumber(change)} kg em 30 dias',
                  ),
              ],
            ),
            const SectionTitle('Últimos treinos'),
            if (completed.isEmpty) const Text('Seus treinos concluídos aparecem aqui.'),
            for (final session in completed.take(5))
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
      ),
    );
  }
}
