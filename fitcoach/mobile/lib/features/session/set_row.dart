import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../domain/session.dart';

/// Registro de uma série: repetições ou tempo, carga e conclusão.
class SetRow extends StatelessWidget {
  const SetRow({
    super.key,
    required this.number,
    required this.log,
    required this.timed,
    required this.onEdited,
    required this.onToggle,
  });

  final int number;
  final SetLog log;
  final bool timed;
  final VoidCallback onEdited;
  final ValueChanged<bool> onToggle;

  Widget _field(String label, String value, ValueChanged<String> apply) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: TextFormField(
          initialValue: value,
          enabled: !log.isCompleted,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, isDense: true),
          onChanged: (text) {
            apply(text);
            onEdited();
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        children: [
          SizedBox(width: 28, child: Text('$number')),
          if (timed)
            _field(
              'Segundos',
              '${log.durationSeconds ?? ''}',
              (text) => log.durationSeconds = int.tryParse(text.trim()),
            )
          else
            _field(
              'Reps',
              '${log.reps ?? ''}',
              (text) => log.reps = int.tryParse(text.trim()),
            ),
          _field(
            'Carga (kg)',
            log.loadKg == null ? '' : formatNumber(log.loadKg),
            (text) => log.loadKg = parseDecimal(text),
          ),
          Checkbox(
            value: log.isCompleted,
            semanticLabel: 'Série $number concluída',
            onChanged: (value) => onToggle(value ?? false),
          ),
        ],
      ),
    );
  }
}
