import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/collections.dart';
import '../../core/widgets.dart';
import '../../domain/metrics.dart';
import '../../domain/session.dart';
import '../../providers.dart';

class SessionSummaryPage extends ConsumerWidget {
  const SessionSummaryPage({super.key, required this.sessionId});

  final String sessionId;

  String _describe(SetLog log) {
    final amount =
        log.reps != null ? '${log.reps} reps' : '${log.durationSeconds ?? 0} s';
    return log.loadKg == null ? amount : '$amount · ${formatNumber(log.loadKg)} kg';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final session = (ref.watch(sessionsProvider).value ?? const <WorkoutSession>[])
        .where((item) => item.id == sessionId)
        .firstOrNull;
    if (session == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.history, message: 'Sessão não encontrada.'),
      );
    }
    final result = totals([session]);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Resumo do treino'),
        actions: [
          IconButton(
            tooltip: 'Excluir do histórico',
            icon: const Icon(Icons.delete_outline),
            onPressed: () async {
              final accepted = await confirmAction(
                context,
                title: 'Excluir sessão?',
                message: 'Ela sairá do histórico e dos gráficos.',
                confirmLabel: 'Excluir',
              );
              if (!accepted || !context.mounted) return;
              final store = ref.read(recordStoreProvider);
              final sync = ref.read(syncProvider.notifier);
              context.pop();
              await store.remove(Collections.sessions, sessionId);
              await sync.syncNow();
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(session.workoutName, style: Theme.of(context).textTheme.headlineSmall),
          Text(formatDate(session.localDate)),
          const SizedBox(height: 12),
          Wrap(
            children: [
              StatCard(label: 'Duração', value: formatClock(session.activeSeconds)),
              StatCard(label: 'Séries', value: '${result.sets}'),
              StatCard(label: 'Repetições', value: '${result.reps}'),
              StatCard(label: 'Volume', value: '${formatNumber(result.volumeKg)} kg'),
            ],
          ),
          for (final exercise in session.exercises) ...[
            SectionTitle(exercise.exerciseName),
            if (!exercise.sets.any((item) => item.isCompleted))
              const Text('Nenhuma série concluída.'),
            for (final log in exercise.sets.where((item) => item.isCompleted))
              Text(_describe(log)),
          ],
          const SizedBox(height: 24),
          FilledButton(onPressed: () => context.go('/'), child: const Text('Ir para o início')),
        ],
      ),
    );
  }
}
