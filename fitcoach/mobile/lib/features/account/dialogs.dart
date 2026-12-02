import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/format.dart';
import '../../core/widgets.dart';
import '../../providers.dart';
import '../auth/form_fields.dart';

/// Formulário em diálogo: valida, envia e mostra o erro sem fechar.
class _FormDialog extends StatefulWidget {
  const _FormDialog({
    required this.title,
    required this.actionLabel,
    required this.children,
    required this.onSubmit,
  });

  final String title;
  final String actionLabel;
  final List<Widget> children;
  final Future<void> Function() onSubmit;

  @override
  State<_FormDialog> createState() => _FormDialogState();
}

class _FormDialogState extends State<_FormDialog> {
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    // Guardados antes da espera: a ação pode trocar a tela (exclusão de conta).
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await widget.onSubmit();
      if (!mounted) return;
      navigator.pop();
      messenger.showSnackBar(const SnackBar(content: Text('Pronto.')));
    } catch (error) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = errorText(error);
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 400,
        child: Form(
          key: _form,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final child in widget.children)
                  Padding(padding: const EdgeInsets.only(bottom: 12), child: child),
                if (_error != null)
                  Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: Text(widget.actionLabel),
        ),
      ],
    );
  }
}

class PersonalDataDialog extends ConsumerStatefulWidget {
  const PersonalDataDialog({super.key});

  @override
  ConsumerState<PersonalDataDialog> createState() => _PersonalDataDialogState();
}

class _PersonalDataDialogState extends ConsumerState<PersonalDataDialog> {
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  DateTime? _birthDate;

  @override
  void initState() {
    super.initState();
    final user = ref.read(authProvider).user;
    _name.text = user?['name'] as String? ?? '';
    _username.text = user?['username'] as String? ?? '';
    _email.text = user?['email'] as String? ?? '';
    final birth = user?['birth_date'] as String?;
    _birthDate = birth == null ? null : parseDate(birth);
  }

  @override
  void dispose() {
    for (final controller in [_name, _username, _email, _password]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    final auth = ref.read(authProvider.notifier);
    final body = await ref.read(apiProvider).patch('account/', {
      'name': _name.text.trim(),
      'username': _username.text.trim(),
      'email': _email.text.trim(),
      if (_birthDate != null) 'birth_date': isoDate(_birthDate!),
      if (_password.text.isNotEmpty) 'current_password': _password.text,
    });
    await auth.updateUser(Map<String, dynamic>.from(body as Map));
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Dados pessoais',
      actionLabel: 'Salvar',
      onSubmit: _save,
      children: [
        TextFormField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'Nome'),
          validator: requiredText,
        ),
        TextFormField(
          controller: _username,
          decoration: const InputDecoration(labelText: 'Nome de usuário'),
          validator: requiredText,
        ),
        EmailField(controller: _email),
        BirthDateField(
          value: _birthDate,
          onChanged: (value) => setState(() => _birthDate = value),
        ),
        TextFormField(
          controller: _password,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: 'Senha atual',
            helperText: 'Necessária para trocar o e-mail',
          ),
        ),
      ],
    );
  }
}

class PasswordChangeDialog extends ConsumerStatefulWidget {
  const PasswordChangeDialog({super.key});

  @override
  ConsumerState<PasswordChangeDialog> createState() => _PasswordChangeDialogState();
}

class _PasswordChangeDialogState extends ConsumerState<PasswordChangeDialog> {
  final _current = TextEditingController();
  final _new = TextEditingController();

  @override
  void dispose() {
    _current.dispose();
    _new.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final session = ref.read(sessionManagerProvider);
    final body = await ref.read(apiProvider).post('auth/password-change/', {
      'current_password': _current.text,
      'new_password': _new.text,
    }) as Map;
    await session.updateTokens(body['access'] as String, body['refresh'] as String);
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Trocar senha',
      actionLabel: 'Trocar',
      onSubmit: _save,
      children: [
        PasswordField(controller: _current, label: 'Senha atual'),
        PasswordField(controller: _new, label: 'Nova senha'),
      ],
    );
  }
}

class DeleteAccountDialog extends ConsumerStatefulWidget {
  const DeleteAccountDialog({super.key});

  @override
  ConsumerState<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends ConsumerState<DeleteAccountDialog> {
  final _password = TextEditingController();

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _FormDialog(
      title: 'Excluir conta',
      actionLabel: 'Excluir definitivamente',
      onSubmit: () => ref.read(authProvider.notifier).deleteAccount(_password.text),
      children: [
        const Text('Todos os seus dados serão apagados. Não é possível desfazer.'),
        PasswordField(controller: _password, label: 'Senha'),
      ],
    );
  }
}
