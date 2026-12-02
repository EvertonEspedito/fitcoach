import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/collections.dart';
import '../../core/widgets.dart';
import '../../domain/exercise.dart';
import '../../domain/workout.dart';
import '../../providers.dart';
import '../exercises/library_page.dart';
import 'exercise_editor.dart';

/// Cria ou edita um treino. Grava no aparelho e sincroniza depois.
class WorkoutEditorPage extends ConsumerStatefulWidget {
  const WorkoutEditorPage({super.key, this.workoutId});

  final String? workoutId;

  @override
  ConsumerState<WorkoutEditorPage> createState() => _WorkoutEditorPageState();
}

class _WorkoutEditorPageState extends ConsumerState<WorkoutEditorPage> {
  final _name = TextEditingController();
  final _notes = TextEditingController();
  Workout? _workout;
  bool _loading = true;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _name.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final id = widget.workoutId;
    Workout? workout = Workout();
    if (id != null) {
      final record = await ref.read(recordStoreProvider).find(Collections.workouts, id);
      workout = record == null ? null : Workout.fromJson(record.data);
    }
    if (!mounted) return;
    setState(() {
      _workout = workout;
      _name.text = workout?.name ?? '';
      _notes.text = workout?.notes ?? '';
      _loading = false;
    });
  }

  void _edit(VoidCallback change) => setState(() {
        change();
        _changed = true;
      });

  Future<void> _addExercise() async {
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => const ExerciseLibraryPage(picker: true)),
    );
    final workout = _workout;
    if (picked == null || workout == null || !mounted) return;
    if (workout.exercises.length >= 40) {
      return showMessage(context, 'Limite de 40 exercícios por treino.');
    }
    _edit(() {
      workout.exercises.add(
        WorkoutExercise(
          exerciseId: picked.id,
          exerciseName: picked.name,
          restSeconds: picked.restSeconds,
          sets: [
            for (var i = 0; i < picked.defaultSets; i++)
              PlannedSet(
                repsMin: picked.isTimed ? null : picked.repsMin ?? 10,
                repsMax: picked.isTimed ? null : picked.repsMax ?? 10,
                durationSeconds: picked.isTimed ? picked.durationSeconds ?? 30 : null,
              ),
          ],
        ),
      );
    });
  }

  Future<void> _save() async {
    final workout = _workout!;
    workout
      ..name = _name.text.trim()
      ..notes = _notes.text.trim();
    if (workout.name.isEmpty) return showMessage(context, 'Dê um nome ao treino.');
    for (final exercise in workout.exercises) {
      if (exercise.sets.isEmpty) {
        return showMessage(context, '${exercise.exerciseName}: adicione uma série.');
      }
      for (final item in exercise.sets) {
        final problem = item.validate();
        if (problem != null) {
          return showMessage(context, '${exercise.exerciseName}: $problem');
        }
        if (item.durationSeconds == null) {
          item
            ..repsMin = item.repsMin ?? item.repsMax
            ..repsMax = item.repsMax ?? item.repsMin;
        }
      }
    }
    await ref.read(recordStoreProvider).save(Collections.workouts, workout.toJson());
    ref.read(syncProvider.notifier).syncNow();
    if (!mounted) return;
    setState(() => _changed = false);
    // Sai só depois de o PopScope receber o novo estado.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Future<void> _delete() async {
    final accepted = await confirmAction(
      context,
      title: 'Excluir treino?',
      message: 'O histórico das sessões já feitas será mantido.',
      confirmLabel: 'Excluir',
    );
    if (!accepted || !mounted) return;
    await ref.read(recordStoreProvider).remove(Collections.workouts, widget.workoutId!);
    ref.read(syncProvider.notifier).syncNow();
    if (!mounted) return;
    setState(() => _changed = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Future<void> _leave() async {
    final discard = await confirmAction(
      context,
      title: 'Descartar alterações?',
      message: 'O que não foi salvo será perdido.',
      confirmLabel: 'Descartar',
    );
    if (!discard || !mounted) return;
    setState(() => _changed = false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final workout = _workout;
    if (_loading || workout == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(icon: Icons.error_outline, message: 'Treino não encontrado.'),
      );
    }
    final catalog = ref.watch(catalogProvider).value ?? Catalog.empty();
    return PopScope(
      canPop: !_changed,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.workoutId == null ? 'Novo treino' : 'Editar treino'),
          actions: [
            if (widget.workoutId != null)
              IconButton(
                tooltip: 'Excluir',
                icon: const Icon(Icons.delete_outline),
                onPressed: _delete,
              ),
            TextButton(onPressed: _save, child: const Text('Salvar')),
          ],
        ),
        body: ReorderableListView.builder(
          padding: const EdgeInsets.all(16),
          buildDefaultDragHandles: false,
          header: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _name,
                maxLength: 80,
                decoration: const InputDecoration(labelText: 'Nome do treino'),
                onChanged: (_) => _edit(() {}),
              ),
              TextField(
                controller: _notes,
                maxLength: 2000,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Observações'),
                onChanged: (_) => _edit(() {}),
              ),
              const Text('Dias da semana'),
              Wrap(
                spacing: 8,
                children: [
                  for (var day = 0; day < 7; day++)
                    FilterChip(
                      label: Text(weekdayNames[day]),
                      selected: workout.weekdays.contains(day),
                      onSelected: (selected) => _edit(() {
                        if (selected) {
                          workout.weekdays.add(day);
                        } else {
                          workout.weekdays.remove(day);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
          footer: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: OutlinedButton.icon(
              onPressed: _addExercise,
              icon: const Icon(Icons.add),
              label: const Text('Adicionar exercício'),
            ),
          ),
          itemCount: workout.exercises.length,
          onReorderItem: (oldIndex, newIndex) => _edit(() {
            final moved = workout.exercises.removeAt(oldIndex);
            workout.exercises.insert(newIndex, moved);
          }),
          itemBuilder: (context, index) {
            final exercise = workout.exercises[index];
            return ExerciseEditor(
              key: ValueKey(exercise.id),
              index: index,
              exercise: exercise,
              timed: catalog.byId(exercise.exerciseId)?.isTimed ??
                  exercise.sets.any((item) => item.durationSeconds != null),
              onChanged: () => _edit(() {}),
              onRemove: () => _edit(() => workout.exercises.removeAt(index)),
            );
          },
        ),
      ),
    );
  }
}
