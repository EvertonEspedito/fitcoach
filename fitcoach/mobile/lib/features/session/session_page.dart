import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/collections.dart';
import '../../core/widgets.dart';
import '../../domain/exercise.dart';
import '../../domain/session.dart';
import '../../domain/session_logic.dart';
import '../../providers.dart';
import '../exercises/library_page.dart';
import 'set_row.dart';

/// Execução do treino. Cada alteração é gravada no aparelho na hora.
class SessionPage extends ConsumerStatefulWidget {
  const SessionPage({super.key, required this.sessionId});

  final String sessionId;

  @override
  ConsumerState<SessionPage> createState() => _SessionPageState();
}

class _SessionPageState extends ConsumerState<SessionPage> {
  WorkoutSession? _session;
  bool _loading = true;
  Timer? _ticker;
  DateTime? _restEnds;

  @override
  void initState() {
    super.initState();
    _load();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final record = await ref
        .read(recordStoreProvider)
        .find(Collections.sessions, widget.sessionId);
    if (!mounted) return;
    setState(() {
      _session = record == null ? null : WorkoutSession.fromJson(record.data);
      _loading = false;
    });
  }

  void _tick() {
    if (!mounted) return;
    final rest = _restEnds;
    // Baseado no horário de término: continua certo se o app ficar em segundo plano.
    if (rest != null && !rest.isAfter(DateTime.now())) {
      _restEnds = null;
      HapticFeedback.vibrate();
      SystemSound.play(SystemSoundType.alert);
      showMessage(context, 'Descanso encerrado.');
    }
    setState(() {});
  }

  Future<void> _save() {
    return ref.read(recordStoreProvider).save(Collections.sessions, _session!.toJson());
  }

  void _change(VoidCallback change) {
    setState(change);
    _save();
  }

  void _toggle(SessionExercise exercise, SetLog log, bool completed) {
    final problem = setCompleted(log, completed, DateTime.now());
    if (problem != null) return showMessage(context, problem);
    _change(() {
      if (completed && exercise.restSeconds > 0) {
        _restEnds = DateTime.now().add(Duration(seconds: exercise.restSeconds));
      }
    });
  }

  Future<void> _pauseOrResume() async {
    final session = _session!;
    setState(() {
      if (session.status == SessionStatus.paused) {
        resumeSession(session, DateTime.now());
      } else {
        pauseSession(session, DateTime.now());
        _restEnds = null;
      }
    });
    await _save();
    if (mounted) ref.read(syncProvider.notifier).syncNow();
  }

  Future<void> _finish() async {
    final session = _session!;
    final pending = session.exercises
        .expand((item) => item.sets)
        .where((item) => !item.isCompleted)
        .length;
    final accepted = await confirmAction(
      context,
      title: 'Finalizar treino?',
      message: pending == 0
          ? 'Todas as séries foram concluídas.'
          : '$pending série(s) não marcada(s) ficarão fora do resumo.',
      confirmLabel: 'Finalizar',
    );
    if (!accepted || !mounted) return;
    sanitizeSets(session);
    finishSession(session, DateTime.now());
    await _save();
    if (!mounted) return;
    ref.read(syncProvider.notifier).syncNow();
    context.pushReplacement('/session/${session.id}/summary');
  }

  Future<void> _discard() async {
    final accepted = await confirmAction(
      context,
      title: 'Descartar treino?',
      message: 'O que foi registrado nesta sessão será apagado.',
      confirmLabel: 'Descartar',
    );
    if (!accepted || !mounted) return;
    _ticker?.cancel();
    await ref.read(recordStoreProvider).remove(Collections.sessions, widget.sessionId);
    if (!mounted) return;
    ref.read(syncProvider.notifier).syncNow();
    context.pop();
  }

  Future<void> _addExercise() async {
    final picked = await Navigator.of(context).push<Exercise>(
      MaterialPageRoute(builder: (_) => const ExerciseLibraryPage(picker: true)),
    );
    if (picked == null || !mounted) return;
    _change(() {
      _session!.exercises.add(
        SessionExercise(
          exerciseId: picked.id,
          exerciseName: picked.name,
          restSeconds: picked.restSeconds,
          sets: [
            SetLog(
              reps: picked.isTimed ? null : picked.repsMin,
              durationSeconds: picked.isTimed ? picked.durationSeconds : null,
            ),
          ],
        ),
      );
    });
  }

  Widget _restBar() {
    final rest = _restEnds!;
    final left = (rest.difference(DateTime.now()).inMilliseconds / 1000).ceil();
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: SafeArea(
        top: false,
        child: ListTile(
          leading: const Icon(Icons.timer),
          title: Text('Descanso ${formatClock(left < 0 ? 0 : left)}'),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: () =>
                    setState(() => _restEnds = rest.add(const Duration(seconds: 15))),
                child: const Text('+15 s'),
              ),
              TextButton(
                onPressed: () => setState(() => _restEnds = null),
                child: const Text('Pular'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (_loading || session == null || !session.isOpen) {
      return Scaffold(
        appBar: AppBar(),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : const EmptyState(icon: Icons.check, message: 'Este treino não está aberto.'),
      );
    }
    final catalog = ref.watch(catalogProvider).value ?? Catalog.empty();
    final paused = session.status == SessionStatus.paused;
    return Scaffold(
      appBar: AppBar(
        title: Text(session.workoutName),
        actions: [
          IconButton(
            tooltip: paused ? 'Retomar' : 'Pausar',
            icon: Icon(paused ? Icons.play_arrow : Icons.pause),
            onPressed: _pauseOrResume,
          ),
          IconButton(
            tooltip: 'Descartar',
            icon: const Icon(Icons.delete_outline),
            onPressed: _discard,
          ),
        ],
      ),
      bottomNavigationBar: _restEnds == null ? null : _restBar(),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Text(
              formatClock(elapsedSeconds(session, DateTime.now())),
              style: Theme.of(context).textTheme.displayMedium,
            ),
          ),
          if (paused) const Center(child: Text('Treino pausado')),
          for (final exercise in session.exercises)
            Card(
              key: ValueKey(exercise.id),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(exercise.exerciseName, style: Theme.of(context).textTheme.titleMedium),
                    Text('Descanso: ${exercise.restSeconds} s'),
                    for (final (position, log) in exercise.sets.indexed)
                      SetRow(
                        key: ValueKey(log.id),
                        number: position + 1,
                        log: log,
                        timed: catalog.byId(exercise.exerciseId)?.isTimed ??
                            log.durationSeconds != null,
                        onEdited: () => _change(() {}),
                        onToggle: (value) => _toggle(exercise, log, value),
                      ),
                    TextButton.icon(
                      onPressed: exercise.sets.length >= 50
                          ? null
                          : () => _change(
                                () => exercise.sets.add(
                                  nextSet(
                                    exercise,
                                    timed:
                                        catalog.byId(exercise.exerciseId)?.isTimed ?? false,
                                  ),
                                ),
                              ),
                      icon: const Icon(Icons.add),
                      label: const Text('Série'),
                    ),
                  ],
                ),
              ),
            ),
          OutlinedButton.icon(
            onPressed: session.exercises.length >= 60 ? null : _addExercise,
            icon: const Icon(Icons.add),
            label: const Text('Adicionar exercício'),
          ),
          const SizedBox(height: 12),
          FilledButton(onPressed: _finish, child: const Text('Finalizar treino')),
        ],
      ),
    );
  }
}
