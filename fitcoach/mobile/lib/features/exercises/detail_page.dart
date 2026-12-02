import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../domain/exercise.dart';
import '../../providers.dart';

class ExerciseDetailPage extends ConsumerWidget {
  const ExerciseDetailPage({super.key, required this.exerciseId});

  final String exerciseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalog = ref.watch(catalogProvider).value ?? Catalog.empty();
    final item = catalog.byId(exerciseId);
    if (item == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          icon: Icons.help_outline,
          message: 'Exercício não disponível no aparelho.',
        ),
      );
    }
    String group(String slug) => catalog.groups[slug] ?? slug;
    final target = item.isTimed
        ? '${item.defaultSets} séries de ${item.durationSeconds} s'
        : '${item.defaultSets} séries de ${item.repsMin} a ${item.repsMax} repetições';
    return Scaffold(
      appBar: AppBar(title: Text(item.name)),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Só há imagem quando o servidor informa mídia com licença.
          if (item.imageUrl.isNotEmpty && item.mediaLicense.isNotEmpty) ...[
            Image.network(
              item.imageUrl,
              semanticLabel: item.name,
              errorBuilder: (context, error, stack) =>
                  const Text('Imagem indisponível sem conexão.'),
            ),
            Text(item.mediaAttribution, style: Theme.of(context).textTheme.bodySmall),
          ],
          Text(item.description),
          const SectionTitle('Músculos'),
          Text('Principal: ${group(item.primaryGroup)}'),
          if (item.secondaryGroups.isNotEmpty)
            Text('Secundários: ${item.secondaryGroups.map(group).join(', ')}'),
          const SectionTitle('Equipamento e nível'),
          Text(item.equipment.map((slug) => catalog.equipment[slug] ?? slug).join(', ')),
          Text(difficultyNames[item.difficulty] ?? item.difficulty),
          const SectionTitle('Como fazer'),
          for (final (index, step) in item.instructions.indexed)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text('${index + 1}. $step'),
            ),
          const SectionTitle('Sugestão'),
          Text(target),
          Text('Descanso: ${item.restSeconds} s'),
        ],
      ),
    );
  }
}
