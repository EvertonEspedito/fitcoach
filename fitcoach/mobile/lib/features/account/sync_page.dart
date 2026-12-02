import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/collections.dart';
import '../../core/sync/record_store.dart';
import '../../core/sync/sync_engine.dart';
import '../../core/widgets.dart';
import '../../providers.dart';

const Map<String, String> _kinds = {
  Collections.workouts: 'Treino',
  Collections.sessions: 'Sessão',
  Collections.measurements: 'Peso',
  Collections.plans: 'Plano',
};

const Map<SyncStatus, String> _statuses = {
  SyncStatus.pendingCreate: 'aguardando envio',
  SyncStatus.pendingUpdate: 'alteração aguardando envio',
  SyncStatus.pendingDelete: 'exclusão aguardando envio',
  SyncStatus.conflict: 'conflito: escolha uma versão',
  SyncStatus.error: 'recusado pelo servidor',
};

String _title(LocalRecord record, Map<String, dynamic> data) {
  final kind = _kinds[record.collection] ?? record.collection;
  final detail = data['name'] ??
      data['workout_name'] ??
      (data['weight_kg'] == null ? null : '${data['weight_kg']} kg em ${data['measured_on']}');
  return detail == null ? kind : '$kind: $detail';
}

/// Estado da sincronização e solução de conflitos e recusas.
class SyncPage extends ConsumerWidget {
  const SyncPage({super.key});

  Future<void> _apply(
    BuildContext context,
    WidgetRef ref,
    Future<void> Function(SyncEngine engine, RecordStore store) action,
  ) async {
    final store = ref.read(recordStoreProvider);
    final engine = SyncEngine(ref.read(apiProvider), store);
    final sync = ref.read(syncProvider.notifier);
    try {
      await action(engine, store);
      await sync.syncNow();
    } catch (error) {
      if (context.mounted) showMessage(context, errorText(error));
    }
  }

  List<Widget> _actions(BuildContext context, WidgetRef ref, LocalRecord record) {
    if (record.status == SyncStatus.conflict) {
      return [
        OutlinedButton(
          onPressed: () => _apply(
            context,
            ref,
            (engine, _) => engine.resolve(record, keepLocal: true),
          ),
          child: const Text('Manter a minha'),
        ),
        OutlinedButton(
          onPressed: () => _apply(
            context,
            ref,
            (engine, _) => engine.resolve(record, keepLocal: false),
          ),
          child: const Text('Usar a do servidor'),
        ),
      ];
    }
    if (record.status == SyncStatus.error) {
      return [
        OutlinedButton(
          onPressed: () => _apply(
            context,
            ref,
            (_, store) => store.put(
              record.copyWith(
                status: record.version == null
                    ? SyncStatus.pendingCreate
                    : SyncStatus.pendingUpdate,
                error: () => null,
                revision: record.revision + 1,
              ),
            ),
          ),
          child: const Text('Tentar de novo'),
        ),
        TextButton(
          onPressed: () async {
            final accepted = await confirmAction(
              context,
              title: 'Descartar alteração?',
              message: 'O que está só neste aparelho será perdido.',
              confirmLabel: 'Descartar',
            );
            if (accepted && context.mounted) {
              await _apply(context, ref, (engine, _) => engine.discard(record));
            }
          },
          child: const Text('Descartar'),
        ),
      ];
    }
    return const [];
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(syncProvider);
    final records = ref.watch(unsyncedProvider).value ?? const <LocalRecord>[];
    final last = sync.lastSuccess;
    return Scaffold(
      appBar: AppBar(title: const Text('Sincronização')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            last == null
                ? 'Ainda não sincronizado nesta sessão.'
                : 'Última sincronização: ${formatDate(last)} às '
                    '${last.hour.toString().padLeft(2, '0')}:'
                    '${last.minute.toString().padLeft(2, '0')}',
          ),
          if (sync.message != null) Text(sync.message!),
          const SizedBox(height: 12),
          BusyButton(
            busy: sync.running,
            label: 'Sincronizar agora',
            onPressed: () => ref.read(syncProvider.notifier).syncNow(),
          ),
          const SectionTitle('Pendências'),
          if (records.isEmpty) const Text('Tudo enviado.'),
          for (final record in records)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _title(record, record.data),
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      record.collection == Collections.sessions &&
                              record.data['status'] == 'in_progress'
                          ? 'treino em andamento: será enviado ao pausar ou finalizar'
                          : _statuses[record.status] ?? '',
                    ),
                    if (record.error != null) Text(record.error!),
                    if (record.status == SyncStatus.conflict) ...[
                      Text(
                        record.data[deletedMarker] == true
                            ? 'Neste aparelho: excluído.'
                            : 'Neste aparelho: ${_title(record, record.data)}',
                      ),
                      Text(
                        record.serverData == null
                            ? 'No servidor: excluído.'
                            : 'No servidor: ${_title(record, record.serverData!)}',
                      ),
                    ],
                    Wrap(spacing: 8, children: _actions(context, ref, record)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
