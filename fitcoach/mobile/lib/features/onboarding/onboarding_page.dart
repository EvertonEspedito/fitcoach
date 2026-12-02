import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../data/remote.dart';
import '../../domain/exercise.dart';
import '../../providers.dart';
import '../auth/form_fields.dart';

const Map<String, String> goalNames = {
  'hypertrophy': 'Ganhar massa muscular',
  'weight_loss': 'Perder peso',
  'strength': 'Ganhar força',
  'conditioning': 'Melhorar o condicionamento',
  'health': 'Saúde e bem-estar',
  'maintenance': 'Manter a forma',
};

const List<String> _stepTitles = [
  'Seus dados',
  'Objetivo',
  'Experiência',
  'Rotina',
  'Equipamentos',
  'Cuidados e preferências',
];

/// Avaliação inicial em etapas; também usada para editar o perfil.
class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key, this.editing = false});

  final bool editing;

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> {
  final _height = TextEditingController();
  final _weight = TextEditingController();
  final _limitations = TextEditingController();
  final _preferences = TextEditingController();
  DateTime? _birthDate;
  String? _goal;
  String? _experience;
  int _days = 3;
  int _minutes = 45;
  final Set<String> _equipment = {};
  bool _consent = false;
  double? _savedWeight;
  int _step = 0;
  bool _busy = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final controller in [_height, _weight, _limitations, _preferences]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    final api = ref.read(apiProvider);
    final database = ref.read(databaseProvider);
    final userId = ref.read(userIdProvider);
    final auth = ref.read(authProvider);
    Map<String, dynamic>? profile;
    try {
      profile = await refreshProfile(api, database, userId);
      await refreshCatalog(api, database);
    } catch (error) {
      profile ??= await cachedProfile(database, userId);
      if (mounted) showMessage(context, errorText(error));
    }
    if (!mounted) return;
    final birth = (profile?['birth_date'] ?? auth.user?['birth_date']) as String?;
    setState(() {
      _birthDate = birth == null ? null : parseDate(birth);
      _height.text = '${profile?['height_cm'] ?? ''}';
      _savedWeight = (profile?['weight_kg'] as num?)?.toDouble();
      _weight.text = _savedWeight == null ? '' : formatNumber(_savedWeight);
      _goal = _text(profile?['goal']);
      _experience = _text(profile?['experience']);
      _days = (profile?['days_per_week'] as num?)?.toInt() ?? _days;
      _minutes = (profile?['session_minutes'] as num?)?.toInt() ?? _minutes;
      _equipment.addAll(
        [for (final slug in profile?['equipment'] as List? ?? const []) slug as String],
      );
      _limitations.text = profile?['limitations'] as String? ?? '';
      _preferences.text = profile?['preferences'] as String? ?? '';
      _consent = _limitations.text.isNotEmpty;
      _loading = false;
    });
  }

  String? _text(dynamic value) => value is String && value.isNotEmpty ? value : null;

  /// Erro da etapa atual, ou null se ela pode avançar.
  String? _check(int step) {
    switch (step) {
      case 0:
        final height = int.tryParse(_height.text.trim());
        final weight = parseDecimal(_weight.text);
        if (_birthDate == null) return 'Informe a data de nascimento.';
        if (height == null || height < 100 || height > 250) {
          return 'Altura entre 100 e 250 cm.';
        }
        if (weight == null || weight < 20 || weight > 400) return 'Peso entre 20 e 400 kg.';
      case 1:
        if (_goal == null) return 'Escolha um objetivo.';
      case 2:
        if (_experience == null) return 'Escolha sua experiência.';
      case 4:
        if (_equipment.isEmpty) {
          return 'Marque ao menos um item (pode ser o peso corporal).';
        }
      case 5:
        if (_limitations.text.trim().isNotEmpty && !_consent) {
          return 'Autorize o uso dos dados de saúde ou deixe as limitações em branco.';
        }
    }
    return null;
  }

  Future<void> _next() async {
    final problem = _check(_step);
    if (problem != null) return showMessage(context, problem);
    if (_step < _stepTitles.length - 1) {
      setState(() => _step++);
      return;
    }
    setState(() => _busy = true);
    final api = ref.read(apiProvider);
    final limitations = _limitations.text.trim();
    final weight = parseDecimal(_weight.text)!;
    try {
      if (limitations.isNotEmpty) {
        await api.post('account/consents/', {'kind': 'health_data', 'granted': true});
      }
      await saveProfile(api, ref.read(databaseProvider), ref.read(userIdProvider), {
        'birth_date': isoDate(_birthDate!),
        'height_cm': int.parse(_height.text.trim()),
        // Reenviar o mesmo peso criaria uma medida nova na evolução.
        if (weight != _savedWeight) 'weight_kg': (weight * 100).round() / 100,
        'goal': _goal,
        'experience': _experience,
        'days_per_week': _days,
        'session_minutes': _minutes,
        'equipment': _equipment.toList(),
        'limitations': limitations,
        'preferences': _preferences.text.trim(),
        'complete_onboarding': true,
      });
      if (!mounted) return;
      ref.read(syncProvider.notifier).syncNow();
      if (widget.editing) {
        context.pop();
      } else {
        ref.read(authProvider.notifier).completeOnboarding();
      }
    } catch (error) {
      if (mounted) showMessage(context, errorText(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _choices(Map<String, String> options, String? selected, ValueChanged<String> onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final entry in options.entries)
          ChoiceChip(
            label: Text(entry.value),
            selected: selected == entry.key,
            onSelected: (_) => setState(() => onPick(entry.key)),
          ),
      ],
    );
  }

  List<Widget> _content(Catalog catalog) {
    const gap = SizedBox(height: 16);
    return switch (_step) {
      0 => [
          BirthDateField(
            value: _birthDate,
            onChanged: (value) => setState(() => _birthDate = value),
          ),
          gap,
          TextField(
            controller: _height,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Altura (cm)'),
          ),
          gap,
          TextField(
            controller: _weight,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Peso (kg)'),
          ),
        ],
      1 => [_choices(goalNames, _goal, (value) => _goal = value)],
      2 => [_choices(difficultyNames, _experience, (value) => _experience = value)],
      3 => [
          Text('Dias de treino por semana: $_days'),
          Slider(
            value: _days.toDouble(),
            min: 1,
            max: 7,
            divisions: 6,
            label: '$_days',
            onChanged: (value) => setState(() => _days = value.round()),
          ),
          gap,
          Text('Tempo por sessão: $_minutes minutos'),
          Slider(
            value: _minutes.toDouble().clamp(10, 240),
            min: 10,
            max: 240,
            divisions: 46,
            label: '$_minutes',
            onChanged: (value) => setState(() => _minutes = value.round()),
          ),
        ],
      4 => [
          if (catalog.equipment.isEmpty)
            OutlinedButton(onPressed: _load, child: const Text('Carregar equipamentos')),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final entry in catalog.equipment.entries)
                FilterChip(
                  label: Text(entry.value),
                  selected: _equipment.contains(entry.key),
                  onSelected: (selected) => setState(() {
                    selected ? _equipment.add(entry.key) : _equipment.remove(entry.key);
                  }),
                ),
            ],
          ),
        ],
      _ => [
          const Text(
            'O FitCoach não diagnostica nem trata problemas de saúde. '
            'Em caso de dor, doença ou dúvida, procure um profissional.',
          ),
          gap,
          TextField(
            controller: _limitations,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Limitações físicas (opcional)'),
          ),
          CheckboxListTile(
            value: _consent,
            onChanged: (value) => setState(() => _consent = value ?? false),
            title: const Text('Autorizo guardar estes dados de saúde'),
            controlAffinity: ListTileControlAffinity.leading,
          ),
          gap,
          TextField(
            controller: _preferences,
            maxLength: 2000,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Preferências de treino (opcional)'),
          ),
        ],
    };
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(catalogProvider).value ?? Catalog.empty();
    final last = _step == _stepTitles.length - 1;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.editing ? 'Editar perfil' : 'Avaliação inicial'),
        actions: [
          if (!widget.editing)
            TextButton(
              onPressed: () => ref.read(authProvider.notifier).logout(),
              child: const Text('Sair'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                LinearProgressIndicator(value: (_step + 1) / _stepTitles.length),
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.all(24),
                    children: [
                      Text(
                        _stepTitles[_step],
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 16),
                      ..._content(catalog),
                    ],
                  ),
                ),
                SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      children: [
                        if (_step > 0)
                          TextButton(
                            onPressed: _busy ? null : () => setState(() => _step--),
                            child: const Text('Voltar'),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: BusyButton(
                            busy: _busy,
                            label: last ? 'Salvar' : 'Continuar',
                            onPressed: _next,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
