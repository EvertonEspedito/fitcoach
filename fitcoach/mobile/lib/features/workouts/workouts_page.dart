import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/workout.dart';
import '../../providers.dart';
import '../session/start_workout.dart';

class WorkoutsPage extends ConsumerWidget {
  const WorkoutsPage({super.key});

  String _summary(Workout workout) {
    final days = workout.weekdays.map((day) => weekdayNames[day]).join(', ');
    final count = '${workout.exercises.length} exercício(s)';
    return days.isEmpty ? count : '$count · $days';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workouts = ref.watch(workoutsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Treinos'),
        actions: [
          TextButton(
            onPressed: () => startWorkout(context, ref),
            child: const Text('Treino livre'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => context.push('/workouts/new'),
        icon: const Icon(Icons.add),
        label: const Text('Novo treino'),
      ),
      body: workouts.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyState(icon: Icons.error_outline, message: errorText(error)),
        data: (items) => RefreshIndicator(
          onRefresh: () => ref.read(syncProvider.notifier).syncNow(),
          child: items.isEmpty
              ? ListView(
                  children: const [
                    EmptyState(
                      icon: Icons.fitness_center,
                      message: 'Crie seu primeiro treino.',
                    ),
                  ],
                )
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(8, 8, 8, 88),
                  itemCount: items.length,
                  itemBuilder: (context, index) {
                    final workout = items[index];
                    return Card(
                      child: ListTile(
                        title: Text(workout.name),
                        subtitle: Text(_summary(workout)),
                        onTap: () => context.push('/workouts/${workout.id}'),
                        trailing: IconButton(
                          tooltip: 'Iniciar treino',
                          icon: const Icon(Icons.play_circle_fill),
                          onPressed: workout.exercises.isEmpty
                              ? null
                              : () => startWorkout(context, ref, workout),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }
}
