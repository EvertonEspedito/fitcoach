import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/sync/collections.dart';
import '../../core/sync/record_store.dart';
import '../../core/widgets.dart';
import '../../domain/session.dart';
import '../../domain/session_logic.dart';
import '../../domain/workout.dart';
import '../../providers.dart';

/// Inicia um treino, ou retoma o que já está aberto.
Future<void> startWorkout(BuildContext context, WidgetRef ref, [Workout? workout]) async {
  final store = ref.read(recordStoreProvider);
  // Consulta o banco: o provedor pode estar pausado em uma aba escondida.
  final open = (await store.all(Collections.sessions))
      .where(
        (record) =>
            record.status != SyncStatus.pendingDelete && record.data[deletedMarker] != true,
      )
      .map((record) => WorkoutSession.fromJson(record.data))
      .where((item) => item.isOpen)
      .firstOrNull;
  if (!context.mounted) return;
  if (open != null) {
    showMessage(context, 'Encerre ou descarte o treino aberto antes de iniciar outro.');
    context.push('/session/${open.id}');
    return;
  }
  final session = startSession(DateTime.now(), workout);
  await store.save(Collections.sessions, session.toJson());
  if (context.mounted) context.push('/session/${session.id}');
}
