import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../domain/exercise.dart';
import '../../providers.dart';

/// Biblioteca com busca e filtros, que funciona sem conexão.
/// Com [picker], tocar em um exercício o devolve à tela anterior.
class ExerciseLibraryPage extends ConsumerStatefulWidget {
  const ExerciseLibraryPage({super.key, this.picker = false});

  final bool picker;

  @override
  ConsumerState<ExerciseLibraryPage> createState() => _ExerciseLibraryPageState();
}

class _ExerciseLibraryPageState extends ConsumerState<ExerciseLibraryPage> {
  String _search = '';
  String? _group;
  String? _equipment;
  String? _difficulty;

  List<Exercise> _filter(Catalog catalog) {
    final terms = normalizeText(_search).split(' ').where((term) => term.isNotEmpty);
    return catalog.exercises.where((item) {
      if (!item.isActive) return false;
      if (_group != null && item.primaryGroup != _group) return false;
      if (_equipment != null && !item.equipment.contains(_equipment)) return false;
      if (_difficulty != null && item.difficulty != _difficulty) return false;
      final text = normalizeText('${item.name} ${item.description}');
      return terms.every(text.contains);
    }).toList();
  }

  Widget _dropdown(
    String label,
    String? value,
    Map<String, String> options,
    ValueChanged<String?> onChanged,
  ) {
    return Expanded(
      child: DropdownButtonFormField<String?>(
        initialValue: value,
        isExpanded: true,
        decoration: InputDecoration(labelText: label),
        items: [
          const DropdownMenuItem<String?>(child: Text('Todos')),
          for (final entry in options.entries)
            DropdownMenuItem<String?>(
              value: entry.key,
              child: Text(entry.value, overflow: TextOverflow.ellipsis),
            ),
        ],
        onChanged: (selected) => setState(() => onChanged(selected)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value ?? Catalog.empty();
    final results = _filter(catalog);
    return Scaffold(
      appBar: AppBar(title: Text(widget.picker ? 'Escolher exercício' : 'Exercícios')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Column(
              children: [
                TextField(
                  decoration: const InputDecoration(
                    labelText: 'Buscar',
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (value) => setState(() => _search = value),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _dropdown('Equipamento', _equipment, catalog.equipment,
                        (value) => _equipment = value),
                    const SizedBox(width: 8),
                    _dropdown('Dificuldade', _difficulty, difficultyNames,
                        (value) => _difficulty = value),
                  ],
                ),
              ],
            ),
          ),
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final entry in catalog.groups.entries)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilterChip(
                      label: Text(entry.value),
                      selected: _group == entry.key,
                      onSelected: (selected) =>
                          setState(() => _group = selected ? entry.key : null),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: catalog.isEmpty
                ? EmptyState(
                    icon: Icons.cloud_download,
                    message: 'O catálogo ainda não foi baixado. Conecte-se à internet.',
                    action: FilledButton(
                      onPressed: () => ref.read(syncProvider.notifier).syncNow(),
                      child: const Text('Tentar agora'),
                    ),
                  )
                : results.isEmpty
                    ? const EmptyState(
                        icon: Icons.search_off,
                        message: 'Nenhum exercício encontrado.',
                      )
                    : ListView.builder(
                        itemCount: results.length,
                        itemBuilder: (context, index) {
                          final item = results[index];
                          return ListTile(
                            title: Text(item.name),
                            subtitle: Text(
                              '${catalog.groups[item.primaryGroup] ?? item.primaryGroup} · '
                              '${difficultyNames[item.difficulty] ?? item.difficulty}',
                            ),
                            trailing: widget.picker
                                ? IconButton(
                                    tooltip: 'Ver detalhes',
                                    icon: const Icon(Icons.info_outline),
                                    onPressed: () => context.push('/exercises/${item.id}'),
                                  )
                                : const Icon(Icons.chevron_right),
                            onTap: () => widget.picker
                                ? Navigator.of(context).pop(item)
                                : context.push('/exercises/${item.id}'),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
