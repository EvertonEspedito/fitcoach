import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/widgets.dart';
import '../../data/remote.dart';
import '../../providers.dart';
import 'dialogs.dart';

class AccountPage extends ConsumerWidget {
  const AccountPage({super.key});

  Future<void> _logout(BuildContext context, WidgetRef ref) async {
    final pending = ref.read(unsyncedProvider).value?.length ?? 0;
    final accepted = await confirmAction(
      context,
      title: 'Sair da conta?',
      message: pending == 0
          ? 'Os dados deste aparelho serão removidos. O que está no servidor permanece.'
          : '$pending alteração(ões) ainda não foram enviadas e serão PERDIDAS.',
      confirmLabel: 'Sair',
    );
    if (accepted && context.mounted) await ref.read(authProvider.notifier).logout();
  }

  Future<void> _revokeHealthData(BuildContext context, WidgetRef ref) async {
    final accepted = await confirmAction(
      context,
      title: 'Revogar consentimento?',
      message: 'O app deixará de guardar suas restrições e limitações físicas.',
      confirmLabel: 'Revogar',
    );
    if (!accepted || !context.mounted) return;
    final api = ref.read(apiProvider);
    final database = ref.read(databaseProvider);
    final userId = ref.read(userIdProvider);
    try {
      await api.post('account/consents/', {'kind': 'health_data', 'granted': false});
      await refreshProfile(api, database, userId);
      if (context.mounted) showMessage(context, 'Consentimento revogado.');
    } catch (error) {
      if (context.mounted) showMessage(context, errorText(error));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(authProvider).user;
    final pending = ref.watch(unsyncedProvider).value?.length ?? 0;
    return Scaffold(
      appBar: AppBar(title: const Text('Conta')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: Text(user?['name'] as String? ?? ''),
            subtitle: Text(user?['email'] as String? ?? ''),
          ),
          ListTile(
            leading: const Icon(Icons.badge),
            title: const Text('Editar dados pessoais'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const PersonalDataDialog(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.fitness_center),
            title: const Text('Editar avaliação física'),
            onTap: () => context.push('/profile/edit'),
          ),
          ListTile(
            leading: const Icon(Icons.lock),
            title: const Text('Trocar senha'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const PasswordChangeDialog(),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.sync),
            title: const Text('Sincronização'),
            subtitle: Text(pending == 0 ? 'Nada pendente' : '$pending pendente(s)'),
            onTap: () => context.push('/sync'),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip),
            title: const Text('Revogar uso de dados de saúde'),
            onTap: () => _revokeHealthData(context, ref),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.logout),
            title: const Text('Sair'),
            onTap: () => _logout(context, ref),
          ),
          ListTile(
            leading: Icon(Icons.delete_forever, color: Theme.of(context).colorScheme.error),
            title: const Text('Excluir conta'),
            onTap: () => showDialog<void>(
              context: context,
              builder: (_) => const DeleteAccountDialog(),
            ),
          ),
        ],
      ),
    );
  }
}
