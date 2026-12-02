import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/sync/collections.dart';
import '../../core/widgets.dart';
import '../../domain/measurement.dart';
import '../../providers.dart';
import 'charts.dart';

/// Registro e evolução do peso. Há um valor por dia.
class WeightSection extends ConsumerStatefulWidget {
  const WeightSection({super.key});

  @override
  ConsumerState<WeightSection> createState() => _WeightSectionState();
}

class _WeightSectionState extends ConsumerState<WeightSection> {
  final _weight = TextEditingController();

  @override
  void dispose() {
    _weight.dispose();
    super.dispose();
  }

  Future<void> _save(List<Measurement> items) async {
    final value = parseDecimal(_weight.text);
    if (value == null || value < 20 || value > 400) {
      return showMessage(context, 'Peso entre 20 e 400 kg.');
    }
    final date = today();
    final existing = items.where((item) => item.measuredOn == date).lastOrNull;
    final measurement = Measurement(
      id: existing?.id,
      measuredOn: date,
      weightKg: (value * 100).round() / 100,
    );
    final store = ref.read(recordStoreProvider);
    final sync = ref.read(syncProvider.notifier);
    _weight.clear();
    FocusScope.of(context).unfocus();
    await store.save(Collections.measurements, measurement.toJson());
    sync.syncNow();
  }

  Future<void> _delete(Measurement item) async {
    final accepted = await confirmAction(
      context,
      title: 'Excluir registro?',
      message: '${formatDate(item.measuredOn)}: ${formatNumber(item.weightKg)} kg',
      confirmLabel: 'Excluir',
    );
    if (!accepted || !mounted) return;
    final sync = ref.read(syncProvider.notifier);
    await ref.read(recordStoreProvider).remove(Collections.measurements, item.id);
    sync.syncNow();
  }

  @override
  Widget build(BuildContext context) {
    final items = ref.watch(measurementsProvider).value ?? const <Measurement>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionTitle('Peso corporal'),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Peso de hoje (kg)'),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton(onPressed: () => _save(items), child: const Text('Registrar')),
          ],
        ),
        if (items.length >= 2)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: LineSeriesChart(
              unit: 'kg',
              points: [
                for (final item in items) (date: item.measuredOn, value: item.weightKg),
              ],
            ),
          ),
        for (final item in items.reversed.take(5))
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            title: Text('${formatNumber(item.weightKg)} kg'),
            subtitle: Text(formatDate(item.measuredOn)),
            trailing: IconButton(
              tooltip: 'Excluir registro',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(item),
            ),
          ),
      ],
    );
  }
}
